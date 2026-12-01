#!/usr/bin/env bash
set -euo pipefail

if (( $# < 1 || $# > 2 )); then
  echo 'Usage: bash scripts/install-iphone.sh <vie-app-ios-unsigned.zip> [device-udid]' >&2
  exit 2
fi

if [[ ! -f "$1" ]]; then
  printf 'iOS build archive not found: %s\n' "$1" >&2
  exit 2
fi
archive=$(realpath -- "$1")

source "$(dirname "${BASH_SOURCE[0]}")/iphone-wsl-env.sh"
for tool in xtool unzip; do
  if ! command -v "$tool" >/dev/null; then
    printf 'Missing %s. On Windows, run bash scripts/setup-iphone-wsl.sh from Ubuntu on WSL.\n' "$tool" >&2
    exit 1
  fi
done

device=(--usb)
if (( $# == 2 )); then
  device+=(--udid "$2")
fi

staging=$(mktemp -d /tmp/vie-iphone.XXXXXXXX)
trap 'rm -rf -- "$staging"' EXIT
unzip -q "$archive" -d "$staging"
app="$staging/Runner.app"
if [[ ! -x "$app/Runner" || ! -s "$app/Info.plist" ]]; then
  echo 'Expected the unsigned device archive containing Runner.app from mobile CI.' >&2
  exit 1
fi

xtool install "${device[@]}" "$app"
