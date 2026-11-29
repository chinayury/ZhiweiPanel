# 构建工具链与托管运行器

Go 1.26.11 修复了标准库 `net/http` 等组件的问题。面板以 `go.mod` 声明构建要求，测试与发布工作流读取同一版本，Docker 构建阶段使用相应的官方 Go 镜像。[Go 发布记录](https://go.dev/doc/devel/release#go1.26.minor)

GitHub 托管运行器已移除 Node 20。Checkout 和 Setup Go 改用支持 Node 24 的版本，源代码检出、Go 缓存、测试矩阵与发布产物命名沿用原设置。[运行器变更](https://github.blog/changelog/2026-09-23-node-20-is-no-longer-available-in-github-actions/)

| 来源 | 项目取舍 |
| --- | --- |
| [1Panel 发布记录](https://github.com/1Panel-dev/1Panel/releases/tag/v2.5.1) | 面板沿用按系统架构分发静态二进制，机器学习运行时和多节点安装不在此部署形态内。 |
| [HestiaCP 支持的系统](https://hestiacp.com/docs/introduction/getting-started) | 保留面板现有的宿主机兼容范围，构建工具链升级与系统发行版选择独立。 |
| [Infinite OS 容器部署](https://github.com/goinfinite/os) | 现有 Docker 部署已封装 nginx 与面板，并通过数据卷保留站点配置。 |
