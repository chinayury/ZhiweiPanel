# 参与贡献

感谢你关注智维面板。提交 Issue 或 Pull Request 前，请先阅读本文。

## 本地开发

### 环境要求

- Go：以 `go.mod` 的 `go` 指令为准。
- 前端：原生 ES Module，无 npm、无打包步骤。
- 面板运行时：Linux；Windows/macOS 可用于编译和部分单元测试。

### 启动与验证

```bash
go run . -version
go build ./...
go vet ./...
go test ./...
```

修改 Go 文件后执行：

```bash
gofmt -w <改动的文件>
```

前端文件位于 `web/`，由 `go:embed` 内嵌，修改后重启面板即可生效。

## Pull Request 要求

- 一个 PR 只解决一个清晰的问题，避免夹带无关重构。
- 提交信息使用 Conventional Commits，例如 `fix: ...`、`feat: ...`、`docs: ...`。
- 新增或修改行为必须补充测试，覆盖正常、边界和异常场景。
- 文档、README、CHANGELOG 与代码保持同步。
- 版本号只修改 `internal/version/version.go`，不要手动散落到其他文件。
- 不提交 `.env`、密钥、日志、数据库、构建产物或本地绝对路径。
- 涉及部署、证书、nginx 或数据库的改动，请说明兼容性和回滚方式。

## Issue 要求

- 提交 Bug 前，请先搜索现有 Issue。
- 提供版本、部署方式（裸机/Docker）、复现步骤、预期结果、实际结果和脱敏日志。
- 不要公开 Token、密码、私钥、真实服务器地址或未脱敏的站点数据。

## 安全问题

请勿在公开 Issue 中提交安全问题。按照 [SECURITY.md](SECURITY.md) 使用私密渠道报告。

## 行为准则

参与项目社区时请遵守 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)。
