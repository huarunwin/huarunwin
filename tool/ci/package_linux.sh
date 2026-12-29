#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/../.."
[[ ${ASSET_STEM:-} =~ ^HuarunWin-[A-Za-z0-9._-]+$ ]] || {
  echo 'Missing or invalid ASSET_STEM' >&2
  exit 1
}

case "$(uname -m)" in
  x86_64|amd64) ;;
  *) echo 'Linux packages must be built on an amd64 runner' >&2; exit 1 ;;
esac

arch=${1:-amd64}
case "$arch" in
  amd64) target=x64 ;;
  arm64) target=arm64 ;;
  *) echo 'Unsupported Linux architecture' >&2; exit 1 ;;
esac
bundle="$PWD/build/linux/$target/release/bundle"
output="$PWD/build/release/packages"
stage="$PWD/build/release/linux-$arch"
for required in \
  "$bundle/huarunwin" \
  "$bundle/FlClashCore" \
  "$bundle/HuarunWinProxyHelper" \
  "$bundle/manifest.json" \
  "$bundle/lib/libapp.so" \
  "$bundle/data/icudtl.dat" \
  "$bundle/data/flutter_assets" \
  "$bundle/lib/libflutter_linux_gtk.so"; do
  [[ -e "$required" ]] || { echo "Missing Flutter bundle entry: $required" >&2; exit 1; }
done
[[ -x "$bundle/huarunwin" ]] || { echo 'Linux launcher is not executable' >&2; exit 1; }
if [[ "$arch" == arm64 ]]; then
  python3 tool/ci/check_arm64.py linux "$bundle"
fi

rm -rf "$stage"
mkdir -p "$output" "$stage"
cp -a "$bundle/." "$stage/"
cp linux/win.huarun.huarunwin.desktop "$stage/"
cp assets/brand/huarun-icon.png "$stage/win.huarun.huarunwin.png"

package="$output/${ASSET_STEM}-linux-$arch.tar.gz"
rm -f "$package"
tar -czf "$package" -C "$stage" .
tar -tzf "$package" >/dev/null
[[ -s "$package" ]] || { echo 'Empty Linux package' >&2; exit 1; }
echo "Packaged $(basename "$package")"
