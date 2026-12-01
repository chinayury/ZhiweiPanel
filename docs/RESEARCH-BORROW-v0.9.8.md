# 裸机安装的管理员初始密码

HestiaCP 在生成凭据文件时收紧了访问权限。智维面板的裸机安装脚本原先将管理员初始密码直接写入 systemd 服务文件。本版改为在首次创建管理员时从私有文件读取密码，生成的服务文件只引用路径。[HestiaCP #6027](https://github.com/hestiacp/hestiacp/pull/6027)

MySQL 客户端凭据以前在写完后才收紧权限。安装脚本现在以 0600 权限创建临时文件，完成写入后在同目录替换旧文件。

1Panel 的数据库账户展示面向通用数据库管理。智维面板只管理站点数据库，本次保留现有范围。Infinite OS 的持久终端需要管理独立会话及其权限，本次未引入。[1Panel #14589](https://github.com/1Panel-dev/1Panel/pull/14589) · [Infinite OS 终端会话](https://github.com/goinfinite/os/releases/tag/v0.3.5)
