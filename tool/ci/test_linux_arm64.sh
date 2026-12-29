#!/bin/bash
# Local x64 smoke test without registering a system-wide binfmt handler.
set -euo pipefail

archive=${1:?Usage: test_linux_arm64.sh <linux-arm64.tar.gz>}
export sysroot=${HUARUNWIN_ARM64_SYSROOT:?Missing ARM64 sysroot}
export emulator=${QEMU_AARCH64:-qemu-aarch64}
[[ -f "$archive" && -d "$sysroot/usr/lib/aarch64-linux-gnu" ]]
command -v "$emulator" >/dev/null
command -v xwininfo >/dev/null
export test_root
test_root=$(mktemp -d "${RUNNER_TEMP:-/tmp}/huarunwin-arm64.XXXXXXXX")
trap 'rm -rf -- "$test_root"' EXIT
mkdir "$test_root/app" "$test_root/profile"
tar -xzf "$archive" -C "$test_root/app"
python3 "$(dirname "$0")/check_arm64.py" linux "$test_root/app"

# Emulate the child too. Only this disposable extraction gets a launcher;
# the original ELF and the distributed archive remain byte-for-byte intact.
mv "$test_root/app/FlClashCore" "$test_root/app/FlClashCore.elf"
cat > "$test_root/app/FlClashCore" <<'CORE'
#!/bin/bash
exec "$emulator" -L "$sysroot" -E LD_LIBRARY_PATH="$guest_libs" "$test_root/app/FlClashCore.elf" "$@"
CORE
chmod +x "$test_root/app/FlClashCore"
export guest_libs="$sysroot/usr/lib/aarch64-linux-gnu:$test_root/app/lib:$test_root/app"
export GDK_BACKEND=x11 GALLIUM_DRIVER=softpipe LIBGL_ALWAYS_SOFTWARE=1 LP_NUM_THREADS=1
export NO_AT_BRIDGE=1 GSETTINGS_BACKEND=memory
xvfb-run --auto-servernum --server-args='-screen 0 1280x800x24' bash -eu -s <<'SMOKE'
export XDG_CONFIG_HOME="$test_root/profile/config" XDG_DATA_HOME="$test_root/profile/data"
export XDG_CACHE_HOME="$test_root/profile/cache"
log="$test_root/app.log"
setsid "$emulator" -L "$sysroot" -E LD_LIBRARY_PATH="$guest_libs" \
  -E LIBGL_DRIVERS_PATH="$sysroot/usr/lib/aarch64-linux-gnu/dri" \
  "$test_root/app/huarunwin" > "$log" 2>&1 &
pid=$!
cleanup() {
  kill -TERM -- "-$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
}
trap cleanup EXIT
for i in {1..90}; do
  sleep 1
  kill -0 "$pid" 2>/dev/null || break
  if (( i >= 35 )) && grep -q 'IPC Connected' "$log" && grep -q 'Core RPC engine.state' "$log"; then
    xwininfo -root -tree > "$test_root/windows"
    if grep -Eq '"(华润赢|huarunwin)"' "$test_root/windows"; then
      echo "ARM64 window and core communication verified under QEMU after $i seconds."
      exit 0
    fi
  fi
done
tail -20 "$log" >&2
echo 'ARM64 application exited early or window/core checks failed' >&2
exit 1
SMOKE
