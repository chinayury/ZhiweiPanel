# 从 SitePanel 迁移到智维面板

> **破坏性变更**：本项目已由 `SitePanel` 更名为 `智维面板 / ZhiweiPanel`，Go 模块路径由 `github.com/panel/sitepanel` 改为 `github.com/zhiwei/panel`。
>
> 改名同时改了运行时标识符，且不保留旧名兼容。线上从旧版升级时必须按本文处理，否则会出现数据库读不到、nginx 配置重复或证书路径失效等问题。

## 需要迁移的运行时标识符

| 项目 | 旧值 | 新值 |
|---|---|---|
| 安装目录 | `/opt/sitepanel` | `/opt/zhiweipanel` |
| 数据库文件 | `<data>/sitepanel.db` | `<data>/zhiweipanel.db` |
| systemd 单元 | `sitepanel.service` | `zhiweipanel.service` |
| 单元 EnvironmentFile | `/etc/sitepanel/sitepanel.env` | `/etc/zhiweipanel/zhiweipanel.env` |
| 环境变量名 | `SP_ADMIN_PASS` | `ZW_ADMIN_PASS` |
| 二进制名 | `sitepanel` | `zhiweipanel` |
| http 级 nginx 配置 | `00-sitepanel-http.conf` | `00-zhiweipanel-http.conf` |
| catch-all 配置 | `01-sitepanel-default-server.conf` | `01-zhiweipanel-default-server.conf` |
| Docker 镜像 / 容器 | `sitepanel` | `zhiweipanel` |
| nginx `log_format` | `sitepanel_access` | `zhiweipanel_access` |
| nginx 配额锁变量 | `$sp_quota_lock` | `$zw_quota_lock` |
| nginx 主配置备份名 | `nginx.conf.sp-backup` | `nginx.conf.zw-backup` |
| API Token 前缀 | `sp_` | `zw_` |
| 浏览器主题键 | `sitepanel_theme` | `zhiweipanel_theme` |
| 会话 Cookie | `sitepanel_session` | `zhiweipanel_session` |

> API Token 前缀只是显示用，不影响已签发 Token：服务端对整个 Token 做 SHA-256 后比对，已签发 Token 继续有效。

## 迁移步骤（宿主机 / systemd）

```bash
# 1. 停面板，站点仍由 nginx 独立提供服务
sudo systemctl stop sitepanel

# 2. 搬数据目录与二进制
sudo mv /opt/sitepanel /opt/zhiweipanel
sudo mv /opt/zhiweipanel/sitepanel.db /opt/zhiweipanel/zhiweipanel.db
sudo mv /opt/zhiweipanel/sitepanel /opt/zhiweipanel/zhiweipanel

# 3. 搬凭据文件，保留 600 权限
sudo mkdir -p /etc/zhiweipanel
sudo mv /etc/sitepanel/sitepanel.env /etc/zhiweipanel/zhiweipanel.env
sudo systemctl disable sitepanel

# 4. 更换 systemd 单元
sudo cp deploy/zhiweipanel.service /etc/systemd/system/zhiweipanel.service
sudo systemctl daemon-reload
sudo systemctl enable zhiweipanel

# 5. 更换 nginx include 路径
sudo sed -i '\|include /opt/sitepanel/nginx/conf.d/\*.conf;|d' /etc/nginx/nginx.conf
sudo sed -i '/^[[:space:]]*http[[:space:]]*{/a\    include /opt/zhiweipanel/nginx/conf.d/*.conf;' /etc/nginx/nginx.conf

# 6. 移走旧配置，保留 .bak 便于回滚
sudo mv /opt/zhiweipanel/nginx/conf.d/00-sitepanel-http.conf /opt/zhiweipanel/nginx/conf.d/00-sitepanel-http.conf.migrated.bak
sudo mv /opt/zhiweipanel/nginx/conf.d/01-sitepanel-default-server.conf /opt/zhiweipanel/nginx/conf.d/01-sitepanel-default-server.conf.migrated.bak

# 7. 修改数据库中的绝对路径
sudo systemctl stop zhiweipanel
sudo cp -a /opt/zhiweipanel/data/zhiweipanel.db /root/zhiweipanel.db.bak-$(date +%Y%m%d-%H%M%S)
sudo python3 - <<'PY'
import sqlite3
DB = "/opt/zhiweipanel/data/zhiweipanel.db"
OLD, NEW = "/opt/sitepanel", "/opt/zhiweipanel"
c = sqlite3.connect(DB)
for sid, cfg in c.execute("select id, config from sites").fetchall():
    if OLD in cfg:
        c.execute("update sites set config=? where id=?", (cfg.replace(OLD, NEW), sid))
for t, col in (("certs","cert_file"),("certs","key_file"),("acme_accounts","key_path"),("backups","path")):
    for rid, v in c.execute("select id, %s from %s where %s like ?" % (col,t,col), ("%"+OLD+"%",)).fetchall():
        c.execute("update %s set %s=? where id=?" % (t,col), v.replace(OLD,NEW), rid)
c.commit()
c.close()
PY

# 8. 启动新版本并检查配置下发
sudo systemctl start zhiweipanel
sudo journalctl -u zhiweipanel | grep 下发
```

### 为什么必须修改数据库路径

面板会把站点配置、证书路径、ACME 账户私钥路径和备份路径以绝对路径写入数据库。安装目录改名后，这些路径会指向旧位置，可能导致：

- `nginx -t` 报证书文件不存在；
- 面板启动成功但配置下发失败；
- 站点当前仍可访问，但下一次 nginx reload 或机器重启时失败。

证书文件本身随数据目录迁移，内容不变，通常只需统一替换路径前缀。

### 不要遗漏旧 nginx 配置

旧文件留着会导致 `limit_req_zone` 重复定义或 `default_server` 冲突。第 6 步与第 8 步之间不要手工 reload nginx，等待面板启动并完成配置下发。

## 迁移步骤（Docker）

```bash
cd deploy

# 1. 停旧容器并处理孤儿容器
docker compose down --remove-orphans
docker rm -f sitepanel 2>/dev/null || true

# 2. 查看旧卷
docker volume ls | grep -E '(site-data|nginx-conf)'

# 3. 在旧卷中改名数据库并移走旧 nginx 配置
docker run --rm -v <project>_site-data:/d alpine \
  sh -c 'mv -f /d/sitepanel.db /d/zhiweipanel.db 2>/dev/null || true; ls -l /d'
docker run --rm -v <project>_nginx-conf:/c alpine \
  sh -c 'mv -f /c/00-sitepanel-http.conf /c/00-sitepanel-http.conf.migrated.bak 2>/dev/null || true; mv -f /c/01-sitepanel-default-server.conf /c/01-sitepanel-default-server.conf.migrated.bak 2>/dev/null || true; ls -l /c'

# 4. 使用一次性容器修改数据库绝对路径
docker compose run --rm --no-deps --entrypoint sh zhiweipanel -c '
python3 - <<"PY"
import sqlite3
DB = "/opt/zhiweipanel/data/zhiweipanel.db"
OLD, NEW = "/opt/sitepanel", "/opt/zhiweipanel"
c = sqlite3.connect(DB)
for sid, cfg in c.execute("select id, config from sites").fetchall():
    if OLD in cfg:
        c.execute("update sites set config=? where id=?", (cfg.replace(OLD, NEW), sid))
for t, col in (("certs","cert_file"),("certs","key_file"),("acme_accounts","key_path"),("backups","path")):
    for rid, v in c.execute("select id, %s from %s where %s like ?" % (col,t,col), ("%"+OLD+"%",)).fetchall():
        c.execute("update %s set %s=? where id=?" % (t,col), v.replace(OLD,NEW), rid)
c.commit()
c.close()
PY
'

# 5. 启动并检查
docker compose up -d
docker compose logs -f zhiweipanel
```

> 如果镜像内没有 `python3`，可在宿主机对数据卷中的数据库执行等价脚本，或使用一次性 Python 容器。不要跳过路径修改。

## 完成检查

- [ ] `systemctl status zhiweipanel` 或 `docker compose ps` 正常。
- [ ] `nginx -t` 通过。
- [ ] 启动日志无“初始配置下发失败”。
- [ ] 面板可登录，站点列表和证书列表正常。
- [ ] 站点 HTTP/HTTPS 访问正常。
- [ ] 已备份旧数据库和旧 nginx 配置。

回滚时停新服务、恢复备份的数据库与旧配置，再切回旧 systemd 单元或镜像。不要直接删除新数据目录。
