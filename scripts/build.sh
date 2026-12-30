#!/usr/bin/env bash
# Build a Debian kernel image package (bindeb-pkg) from build.env.
# Expects the upstream kernel checkout at ./linux.
set -euo pipefail

ROOT="${GITHUB_WORKSPACE:-$PWD}"
SRC="$ROOT/linux"
OUT="$ROOT/out"

: "${ARCH:?ARCH is not set}"
: "${CONFIG:?CONFIG is not set}"
CROSS_COMPILE="${CROSS_COMPILE:-}"
PATCHES="${PATCHES:-}"

CONFIG_PATH="$CONFIG"
case "$CONFIG_PATH" in
  /*) ;;
  *) CONFIG_PATH="$ROOT/$CONFIG" ;;
esac

mkdir -p "$OUT"
rm -f "$OUT"/*.deb
rm -f "$ROOT"/linux-image-*.deb "$ROOT"/linux-headers-*.deb \
      "$ROOT"/linux-libc-dev_*.deb "$ROOT"/*.buildinfo "$ROOT"/*.changes

kbuild() {
  make -C "$SRC" ARCH="$ARCH" CROSS_COMPILE="$CROSS_COMPILE" "$@"
}

# --- patches ---------------------------------------------------------------
echo "::group::Apply selected patches"
git -C "$SRC" config user.name "kernel-ci"
git -C "$SRC" config user.email "kernel-ci@users.noreply.github.com"

if [ -n "$PATCHES" ]; then
  for patch in $PATCHES; do
    case "$patch" in
      /*) ;;
      *) patch="$ROOT/$patch" ;;
    esac
    echo ">>> $(basename "$patch")"
    if head -n 1 "$patch" | grep -q '^From '; then
      # mbox（git format-patch 产物），git am 会直接提交
      git -C "$SRC" am "$patch"
    else
      git -C "$SRC" apply --check "$patch"
      git -C "$SRC" apply "$patch"
      # 提交后工作区保持干净，方便后续 mbox 补丁和版本号计算
      git -C "$SRC" add -A
      git -C "$SRC" commit -q -m "Apply $(basename "$patch")"
    fi
  done
else
  echo "no patches selected in PATCHES"
fi
echo "::endgroup::"

# --- config ----------------------------------------------------------------
echo "::group::Configure"
cp "$CONFIG_PATH" "$SRC/.config"
kbuild olddefconfig
config_changed=0
if diff -u "$CONFIG_PATH" "$SRC/.config" > "$ROOT/config.diff"; then
  echo "olddefconfig left the config unchanged"
  rm -f "$ROOT/config.diff"
else
  config_changed=1
  echo "olddefconfig adjusted the submitted config (first 80 lines):"
  head -n 80 "$ROOT/config.diff" || true
fi
echo "::endgroup::"

# --- build -----------------------------------------------------------------
echo "::group::Build bindeb-pkg"
# -d：跳过 dpkg 对交叉编译 target 架构 Build-Depends 的检查
# （host 侧依赖已安装，arm64 的 libssl-dev 等不需要）
DEB_BUILD_OPTIONS="parallel=$(nproc)" kbuild -j"$(nproc)" bindeb-pkg DPKG_FLAGS="-d"
echo "::endgroup::"

# --- collect ---------------------------------------------------------------
echo "::group::Collect linux-image package"
mapfile -t debs < <(
  find "$ROOT" "$SRC" -maxdepth 1 -name 'linux-image-*.deb' \
    ! -name '*-dbg_*' -print 2>/dev/null | sort -u
)
if [ "${#debs[@]}" -eq 0 ]; then
  echo "::error::no linux-image-*.deb found under $ROOT or $SRC"
  ls -la "$ROOT" | head -50 || true
  exit 1
fi
for deb in "${debs[@]}"; do
  cp -v "$deb" "$OUT/"
done
echo "::endgroup::"

# --- summary ---------------------------------------------------------------
{
  echo "## Kernel image build"
  echo ""
  echo "- Upstream: \`${UPSTREAM_REPO:-?}\` @ \`${UPSTREAM_REF:-default}\`"
  echo "- Config: \`$CONFIG\`"
  echo "- Patches: \`${PATCHES:-none}\`"
  echo "- Arch: \`$ARCH\`"
  echo "- Commit: \`${GITHUB_SHA:-?}\`"
  echo "- Artifact: \`${ARTIFACT_NAME:-?}\`"
  if [ "$config_changed" = "1" ]; then
    echo "- Note: \`make olddefconfig\` adjusted the submitted config; see the build log."
  fi
  echo ""
  echo "Uploaded packages:"
  for deb in "${debs[@]}"; do
    echo "- \`$(basename "$deb")\`"
  done
} >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

ls -lh "$OUT"
