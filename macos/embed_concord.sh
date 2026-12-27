#!/bin/sh
set -eu

artifacts="$PROJECT_DIR/../third_party/FlClash/libclash"
destination="$TARGET_BUILD_DIR/$EXECUTABLE_FOLDER_PATH"
mkdir -p "$destination"
for name in FlClashCore libconcord_tsnet.dylib; do
  set --
  for arch in $ARCHS; do
    case "$arch" in
      arm64) target=arm64 ;;
      x86_64) target=x64 ;;
      *) echo "Unsupported macOS architecture: $arch" >&2; exit 1 ;;
    esac
    root="$artifacts/embedded-macos-$target"
    revision=$(cat "$root/current")
    case "$revision" in ''|*[!0-9a-f]*) echo "Invalid Concord artifact set" >&2; exit 1;; esac
    file="$root/$revision/$name"
    /usr/bin/lipo "$file" -verify_arch "$arch"
    set -- "$@" "$file"
  done
  /usr/bin/lipo -create "$@" -output "$destination/$name"
  chmod 755 "$destination/$name"
  /usr/bin/codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$destination/$name"
done
