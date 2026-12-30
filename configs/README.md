在这里放完整的 kernel `.config`，文件名与 `build.env` 里的 `CONFIG=` 对应。

- 必须是完整配置（包含 `CONFIG_*` 行）；CI 会用 `make olddefconfig` 补齐新增符号；
- 与提交版本的差异会保存为 `out/config.diff`，原始文件保存为 `out/config.submitted`；
- 建议关闭 `CONFIG_DEBUG_INFO` / BTF 等大体积选项，否则 artifact 和磁盘都会很紧张。
