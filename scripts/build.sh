#!/usr/bin/env bash
# Build the kernel described by build.env.
# Expects the upstream kernel checkout at ./linux and a clean out/ directory.
set -euo pipefail

ROOT="${GITHUB_WORKSPACE:-$PWD}"
SRC="$ROOT/linux"
OUT="$ROOT/out"
PATCH_DIR="$ROOT/patches"

: "${ARCH:?ARCH is not set}"
: "${CONFIG:?CONFIG is not set}"
CROSS_COMPILE="${CROSS_COMPILE:-}"
TARGETS="${TARGETS:-Image.gz modules dtbs}"
ARTIFACTS="${ARTIFACTS:-System.map .config}"
PACKAGE_MODULES="${PACKAGE_MODULES:-0}"

mkdir -p "$OUT"

kbuild() {
  make -C "$SRC" ARCH="$ARCH" CROSS_COMPILE="$CROSS_COMPILE" "$@"
}

# --- patches ---------------------------------------------------------------
echo "::group::Apply patches"
if [ -d "$PATCH_DIR" ]; then
  shopt -s nullglob
  for patch in "$PATCH_DIR"/*.patch "$PATCH_DIR"/*.diff; do
    echo ">>> applying $(basename "$patch")"
    if head -n 1 "$patch" | grep -q '^From '; then
      # mbox (git format-patch) series
      git -C "$SRC" config user.name "kernel-ci"
      git -C "$SRC" config user.email "kernel-ci@users.noreply.github.com"
      git -C "$SRC" am "$patch"
    else
      git -C "$SRC" apply --check "$patch"
      git -C "$SRC" apply "$patch"
    fi
  done
  shopt -u nullglob
fi
echo "::endgroup::"

# --- config ----------------------------------------------------------------
echo "::group::Configure"
cp "$CONFIG" "$SRC/.config"
cp "$CONFIG" "$OUT/config.submitted"
kbuild olddefconfig
if diff -u "$CONFIG" "$SRC/.config" > "$OUT/config.diff"; then
  echo "olddefconfig left the config unchanged"
  rm -f "$OUT/config.diff"
else
  echo "olddefconfig adjusted the submitted config (first 60 lines):"
  head -n 60 "$OUT/config.diff" || true
fi
echo "::endgroup::"

# --- build -----------------------------------------------------------------
echo "::group::Compile"
read -r -a target_arr <<< "$TARGETS"
kbuild -j"$(nproc)" "${target_arr[@]}"
echo "::endgroup::"

# --- modules ---------------------------------------------------------------
if [ "$PACKAGE_MODULES" = "1" ]; then
  echo "::group::Package modules"
  moddir="$ROOT/modules_out"
  rm -rf "$moddir"
  kbuild modules_install INSTALL_MOD_PATH="$moddir" INSTALL_MOD_STRIP=1
  tar -C "$moddir" -czf "$OUT/modules.tar.gz" lib
  echo "::endgroup::"
fi

# --- collect ---------------------------------------------------------------
echo "::group::Collect artifacts"
(
  cd "$SRC"
  shopt -s nullglob
  read -r -a pattern_arr <<< "$ARTIFACTS"
  for pattern in "${pattern_arr[@]}"; do
    matched=0
    for f in $pattern; do
      matched=1
      cp --parents "$f" "$OUT/"
    done
    if [ "$matched" = 0 ]; then
      echo "::warning::artifact pattern matched nothing: $pattern"
    fi
  done
)
echo "::endgroup::"

# --- summary ---------------------------------------------------------------
{
  echo "## Kernel build"
  echo ""
  echo "- Branch: \`${GITHUB_REF_NAME:-?}\`"
  echo "- Upstream: \`${UPSTREAM_REPO:-?}\` @ \`${UPSTREAM_REF:-default}\`"
  echo "- Arch: \`$ARCH\`"
  echo "- Targets: \`$TARGETS\`"
  echo "- Config: \`$CONFIG\`"
  echo "- Commit: \`${GITHUB_SHA:-?}\`"
  echo "- Artifact: \`${ARTIFACT_NAME:-?}\`"
} >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

ls -lh "$OUT"
