#!/bin/bash
set -euo pipefail

sdkmanager="${ANDROID_HOME:?Set ANDROID_HOME}/cmdline-tools/latest/bin/sdkmanager"
if [[ ! -x "$sdkmanager" ]]; then
  echo 'Missing Android SDK Command-line Tools (latest)' >&2
  exit 1
fi

# Hosted runners can time out while downloading CMake or SDK packages.
for delay in 10 30; do
  if "$sdkmanager" --install "$@"; then
    exit 0
  fi
  echo "::warning::Android SDK installation failed. Retrying in ${delay}s."
  sleep "$delay"
done
exec "$sdkmanager" --install "$@"
