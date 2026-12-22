#!/usr/bin/env bash
# ---------------------------------------------------------
# 将 workflow_dispatch 选择的可选插件 / 额外 package 写入 OpenWrt .config
#
# 由 openwrt-builder.yml 在 Load custom configuration 之后、
# 「强制目标平台与机型 / make defconfig」之前调用（cwd = openwrt）。
#
# 环境变量：
#   OPT_OPENCLASH / OPT_PASSWALL2 / OPT_MOSDNS / OPT_LUCKY / OPT_WIREGUARD
#       true | false（默认 false）
#   EXTRA_PACKAGES
#       空格 / 逗号分隔的额外 package 名
#   OPTIONAL_PACKAGES_FILE
#       本次追加的包名清单（默认 $RUNNER_TEMP/optional-packages.txt），
#       供 defconfig 之后的自动校验使用
# ---------------------------------------------------------
set -euo pipefail

CONFIG="${1:-.config}"
if [ ! -f "$CONFIG" ]; then
  echo "::error::$CONFIG 不存在，无法应用可选包"
  exit 1
fi

OUT="${OPTIONAL_PACKAGES_FILE:-${RUNNER_TEMP:-/tmp}/optional-packages.txt}"
: > "$OUT"

enable_pkg() {
  local pkg="$1"
  case "$pkg" in
    ''|[-+.]*|*[!A-Za-z0-9._+-]*)
      echo "::error::非法 package 名: '$pkg'"
      exit 1
      ;;
  esac
  sed -i "/^# CONFIG_PACKAGE_${pkg} is not set\$/d; /^CONFIG_PACKAGE_${pkg}=/d" "$CONFIG"
  echo "CONFIG_PACKAGE_${pkg}=y" >> "$CONFIG"
  printf '%s\n' "$pkg" >> "$OUT"
  echo "  + $pkg"
}

disable_pkg() {
  local pkg="$1"
  sed -i "/^CONFIG_PACKAGE_${pkg}=/d; /^# CONFIG_PACKAGE_${pkg} is not set\$/d" "$CONFIG"
  echo "# CONFIG_PACKAGE_${pkg} is not set" >> "$CONFIG"
  echo "  - $pkg"
}

echo "=========================================="
echo "应用可选插件 / 额外软件包"
echo "=========================================="

if [ "${OPT_OPENCLASH:-false}" = "true" ]; then
  echo "--- 插件: OpenClash ---"
  enable_pkg luci-app-openclash
  # OpenClash 硬依赖 dnsmasq-full，与基础配置中的 dnsmasq 互斥
  enable_pkg dnsmasq-full
  disable_pkg dnsmasq
fi

if [ "${OPT_PASSWALL2:-false}" = "true" ]; then
  echo "--- 插件: PassWall 2 ---"
  enable_pkg luci-app-passwall2
fi

if [ "${OPT_MOSDNS:-false}" = "true" ]; then
  echo "--- 插件: MosDNS ---"
  enable_pkg luci-app-mosdns
fi

if [ "${OPT_LUCKY:-false}" = "true" ]; then
  echo "--- 插件: Lucky ---"
  enable_pkg luci-app-lucky
fi

if [ "${OPT_WIREGUARD:-false}" = "true" ]; then
  echo "--- 插件: WireGuard ---"
  enable_pkg kmod-wireguard
  enable_pkg wireguard-tools
  enable_pkg luci-proto-wireguard
fi

if [ -n "${EXTRA_PACKAGES:-}" ]; then
  echo "--- 额外 package: ${EXTRA_PACKAGES} ---"
  set -f
  for pkg in $(printf '%s' "$EXTRA_PACKAGES" | tr ',;\t\r\n' '     '); do
    [ -z "$pkg" ] && continue
    enable_pkg "$pkg"
  done
  set +f
fi

sort -u "$OUT" -o "$OUT"
echo "本次可选包: $(tr '\n' ' ' < "$OUT")"
