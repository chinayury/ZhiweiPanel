# 智维面板 ZhiweiPanel

[![CI](https://github.com/chinayury/ZhiweiPanel/actions/workflows/ci.yml/badge.svg)](https://github.com/chinayury/ZhiweiPanel/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/chinayury/ZhiweiPanel)](https://github.com/chinayury/ZhiweiPanel/releases)
[![Go](https://img.shields.io/badge/Go-1.26.11-00ADD8)](https://go.dev/)
[![License](https://img.shields.io/badge/License-AGPL--3.0--or--later-blue)](LICENSE)

[中文](#quick-start) · [English](README.en.md) · [界面预览](#screenshots) · [使用文档](docs/USAGE.md) · [Releases](https://github.com/chinayury/ZhiweiPanel/releases)

> **把 Linux 服务器上的网站、SSL、PHP、数据库、备份与告警，收进一个自托管面板。**

> Go 单二进制 · SQLite · 无云依赖 · 裸机 / Docker 两种部署

智维面板专注于“网站管理本身”：域名、文件、SSL、PHP、限流、防盗链、防篡改、日志、告警、计划任务、备份和数据库。它不追求做完整的服务器操作系统，而是把建站变更做得**可验证、可回滚、可审计**。

![智维面板仪表盘](docs/assets/dashboard.png)

## 目录

- [为什么选择智维面板](#why-zhiweipanel)
- [界面预览](#screenshots)
- [快速开始](#quick-start)
- [5 分钟创建第一个站点](#first-site)
- [核心能力](#features)
- [架构与安全](#architecture)
- [文档索引](#docs)
- [质量状态](#quality)
- [FAQ](#faq)
- [已知限制](#limitations)
- [参与贡献](#contributing)
- [许可与信息](#license)

<a id="why-zhiweipanel"></a>

## 为什么选择智维面板

- **单二进制交付**：面板本体静态编译，前端资源内嵌，不需要 Go 运行时或独立数据库服务。
- **配置变更更安全**：写盘 → `nginx -t` → reload，失败自动回滚；单个坏站点会被隔离，不拖垮其他站点。
- **面向自动化**：REST API、`read` / `write` / `shell` 三档 Token，以及面向 Agent 的操作契约。
- **站点完整性保护**：文件哈希基线、篡改检测、配置漂移告警和配置快照。
- **明确的产品边界**：不做应用自动安装、Web 终端、多租户或容器编排。

适合管理 1～10 个 nginx/PHP/MySQL 站点的个人开发者、独立站群维护者和小型工作室。若你需要邮件、DNS、多用户、Windows 或完整应用市场，请先查看[已知限制](#limitations)。

<a id="screenshots"></a>

## 界面预览

### 新建站点向导

![新建站点向导](docs/assets/create-site.gif)

### SSL 与 HTTPS 设置

![SSL 设置](docs/assets/ssl.gif)

<a id="quick-start"></a>

## 快速开始

完整说明见 [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)。

### 裸机部署（systemd）

要求：Linux x86_64 / arm64、root 权限、至少 1 GB 内存；默认使用 8888、80、443 端口。

> 安装脚本会安装 nginx、PHP-FPM 和 MariaDB，修改 nginx 主配置与防火墙。生产环境请先备份并审查脚本。

```bash
git clone https://github.com/chinayury/ZhiweiPanel.git
cd ZhiweiPanel

release=$(curl -fsSL https://api.github.com/repos/chinayury/ZhiweiPanel/releases/latest)
version=$(printf '%s' "$release" | python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"])')
case "$(uname -m)" in
  x86_64)  asset="zhiweipanel-${version#v}-linux-amd64" ;;
  aarch64|arm64) asset="zhiweipanel-${version#v}-linux-arm64" ;;
  *) echo "不支持架构: $(uname -m)"; exit 1 ;;
esac
url=$(printf '%s' "$release" | python3 -c 'import json,sys; print(next(a["browser_download_url"] for a in json.load(sys.stdin)["assets"] if a["name"] == sys.argv[1]))' "$asset")
sha=$(curl -fsSL "https://github.com/chinayury/ZhiweiPanel/releases/download/$version/checksums.txt" | awk -v f="$asset" '$2 == f {print $1}')
test -n "$sha" || { echo "未找到 $asset 的校验和"; exit 1; }

sudo env BIN_URL="$url" BIN_SHA256="$sha" bash deploy/install.sh
```

安装完成后访问 `http://<服务器IP>:8888`，使用安装时设置的管理员账号登录。面板端口不建议直接暴露公网，请优先使用 IP 白名单或 HTTPS。

### Docker 部署（源码构建）

当前项目未发布 GHCR 镜像，Docker 部署需要从源码构建：

```bash
git clone https://github.com/chinayury/ZhiweiPanel.git
cd ZhiweiPanel/deploy
docker compose up -d --build
docker compose logs -f
```

默认映射面板 8888、HTTP 80、HTTPS 443，并持久化站点数据、nginx 配置和站点根目录。数据库导入/导出还需要可用的 `mysql-root.cnf` 与容器内可见的数据库 socket，详见[部署文档](docs/DEPLOYMENT.md)。

<a id="first-site"></a>

## 5 分钟创建第一个站点

1. 使用管理员账号登录面板。
2. 进入「网站 → 新建站点」，填写域名和根目录。
3. 选择 PHP 版本；纯静态站点可关闭 PHP。
4. 暂时没有证书可先跳过，创建后再到「证书」页面申请并绑定。
5. 保存后确认 `nginx -t` 通过，访问站点并查看日志。
6. 需要数据库时，在确认页勾选“同时创建 MySQL 数据库”。

遇到问题请查看[部署文档 §8 常见问题排障](docs/DEPLOYMENT.md#八常见问题排障)。

<a id="features"></a>

## 核心能力

| 分类 | 能力 |
|---|---|
| 站点与文件 | 多域名、子目录绑定、文件管理、压缩/解压、远程下载、批量操作 |
| Web 与安全 | 伪静态、重定向、反向代理、限流、防盗链、防篡改、SQLi/XSS/目录穿越拦截 |
| 证书与 PHP | Let's Encrypt HTTP-01/DNS-01、自动续签、多 DNS 提供商、PHP 版本与参数配置 |
| 数据库 | MySQL/MariaDB 联动建库、改密、导出/导入、优化，仅管理 `site_*` 库 |
| 备份与告警 | 站点/数据库备份、保留份数、6 类告警、4 种通知渠道、配置漂移告警 |
| 平台与自动化 | 计划任务、API Token、两步验证、操作审计、资源指标、配置历史 |

<details>
<summary>完整功能清单</summary>

### 站点级（19 个功能页签）

| # | 功能 | 能配什么 |
|---:|---|---|
| 1 | 基本信息 | 多域名、根目录、运行用户/组、运行目录、符号链接、自定义 404、监听端口、到期时间、备注 |
| 2 | 文件管理 | 浏览、上传、编辑、新建、重命名、删除、下载、zip/tar.gz、解压、远程 URL 下载、chmod、递归搜索 |
| 3 | 子目录绑定 | 将 `/blog` 等路径前缀映射到独立目录 |
| 4 | 访问限制 | IP 黑白名单、HTTP 方法白名单、HTTP Basic Auth |
| 5 | 流量限制 | 单连接限速、单 IP 请求频率、月流量配额 |
| 6 | 伪静态 | 自定义 rewrite 规则或规则文件 |
| 7 | 默认文档 | 自定义 index 优先级 |
| 8 | 配置文件 | 自定义 nginx 片段 |
| 9 | SSL | 证书绑定、强制 HTTPS、HSTS、TLS 协议、OCSP、HTTP/2 |
| 10 | PHP | 版本切换、FPM socket、执行时间、内存限制、禁用函数、自定义 php.ini |
| 11 | 数据库 | 联动建库、建用户、授权、删站联动清理 |
| 12 | 重定向 | 301/302/303/307/308 |
| 13 | 反向代理 | 多上游、路径前缀、WebSocket、SNI、超时、缓存 |
| 14 | 防盗链 | 来源白名单、受保护扩展名、触发状态码 |
| 15 | 防篡改 | 文件哈希基线、检测、自动还原、告警 |
| 16 | 网站安全 | SQLi/XSS/目录穿越拦截、UA 黑名单、敏感路径屏蔽、隐藏版本号、禁 iframe |
| 17 | 网站日志 | 访问/错误日志开关、自定义 log_format、保留天数 |
| 18 | 网站告警 | 5xx、流量配额、证书临期、站点不可访问、文件篡改、nginx 配置异常 |
| 19 | 其他设置 | gzip、上传大小、浏览器缓存、KeepAlive、读写超时、DNS 解析器、静态资源缓存 |

### 平台级

- 证书管理：Let's Encrypt、HTTP-01/DNS-01、阿里云/DNSPod/腾讯云/Cloudflare、自动续签、证书批量绑定。
- 数据库中心：`site_*` 库列表、改密、导出/导入、优化、连接信息复制。
- 流量统计：日志偏移增量采集、按日拆分、UV、状态码分布。
- 计划任务：Shell、站点备份、数据库备份、日志切割、释放内存、访问 URL。
- 两步验证：TOTP、10 枚一次性恢复码、恢复登录邮件提醒。
- 操作审计：写操作与登录事件、来源 IP、浏览器会话与机器 Token 区分。
- 系统指标：CPU、内存、磁盘、负载、网络、进程数、实时曲线与 72 小时持久化趋势。
- 配置历史：成功下发快照、diff、回滚、漂移告警。
- 软件商店：只读目录与安装检测，不自动安装/卸载。

</details>

<a id="architecture"></a>

## 架构与安全

- `driver.Driver` 收敛宿主机与 Docker 运行时差异，业务逻辑复用。
- `ApplyAllConfig` 是唯一 nginx 配置写入入口：渲染 → 写盘 → `nginx -t` → reload → 失败回滚。
- 坏站点渲染失败时被隔离，其余站点继续下发。
- 写操作强制 POST；只读 Token 不能通过 GET 触发状态变更。
- `shell` 是独立授权位，不会从 `write` 自动推导。
- 客户端 IP 默认只信任直连地址，只有配置 `-trusted-proxy` 后才采信转发头。
- 版本号唯一源为 `internal/version/version.go`，由常驻测试门禁保护。

<a id="docs"></a>

## 文档索引

| 文档 | 内容 |
|---|---|
| [部署与运维](docs/DEPLOYMENT.md) | 环境要求、裸机/Docker 部署、升级回滚、卸载、排障、权限建议 |
| [使用说明](docs/USAGE.md) | 功能操作、字段含义、生效条件、API 速查 |
| [迁移指南](docs/MIGRATION.md) | SitePanel → ZhiweiPanel 破坏性迁移 |
| [Roadmap](docs/ROADMAP.md) | 当前方向与候选事项 |
| [Agent 操作契约](docs/AGENT.md) | 面向 AI/CI 的认证、端点、副作用与红线 |
| [CHANGELOG](docs/CHANGELOG.md) | 版本迭代记录 |
| [安全报告](docs/SECURITY-v0.1.0.md) | 历史安全审查与修复依据 |
| [审计报告](docs/audit/) | API、鉴权、前端、调度与告警审计 |

<a id="quality"></a>

## 质量状态

- CI 在 Linux、Windows、macOS 上执行 `gofmt`、`go build`、`go vet`、`go test`。
- Linux Docker job 构建镜像并检查面板 API、nginx 进程、`nginx -t` 和启动日志。
- Release 提供 Linux amd64/arm64 静态二进制与 `checksums.txt`。
- 版本一致性由 `internal/version/version_test.go` 常驻门禁保护。

[查看 CI 运行结果](https://github.com/chinayury/ZhiweiPanel/actions/workflows/ci.yml)

<a id="faq"></a>

## FAQ

**为什么面板需要 root？**

`nginx -t`、reload、证书写入和部分系统操作需要特权。当前没有非 root reload 通道，详见[权限说明](docs/DEPLOYMENT.md#十权限与安全建议)。

**Docker 和裸机怎么选？**

Docker 便于隔离和重建；裸机 directly 管理宿主机 nginx。两者共用同一业务核心，但数据路径和运维方式不同。

**必须安装 MariaDB 吗？**

面板元数据使用 SQLite。只有启用站点数据库联动时才需要 MySQL/MariaDB。

**备份可以一键恢复吗？**

当前站点恢复提供 nginx 配置预览，数据文件需要按部署文档自行解包恢复。

**安全入口路径等于认证吗？**

不等于。它只遮蔽浏览器 UI，`/api` 与 `/ws` 仍保持稳定路径，真正的边界是会话和 API Token。

更多排障请查看[部署文档 §8](docs/DEPLOYMENT.md#八常见问题排障)。

<a id="limitations"></a>

## 已知限制

1. 面板以 root 运行，当前不提供非 root reload 通道。
2. Shell 计划任务不是沙箱；危险命令检查只是误操作护栏。
3. 单管理员设计，无多用户、RBAC 或 SSO。
4. 备份仅本地存储，单文件上限 100MB，站点备份排除访问日志。
5. 站点恢复目前只提供 nginx 配置预览，数据文件需手工恢复。
6. 配置回滚只恢复 nginx 配置，不回滚数据库。
7. 通知渠道的 SSRF 防护仍存在 DNS 重绑定窗口，详见 Roadmap。
8. 远程下载允许私网地址，不要用于抓取不可信 URL。
9. 审计只记录写操作与登录事件，保留最近 5000 条。
10. 数据库中心只管理 `site_*` 库；Docker 使用数据库客户端时需要可见的 socket 与 `mysql-root.cnf`。
11. 文件压缩/解压有硬上限，超出直接报错，不做自动分卷。

<a id="contributing"></a>

## 参与贡献

欢迎提交 Issue 和 Pull Request。请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md)，安全问题遵循 [SECURITY.md](SECURITY.md)。

如果这个项目对你有帮助，欢迎点一个 Star，让更多需要轻量建站面板的人找到它。

<a id="license"></a>

## 许可与信息

- 开发者：智维ITMSKY
- 官网：http://www.itmsky.com
- 许可证：GNU Affero General Public License v3.0 or later（AGPL-3.0-or-later）
- 如果你修改本程序并通过网络向公众提供服务，需要向该服务使用者提供对应修改后的完整源代码。

详见 [LICENSE](LICENSE)。
