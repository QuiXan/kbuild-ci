# kbuild-ci

用 GitHub Actions 编译 Linux 内核 Debian 镜像包的配方仓库。

只使用 `main` 分支；仓库里可以放**多个内核配置**和**多个补丁**，每次构建由
`build.env` 指定上游仓库、用哪个 config、按什么顺序应用哪些补丁。CI 运行
`make bindeb-pkg`，最终只上传生成的 `linux-image-*.deb`。

## 目录

```
build.env                      本次构建的变量（上游、config、补丁列表、架构）
build.env.example              示例
configs/                       多个完整内核 .config，由 build.env 的 CONFIG 选一个
patches/                       多个补丁，由 build.env 的 PATCHES 按顺序选择
scripts/build.sh               打补丁 → olddefconfig → bindeb-pkg → 收集 image deb
.github/workflows/kernel.yml   CI 入口
```

## build.env

| 变量 | 必填 | 说明 |
| --- | --- | --- |
| `UPSTREAM_REPO` | 是 | 上游仓库：`owner/repo` 或 `https://github.com/owner/repo` |
| `UPSTREAM_REF` | 否 | 分支 / tag / commit；留空用仓库默认分支 |
| `CONFIG` | 是 | 其中一个 config 的路径，例如 `configs/msm89x7.config` |
| `PATCHES` | 否 | 空格分隔的补丁路径，**按顺序应用，只应用这里列出的** |
| `ARCH` | 否 | 默认 `arm64` |
| `CROSS_COMPILE` | 否 | 交叉编译器前缀，如 `aarch64-linux-gnu-`；x86 留空 |

## 用法

1. 把完整 config 放进 `configs/`（可以放多个）；
2. 编辑 `build.env` 的 `CONFIG` 和 `PATCHES`；
3. commit 并 push 到 `main`，或在 Actions 页面手动 `workflow_dispatch`；
4. 下载 artifact，名字是 `linux-image-<config 名>-<短 sha>`，里面只有
   `linux-image-*.deb`。

当前 `build.env` 的 `CONFIG` 指向本地构建用的
`configs/trt-tl10_v7.1.3-r1-local.config`；仓库里还保留着
`configs/trt-tl10_v7.1.3-r1_defconfig`（多启用了一些驱动/模块）。新增 config
时把文件放进 `configs/`，改 `CONFIG` 一行即可；如果 `CONFIG` 指向的文件
不存在，CI 会跳过（绿色并显示 notice）。

## CI 做了什么

1. checkout 本仓库，读取 `build.env`，校验上游地址、config 和补丁文件；
2. 用 `actions/checkout` 拉取上游内核（shallow clone）；
3. 清理 runner 磁盘、安装编译和 Debian 打包依赖；
4. 按 `PATCHES` 的顺序应用补丁：
   - `From ` 开头的 mbox 补丁用 `git am`；
   - 其他补丁用 `git apply`，应用后提交，保持工作区干净；
   - 覆盖失败（冲突）直接让 CI 失败；
5. 复制 `CONFIG` 为 `.config`，跑 `make olddefconfig`；与提交版本的 diff
   会写进日志，并保存在 `config.diff`；
6. `make -j$(nproc) bindeb-pkg`（带 `DEB_BUILD_OPTIONS=parallel=...`）；
7. 从仓库根目录收集 `linux-image-*.deb`，排除 `-dbg_*`，上传 artifact。

## 产物

- artifact 中只有 `linux-image-*.deb`；
- 不上传 `linux-headers-*.deb`、`linux-libc-dev_*.deb`、`linux-image-*-dbg_*.deb`；
- image 包里包含内核 Image、模块和 dtb（由内核自带的 Debian 打包规则决定）。

## 注意

- 托管 runner 单 job 最长 **6 小时**、磁盘约 14 GB。不要打开
  `CONFIG_DEBUG_INFO` / BTF / LTO，否则耗时和体积可能超出限制（`-dbg` 包
  虽然不会被上传，但构建时仍然会生成并占用磁盘）。
- 公开仓库标准 runner 免费；私有仓库消耗套餐分钟数。
- 上游是私有仓库时，在仓库 Secrets 里加 `UPSTREAM_TOKEN`（`contents:read`）。
- `make olddefconfig` 会为新增 Kconfig 符号补默认值；最终以 runner 里的
  `.config` 为准。
- 补丁顺序敏感时在 `PATCHES` 里按需要排序；不要在 `patches/` 里放一个已经
  被上游合入的补丁，否则会失败。
- Free 计划 artifact 存储只有 500 MB，`linux-image` deb 通常上百 MB，注意
  保留天数（默认 30 天）或下载后删除旧 artifact。
- shallow clone 没有 git tag 时，内核 `scripts/setlocalversion` 会给版本追加
  `+`（与 `CONFIG_LOCALVERSION_AUTO` 无关）；脚本通过设置 `LOCALVERSION=`
  避免。
- 构建通过 `DEB_BUILD_PROFILES` 跳过 `linux-headers` / `-dbg` 包，只生成
  `linux-image`（以及 `linux-libc-dev`），避免交叉编译时去重建 headers 包。

## 可选扩展（当前未实现）

- 多个 config 用 matrix 并行构建；
- ccache 加速重复构建；
- 从另一个仓库拉取补丁；
- 基于 `out/` 的 `.deb` 进一步打包 boot.img（mkbootimg / magiskboot）。
