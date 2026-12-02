# 容器构建输入与运行时依赖

从工作树执行 `docker build -f deploy/Dockerfile .` 时，Docker 根据根目录的 `.dockerignore` 筛选输入。现已把存放本地计划和测试配置的 `.zcode/` 加入排除列表，与该目录的 Git 忽略规则对齐。[Docker 构建上下文](https://docs.docker.com/build/concepts/context/#dockerignore-files)

HestiaCP 更新了自行编译 nginx 所用的 OpenSSL 版本。智维面板通过 Alpine 安装 nginx，已有镜像中仍可保留 3.5.9-r0。Dockerfile 将 libssl3 和 libcrypto3 的版本下限设为 Alpine 3.24 提供的 3.5.10-r0，后续补丁仍可随镜像重建安装。[HestiaCP #6105](https://github.com/hestiacp/hestiacp/pull/6105) · [Alpine 软件包](https://pkgs.alpinelinux.org/package/v3.24/main/x86_64/libssl3)

1Panel 修复了切换 PHP 版本时丢失路径认证配置的问题。智维面板在 nginx 的 server 层生成站点认证配置，并在更新站点时保留已有密码哈希。Infinite OS 的持久终端需要管理 tmux 会话，超出当前建站面板的功能范围。[1Panel #14594](https://github.com/1Panel-dev/1Panel/pull/14594) · [Infinite OS v0.3.5](https://github.com/goinfinite/os/releases/tag/v0.3.5)
