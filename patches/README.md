在这里放要应用到上游内核的补丁，支持 `.patch` / `.diff`：

- 按文件名排序依次应用；顺序敏感时用 `0001-xxx.patch`、`0002-xxx.patch` 前缀；
- 以 `From ` 开头的 mbox 补丁（`git format-patch` 产物）用 `git am`；
- 其他补丁用 `git apply`，应用失败（冲突）时直接让 CI 失败；
- 补丁在 config 之前应用，因此补丁里可以包含新的 Kconfig 符号。
