#!/bin/bash
set -euo pipefail

case "$(uname -m)" in
  arm64) arch=arm64; sha=dd3908cf20959d798c1e06ebe5b72213f0505ce01373b40ce3110975a6cd99c2 ;;
  x86_64) arch=amd64; sha=b6f8e931e4ab497fcde6da8ae4499a58f9d258e55c8a80824a516eae5950a750 ;;
  *) exit 1 ;;
esac

archive="go1.27.3.darwin-$arch.tar.gz"
dir="${ANDROID_BUILD_CACHE:-${RUNNER_TEMP:?}}"
mkdir -p "$dir"
verify() {
  printf '%s  %s\n' "$sha" "$1" | shasum -a 256 -c - >/dev/null
}

if [[ ! -f "$dir/$archive" ]] || ! verify "$dir/$archive"; then
  temp="$(mktemp "$dir/.go.XXXXXXXX")"
  trap 'if [[ -f "$temp" ]]; then unlink "$temp"; fi' EXIT
  curl -fsSL --retry 3 "https://go.dev/dl/$archive" -o "$temp"
  verify "$temp"
  mv "$temp" "$dir/$archive"
  trap - EXIT
fi
tar -xzf "$dir/$archive" -C "${RUNNER_TEMP:?}"
echo "$RUNNER_TEMP/go/bin" >> "${GITHUB_PATH:?}"
