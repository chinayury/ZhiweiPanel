# 目录压缩遇到套接字时的处理

[1Panel #2706](https://github.com/1Panel-dev/1Panel/pull/2706) 在计划任务和快照中排除 `*.sock`。站点目录也可能包含运行中的服务创建的套接字。仅凭后缀筛选会漏掉没有后缀的套接字，也会漏掉以该后缀命名的普通文件。

智维面板在文件管理器收集压缩条目时检查文件类型。ZIP 和 tar.gz 共用此规则，只收录普通文件和目录。空目录可以还原。单独选择套接字时，面板在创建压缩包之前提示没有可压缩的内容。

## 取舍

- [HestiaCP](https://github.com/hestiacp/hestiacp/blob/main/bin/v-backup-user) 允许用户配置备份排除项。套接字和命名管道没有可还原的文件内容，面板可直接识别，无需用户配置过滤规则。
- [Infinite OS](https://github.com/goinfinite/os/blob/main/docs/STATE-AND-UPGRADES.md) 区分持久数据与运行时状态。面板已有数据卷和回滚说明，此次只调整文件管理器的归档范围，站点备份和部署方式保持不变。
