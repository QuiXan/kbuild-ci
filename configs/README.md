放完整的内核 `.config`，可以放多个，由 `build.env` 的 `CONFIG=` 选中其中一个。

- 必须是完整配置（包含 `CONFIG_*` 行）；CI 会用 `make olddefconfig` 补齐新增符号；
- 与提交版本的差异会写进构建日志，并保存为仓库根目录的 `config.diff`；
- 建议关闭 `CONFIG_DEBUG_INFO` / BTF 等大体积选项，否则构建会吃掉磁盘和时间。
