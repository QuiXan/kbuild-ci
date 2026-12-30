# kbuild-ci

用 GitHub Actions 编译 Linux 内核的「配方」仓库：**一个分支 = 一套构建配方**
（上游内核 + 补丁 + .config），push 后自动拉取上游、应用补丁、用提交的 config
编译，并把产物打包成 workflow artifact。

## 分支模型

- `main`：模板和文档。`build.env` 留空，CI 会自动跳过，不会报红。
- 其他分支：每个分支放一套配方，互不干扰，例如：

| 分支 | 上游仓库 | 上游 ref |
| --- | --- | --- |
| `msm89x7/7.1.3` | `msm89x7-mainline/linux` | `msm89x7/7.1.3` |
| `msm8916/7.0` | `msm8916-mainline/linux` | `wip/msm8916/7.0` |
| `msm8953/master` | `msm8953-mainline/linux` | `master` |

不同内核版本的 config 和补丁经常互不兼容，所以按分支隔离最省心；每个分支的
`build.env` 可以指向不同的上游仓库和 ref。

workflow 在哪个分支被 push，就用哪个分支里的 workflow。以后修改了 `main` 上的
workflow/脚本，需要合回各 recipe 分支：

```bash
git switch msm89x7/7.1.3
git merge main
```

## 目录

```
.github/workflows/kernel.yml   CI 入口
scripts/build.sh               打补丁 → olddefconfig → 编译 → 收集产物
build.env.example              配方示例，复制为 build.env 后修改
build.env                      当前分支的配方；main 上为空
configs/                       完整 kernel .config
patches/                       补丁
```

## 快速开始

```bash
# 1. 从 main 建 recipe 分支
git switch -c msm89x7/7.1.3

# 2. 写配方
cp build.env.example build.env
# 编辑 build.env（UPSTREAM_REPO / UPSTREAM_REF / CONFIG ...）

# 3. 放 config 和补丁
cp /path/to/.config configs/msm89x7.config
cp /path/to/*.patch patches/

# 4. 提交并 push
git add build.env configs patches
git commit -m "msm89x7: add 7.1.3 recipe"
git push -u origin msm89x7/7.1.3
```

push 后 Actions 自动运行；之后只改 config、补丁或 `build.env` 也会重新编译。

## build.env 字段

| 字段 | 必填 | 说明 |
| --- | --- | --- |
| `UPSTREAM_REPO` | 是 | GitHub 仓库，格式 `owner/repo` |
| `UPSTREAM_REF` | 否 | 分支 / tag / commit；留空用仓库默认分支 |
| `ARCH` | 否 | 默认 `arm64` |
| `CROSS_COMPILE` | 否 | 交叉编译器前缀，如 `aarch64-linux-gnu-`；x86 留空 |
| `CONFIG` | 是 | 完整 `.config` 相对仓库根的路径 |
| `TARGETS` | 否 | `make` 目标，默认 `Image.gz modules dtbs` |
| `ARTIFACTS` | 否 | 需要打包的产物，相对内核源码根，支持通配符 |
| `PACKAGE_MODULES` | 否 | `1` 时额外生成 `modules.tar.gz`，默认 `0` |

## CI 流程

1. checkout 配方仓库的当前分支；
2. 读取 `build.env`，为空则跳过；
3. `actions/checkout` 拉取上游内核（shallow clone）；
4. 清理 runner 磁盘、安装编译依赖；
5. 按文件名顺序应用 `patches/` 下的补丁：
   - `From ` 开头的 mbox 补丁用 `git am`；
   - 其余用 `git apply --check` + `git apply`，冲突直接失败；
6. 把 `CONFIG` 复制为 `.config`，跑 `make olddefconfig`，与提交版本的 diff
   保存为 `out/config.diff`；
7. `make -j$(nproc) <TARGETS>`；
8. `PACKAGE_MODULES=1` 时 `modules_install`（strip 后）打成 `modules.tar.gz`；
9. 把 `ARTIFACTS` 收集到 `out/`，上传 artifact，名字为
   `kernel-<分支名>-<短 sha>`。

## 产物

- `out/` 下按 `ARTIFACTS` 收集的文件（保留相对路径）；
- `out/config.submitted` 和（如果 olddefconfig 有改动）`out/config.diff`；
- `out/modules.tar.gz`（开启 `PACKAGE_MODULES` 时）。

## 注意与限制

- GitHub 托管 runner 单 job 最长 **6 小时**，磁盘约 14 GB；workflow 会先删掉
  .NET / Android SDK 等腾空间。**不要打开 `CONFIG_DEBUG_INFO` / BTF / LTO**，
  否则体积和耗时可能爆掉。
- 公开仓库标准 runner 免费；私有仓库按套餐消耗分钟数。
- Free 计划 artifact 存储只有 500 MB，模块包较大时注意保留天数或只传
  `Image.gz` / dtb / `.config` / `System.map`。
- `make olddefconfig` 会为新增 Kconfig 符号补默认值，最终配置以 runner 里的
  `.config` 为准；`out/config.diff` 可以看它改了什么。
- 上游是私有仓库时，在仓库 Secrets 里加 `UPSTREAM_TOKEN`（有 `contents:read`
  权限即可）。
- 补丁按文件名排序应用，顺序敏感时用 `0001-xxx.patch` 这样的前缀。
- 分支名可以带 `/`，artifact 名里的 `/` 会被替换成 `-`。
- 需要更大机器时改 `runs-on`（自托管或 larger runner）。

## 可选扩展（当前未实现）

- ccache 加速重复构建；
- 传入 `Image.gz`-dtb / boot.img 打包步骤（mkbootimg、magiskboot）；
- 把补丁放到单独的仓库，在 workflow 里额外 checkout 一次；
- 单分支 + 多目录 / matrix（同一内核版本对应很多设备配置时更合适）。
