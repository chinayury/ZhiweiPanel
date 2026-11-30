# 裸机安装时保留可用的面板二进制

HestiaCP 的 WP-CLI 安装改用同目录临时文件，检查下载结果和摘要后再替换目标。智维面板的安装脚本原先直接写入安装路径，传输中断可能留下半份二进制。本次采用同目录暂存、拒绝空文件和原子替换。[HestiaCP #6092](https://github.com/hestiacp/hestiacp/pull/6092)

面板 Release 已为每个架构提供 SHA-256。安装时可用 `BIN_SHA256` 指定对应摘要；使用自建镜像源的部署可以沿用原有下载地址。独立 DNS 管理和终端会话属于其他功能，本次仅调整安装脚本的文件替换行为。[1Panel DNS 管理](https://github.com/1Panel-dev/1Panel/pull/14538) · [Infinite OS 终端会话](https://github.com/goinfinite/os/releases/tag/v0.3.5)
