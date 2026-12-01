#!/usr/bin/env bash
#
# ZhiweiPanel 一键安装脚本（裸机 Linux / systemd）
#
# 用法：
#   curl -fsSL zhiweipanel-install.sh | bash
#   或先下载再执行：bash zhiweipanel-install.sh
#
# 环境变量：
#   PANEL_PORT      面板端口，默认 8888
#   PANEL_PASS      管理员初始密码（必填，且不少于 8 位）
#   PANEL_USER      管理员用户名，默认 admin
#   INSTALL_DIR     安装目录，默认 /opt/zhiweipanel
#   INSTALL_PHP     是否安装 PHP-FPM，默认 1（PHP_VERSION 控制版本）
#   PHP_VERSION     PHP 首选版本，默认 8.1；安装失败时使用发行版默认包
#   INSTALL_MYSQL   是否安装 MariaDB，默认 1
#   MYSQL_ROOT_PASS MariaDB root 密码；留空则生成 24 位随机串并写入
#                   ${INSTALL_DIR}/data/mysql-root.cnf（权限 0600）
#   BIN_URL         二进制下载地址（必填，例：
#                   BIN_URL=https://example.com/zhiweipanel-<version>-linux-amd64）
#   BIN_SHA256      可选，所选架构二进制的 SHA-256（64 位十六进制）

set -euo pipefail

PANEL_PORT="${PANEL_PORT:-8888}"
PANEL_USER="${PANEL_USER:-admin}"
INSTALL_DIR="${INSTALL_DIR:-/opt/zhiweipanel}"
PANEL_PASS="${PANEL_PASS:-}"
export -n PANEL_PASS
INSTALL_PHP="${INSTALL_PHP:-1}"
PHP_VERSION="${PHP_VERSION:-8.1}"
INSTALL_MYSQL="${INSTALL_MYSQL:-1}"
MYSQL_ROOT_PASS="${MYSQL_ROOT_PASS:-}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

info()  { echo -e "${GREEN}[INFO]${NC} $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*"; }

# ---------- 0. 环境检查 ----------
info "检查运行环境…"

if [[ "$(uname -s)" != "Linux" ]]; then
    error "本脚本仅支持 Linux，当前系统: $(uname -s)"
    exit 1
fi

if [[ $EUID -ne 0 ]]; then
    error "请以 root 身份运行：sudo bash $0"
    exit 1
fi

# 检测包管理器
PKG=""
if command -v apt-get &>/dev/null; then
    PKG="apt"
elif command -v dnf &>/dev/null; then
    PKG="dnf"
elif command -v yum &>/dev/null; then
    PKG="yum"
else
    warn "未检测到 apt/dnf/yum，跳过依赖安装（请手动确认 nginx 已安装）"
fi

# ---------- 1. 安装 nginx ----------
if ! command -v nginx &>/dev/null; then
    info "未检测到 nginx，正在安装…"
    case "$PKG" in
        apt)
            export DEBIAN_FRONTEND=noninteractive
            apt-get update -qq && apt-get install -y -qq nginx
            ;;
        dnf|yum)
            $PKG install -y -q nginx
            ;;
        *)
            error "请先手动安装 nginx 后重试"
            exit 1
            ;;
    esac
    info "nginx 安装完成"
else
    info "nginx 已安装: $(nginx -v 2>&1)"
fi

NGINX_BIN="$(command -v nginx)"

# ---------- 1.7 移除发行版默认站点 ----------
# Debian/Ubuntu 的 nginx 包自带 /etc/nginx/sites-enabled/default，
# RPM 系（EPEL/官方源）自带 /etc/nginx/conf.d/default.conf——两者都在
# :80 上声明 default_server，与面板下发的 catch-all 默认站
# （01-zhiweipanel-default-server.conf，同样 default_server）冲突：
#   nginx: [emerg] a duplicate default server for 0.0.0.0:80
# nginx -t 失败 ⇒ 面板配置下发永远不生效（站点建得起来、删得掉，
# 但 rendered 配置从未上线；且安装期 nginx -t 是过的——冲突要等面板
# 首次渲染才爆发，所以不处理根本发现不了）。
# 仓库 Dockerfile 在构建期删除 alpine 的 http.d/default.conf（见
# docs/DEPLOYMENT.md），这里做裸机的对应处理：先备份再移除，
# 移除后 nginx -t 不过则整体回滚（与下面 nginx.conf 注入同策略）。
#
# 备份目录的坑（实测踩过）：**不能**把备份留在原目录——nginx 主配置里
# `include sites-enabled/*` 不带扩展名过滤，`default.zw-removed` 会被原样
# include，冲突照旧。统一放到 /etc/nginx/zw-removed-vhosts/（sites-enabled/*
# 与 conf.d/*.conf 两个 glob 都够不到）。
VHOST_BACKUP_DIR="/etc/nginx/zw-removed-vhosts"
DISTRO_DEFAULT_VHOSTS="/etc/nginx/sites-enabled/default /etc/nginx/conf.d/default.conf"
vhost_backup_path() { echo "$VHOST_BACKUP_DIR/$(echo "$1" | sed 's#^/##; s#/#-#g')"; }

REMOVED_VHOST=0
for vh in $DISTRO_DEFAULT_VHOSTS; do
    if [ -e "$vh" ] || [ -L "$vh" ]; then
        bak="$(vhost_backup_path "$vh")"
        mkdir -p "$VHOST_BACKUP_DIR"
        # cp -aL 解引用成自包含普通文件：sites-enabled/default 多是指向
        # ../sites-available/default 的软链，相对目标换到备份目录未必解析。
        # 已备份过（重复执行）则不覆盖。
        if [ ! -e "$bak" ]; then
            cp -aL "$vh" "$bak" 2>/dev/null || true
        fi
        rm -f "$vh"
        REMOVED_VHOST=1
        info "已移除发行版默认站点 $vh（备份 $bak，恢复：cp -a $bak $vh）"
    fi
done
if [[ "$REMOVED_VHOST" == "1" ]]; then
    if ! nginx -t 2>/dev/null; then
        error "移除默认站点后配置检测失败，自动回滚"
        for vh in $DISTRO_DEFAULT_VHOSTS; do
            bak="$(vhost_backup_path "$vh")"
            if [ -e "$bak" ]; then
                cp -a "$bak" "$vh"
            fi
        done
        exit 1
    fi
    info "发行版默认站点已移除，nginx 配置检测通过"
else
    info "无发行版默认站点需要移除"
fi

# ---------- 1.5 安装 PHP-FPM ----------
if [[ "$INSTALL_PHP" == "1" ]]; then
    php_fpm_package="php${PHP_VERSION}-fpm"
    if command -v "php-fpm${PHP_VERSION}" &>/dev/null; then
        info "PHP-FPM 已安装: $("php-fpm${PHP_VERSION}" -v)"
    elif command -v php-fpm &>/dev/null; then
        php_fpm_package=php-fpm
        info "PHP-FPM 已安装: $(php-fpm -v)"
    else
        info "未检测到 PHP-FPM，正在安装 PHP ${PHP_VERSION}…"
        case "$PKG" in
            apt)
                export DEBIAN_FRONTEND=noninteractive
                apt-get install -y -qq "php${PHP_VERSION}-fpm" "php${PHP_VERSION}-mysql" "php${PHP_VERSION}-curl" "php${PHP_VERSION}-mbstring" "php${PHP_VERSION}-xml" "php${PHP_VERSION}-zip" "php${PHP_VERSION}-gd" "php${PHP_VERSION}-bcmath" "php${PHP_VERSION}-intl" || {
                    warn "指定 PHP ${PHP_VERSION} 安装失败，回退默认 php-fpm（不绑版本）"
                    apt-get install -y -qq php-fpm php-mysql php-curl php-mbstring php-xml php-zip php-gd php-bcmath php-intl
                    # 默认包依赖具体版本。只选择此依赖，避免启用并存的其他版本。
                    php_fpm_depends=$(dpkg-query -W -f='${Depends}' php-fpm 2>/dev/null || true)
                    if [[ "$php_fpm_depends" =~ ^(php[0-9]+\.[0-9]+-fpm)([[:space:]]*\([^\)]*\))?$ ]]; then
                        php_fpm_package="${BASH_REMATCH[1]}"
                    else
                        php_fpm_package=""
                        warn "无法从默认包依赖确定 PHP-FPM 服务，请手动检查"
                    fi
                }
                # Debian 把 socket 建在 /run/php/，可能有 php-fpm.sock 软链，
                # 也可能有 phpX.Y-fpm.sock 具体名——让面板去探测，不要 hardcode。
                ;;
            dnf|yum)
                $PKG install -y -q "php${PHP_VERSION}-fpm" "php${PHP_VERSION}-mysqlnd" "php${PHP_VERSION}-cli" || {
                    warn "指定 PHP ${PHP_VERSION} 安装失败，回退默认 php-fpm"
                    $PKG install -y -q php-fpm php-mysqlnd php-cli
                    php_fpm_package=php-fpm
                }
                ;;
            *)
                warn "未识别的包管理器，跳过 PHP 安装"
                php_fpm_package=""
                ;;
        esac
    fi
    php_fpm_unit=""
    if [[ -n "$php_fpm_package" ]]; then
        php_fpm_unit="${php_fpm_package}.service"
        if [[ "$PKG" == dnf || "$PKG" == yum ]]; then
            php_fpm_unit=$(rpm -q --whatprovides "$php_fpm_package" --list |
                sed -nE 's|^.*/systemd/system/([^/]*fpm\.service)$|\1|p' | sort -u) || php_fpm_unit=""
        fi
        if [[ -z "$php_fpm_unit" || "$php_fpm_unit" == *$'\n'* ]]; then
            php_fpm_unit=""
            warn "无法确定 $php_fpm_package 对应的 systemd 服务，请手动检查 PHP-FPM"
        elif systemctl enable --now "$php_fpm_unit" && systemctl is-active --quiet "$php_fpm_unit"; then
            info "已启用并启动 $php_fpm_unit"
        else
            warn "$php_fpm_unit 启用或启动失败，请运行 systemctl status $php_fpm_unit 检查"
        fi
    fi
else
    info "跳过 PHP 安装（INSTALL_PHP=0）"
fi

# ---------- 1.6 安装 MariaDB / MySQL ----------
if [[ "$INSTALL_MYSQL" == "1" ]]; then
    if ! command -v mariadb &>/dev/null && ! command -v mysql &>/dev/null; then
        info "未检测到 MariaDB/MySQL，正在安装…"
        case "$PKG" in
            apt)
                export DEBIAN_FRONTEND=noninteractive
                # 预设 root 密码，让 debconf 不会卡交互
                echo "mariadb-server mysql-server/root_password password ${MYSQL_ROOT_PASS}" | debconf-set-selections
                echo "mariadb-server mysql-server/root_password_again password ${MYSQL_ROOT_PASS}" | debconf-set-selections
                apt-get install -y -qq mariadb-server
                ;;
            dnf|yum)
                $PKG install -y -q mariadb-server
                ;;
            *)
                warn "未识别的包管理器，跳过 MySQL 安装"
                ;;
        esac
        info "MariaDB 安装完成"
    else
        info "MariaDB/MySQL 已安装: $(mariadb --version 2>/dev/null || mysql --version)"
    fi

    # 启动服务
    for unit in mariadb mysql mysqld; do
        if systemctl list-unit-files "${unit}.service" 2>/dev/null | grep -q "${unit}.service"; then
            systemctl enable --now "${unit}.service" >/dev/null 2>&1 || true
            info "已启用 ${unit}.service"
            break
        fi
    done

    # 第一次启动后等一下初始化
    sleep 2

    # 设置 root 密码（如果留空就生成）
    if [[ -z "$MYSQL_ROOT_PASS" ]]; then
        # openssl rand -hex 12 → 24 hex chars
        MYSQL_ROOT_PASS="$(openssl rand -hex 12)"
    fi
    # 强制 root 用 unix_socket 认证（Debian 默认就是这样）+ 设密码 fallback
    if command -v mariadb &>/dev/null; then
        mariadb -u root <<SQL 2>/dev/null || warn "MariaDB root 初始化失败（可能已存在，跳过）"
-- 用 unix_socket 认证（无需密码）—— 安全
ALTER USER 'root'@'localhost' IDENTIFIED VIA unix_socket OR mysql_native_password USING PASSWORD('${MYSQL_ROOT_PASS}');
FLUSH PRIVILEGES;
SQL
    fi

    # 把 root 密码写到本地凭据文件，权限 0600
    mkdir -p "$INSTALL_DIR/data"
    (
        umask 077
        temp_cnf=""
        trap '[[ -z "$temp_cnf" ]] || rm -f -- "$temp_cnf"' EXIT
        trap 'exit 1' HUP INT TERM
        temp_cnf=$(mktemp -- "$INSTALL_DIR/data/.mysql-root.cnf.XXXXXXXX")
        cat > "$temp_cnf" <<EOF
# ZhiweiPanel MariaDB/MySQL root 凭据
# 由 deploy/install.sh 自动生成；删除本文件 = 失去自动建库能力
# 用途：站点创建时面板用此密码登录 root 执行 CREATE DATABASE / USER / GRANT
[client]
user=root
password=${MYSQL_ROOT_PASS}
socket=/run/mysqld/mysqld.sock
EOF
        mv -fT -- "$temp_cnf" "$INSTALL_DIR/data/mysql-root.cnf"
    )
    info "MariaDB root 凭据已写入 $INSTALL_DIR/data/mysql-root.cnf（权限 0600）"
else
    info "跳过 MySQL 安装（INSTALL_MYSQL=0）"
fi

# ---------- 2. 创建目录与专用 nginx 配置片段 ----------
info "创建目录结构…"
mkdir -p "$INSTALL_DIR/data/certs" \
         "$INSTALL_DIR/data/backups" \
         "$INSTALL_DIR/data/logs" \
         "$INSTALL_DIR/nginx/conf.d"

# 面板生成的配置需要被 nginx 主配置 include。
# 这里做一次幂等的注入：只在未包含时追加，且必须落在 http 块内部。
MARKER="include ${INSTALL_DIR}/nginx/conf.d/*.conf;"
if ! grep -qF "$MARKER" /etc/nginx/nginx.conf 2>/dev/null; then
    info "向 nginx 主配置注入 include 片段…"
    [[ -f /etc/nginx/nginx.conf.zw-backup ]] || cp /etc/nginx/nginx.conf /etc/nginx/nginx.conf.zw-backup

    # 用 awk 在第一个 "http {" 之后插入，比 sed 的行号操作更可靠
    awk -v inc="    $MARKER" '
        /^[[:space:]]*http[[:space:]]*\{/ && !done {
            print
            print inc
            done = 1
            next
        }
        { print }
    ' /etc/nginx/nginx.conf.zw-backup > /etc/nginx/nginx.conf

    if ! nginx -t 2>/dev/null; then
        error "注入后配置检测失败，自动回滚"
        cp /etc/nginx/nginx.conf.zw-backup /etc/nginx/nginx.conf
        exit 1
    fi
    info "include 片段注入完成"
else
    info "include 片段已存在，跳过注入"
fi

# 校验主配置未被改坏
if ! nginx -t 2>/dev/null; then
    error "nginx 配置检测失败，已自动回滚主配置"
    [[ -f /etc/nginx/nginx.conf.zw-backup ]] && cp /etc/nginx/nginx.conf.zw-backup /etc/nginx/nginx.conf
    exit 1
fi
info "nginx 主配置已就绪"

# ---------- 3. 下载二进制 ----------
BIN_URL="${BIN_URL:-}"

if [[ -z "$BIN_URL" ]]; then
    error "请通过环境变量指定二进制下载地址，例如："
    echo "    BIN_URL=https://example.com/zhiweipanel-<version>-linux-amd64 bash $0"
    exit 1
fi

info "下载面板二进制…"
ARCH="$(uname -m)"
case "$ARCH" in
    x86_64)  GOARCH="amd64" ;;
    aarch64) GOARCH="arm64" ;;
    *) error "不支持的架构: $ARCH"; exit 1 ;;
esac

if [[ -n "${BIN_SHA256:-}" && ! "$BIN_SHA256" =~ ^[0-9a-fA-F]{64}$ ]]; then
    error "BIN_SHA256 必须是 64 位十六进制摘要"
    exit 1
fi

# 同目录暂存，下载或校验失败时仍可启动原程序。
candidate=""
trap '[[ -z "$candidate" ]] || rm -f -- "$candidate"' EXIT
trap 'exit 1' HUP INT TERM
candidate=$(mktemp -- "$INSTALL_DIR/.zhiweipanel.XXXXXXXX")
if ! curl -fsSL -o "$candidate" -- "$BIN_URL" || [[ ! -s "$candidate" ]]; then
    error "二进制下载失败或文件为空"
    exit 1
fi
if [[ -n "${BIN_SHA256:-}" ]]; then
    checksum=$(sha256sum < "$candidate")
    if [[ "${checksum%% *}" != "${BIN_SHA256,,}" ]]; then
        error "二进制 SHA-256 校验失败"
        exit 1
    fi
fi
chmod 0755 "$candidate"
mv -fT -- "$candidate" "$INSTALL_DIR/zhiweipanel"
trap - EXIT HUP INT TERM
info "二进制安装完成 ($GOARCH)"

# ---------- 4. 初始化管理员 ----------
if [[ -z "$PANEL_PASS" ]]; then
    # 交互式读取，避免密码进入 shell 历史
    IFS= read -r -s -p "请设置管理员密码（至少 8 位）: " PANEL_PASS
    echo
fi

if [[ ${#PANEL_PASS} -lt 8 ]]; then
    error "管理员密码至少 8 位"
    exit 1
fi

# 先以 0600 创建同目录临时文件，再替换旧凭据。保留口令中的所有字节。
credential_dir=/etc/zhiweipanel
install -d -m 0700 -- "$credential_dir"
(
    umask 077
    temp_pass=$(mktemp -- "$credential_dir/.initial-admin-password.XXXXXXXX")
    trap 'rm -f -- "$temp_pass"' EXIT
    trap 'exit 1' HUP INT TERM
    printf '%s' "$PANEL_PASS" > "$temp_pass"
    mv -fT -- "$temp_pass" "$credential_dir/initial-admin-password"
)
unset PANEL_PASS

# ---------- 5. 注册 systemd 服务 ----------
info "注册 systemd 服务…"
cat > /etc/systemd/system/zhiweipanel.service <<EOF
[Unit]
Description=ZhiweiPanel - 轻量建站面板
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=root
WorkingDirectory=${INSTALL_DIR}
ExecStart=${INSTALL_DIR}/zhiweipanel \\
  -port ${PANEL_PORT} \\
  -runtime host \\
  -data ${INSTALL_DIR}/data \\
  -conf ${INSTALL_DIR}/nginx/conf.d \\
  -site-conf ${INSTALL_DIR}/nginx/conf.d \\
  -nginx ${NGINX_BIN} \\
  -admin ${PANEL_USER} \\
  -admin-pass-file $credential_dir/initial-admin-password
Restart=always
RestartSec=5
TimeoutStopSec=20
StandardOutput=journal
StandardError=journal
SyslogIdentifier=zhiweipanel

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable zhiweipanel >/dev/null 2>&1
systemctl restart zhiweipanel

sleep 2

if systemctl is-active --quiet zhiweipanel; then
    info "面板已启动"
else
    error "面板启动失败，请查看日志：journalctl -u zhiweipanel -n 50"
    exit 1
fi

# ---------- 6. 放行防火墙 ----------
if command -v firewall-cmd &>/dev/null && systemctl is-active --quiet firewalld; then
    info "配置 firewalld 放行 $PANEL_PORT 端口"
    firewall-cmd --permanent --add-port=${PANEL_PORT}/tcp >/dev/null
    firewall-cmd --reload >/dev/null
elif command -v ufw &>/dev/null && ufw status 2>/dev/null | grep -q "Status: active"; then
    info "配置 ufw 放行 $PANEL_PORT 端口"
    ufw allow ${PANEL_PORT}/tcp >/dev/null
fi

echo
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  ZhiweiPanel 安装完成${NC}"
echo -e "${GREEN}========================================${NC}"
echo "  面板地址   : http://<服务器IP>:${PANEL_PORT}"
echo "  用户名     : ${PANEL_USER}"
echo "  密码       : （你刚设置的）"
echo "  安装目录   : ${INSTALL_DIR}"
echo "  数据目录   : ${INSTALL_DIR}/data"
echo
echo "  组件状态   :"
echo "    nginx       : $(systemctl is-active nginx 2>/dev/null || echo inactive) / $(nginx -v 2>&1 | head -1 || echo '?')"
if [[ "$INSTALL_PHP" == "1" && -n "${php_fpm_unit:-}" ]]; then
    echo "    PHP-FPM     : $(systemctl is-active "$php_fpm_unit") / $php_fpm_unit"
fi
if [[ "$INSTALL_MYSQL" == "1" ]]; then
    for unit in mariadb mysql mysqld; do
        if systemctl list-unit-files "${unit}.service" 2>/dev/null | grep -q "${unit}.service"; then
            echo "    MariaDB     : $(systemctl is-active "${unit}" 2>/dev/null) / $(mariadb --version 2>/dev/null || mysql --version 2>/dev/null || echo '?')"
            echo "    root 凭据   : $INSTALL_DIR/data/mysql-root.cnf（0600）"
            break
        fi
    done
fi
echo
echo "  常用命令 :"
echo "    systemctl status zhiweipanel      # 查看状态"
echo "    systemctl restart zhiweipanel     # 重启"
echo "    journalctl -u zhiweipanel -f      # 实时日志"
echo "    nginx -t                        # 配置检测"
echo -e "${GREEN}========================================${NC}"
