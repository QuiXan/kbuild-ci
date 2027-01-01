放要应用的补丁，支持 `.patch` / `.diff`。

- 应用哪些补丁、按什么顺序，由 `build.env` 的 `PATCHES=` 决定；
  **不会自动应用本目录下的全部文件**；
- 以 `From ` 开头的 mbox 补丁（`git format-patch` 产物）用 `git am`；
- 其他补丁用 `git apply`，应用后会提交到内核树的临时分支上保持工作区干净；
- 应用失败（冲突）时 CI 直接失败；
- `huawei-trt-tl10-7.1.3.patch` 已按当前上游的 Lenovo panel 上下文重新生成（2026-12-31）。
