#!/usr/bin/env bash
set -euo pipefail

if (( $# > 1 )); then
  echo 'Usage: bash scripts/check-iphone-wsl.sh [device-udid]' >&2
  exit 2
fi

source "$(dirname "${BASH_SOURCE[0]}")/iphone-wsl-env.sh"
printf 'usbmux socket: %s\n' "${USBMUXD_SOCKET_ADDRESS:-system default}"

for tool in xtool ideviceinfo unzip; do
  if ! command -v "$tool" >/dev/null; then
    printf 'Missing %s. Run bash scripts/setup-iphone-wsl.sh in Ubuntu on WSL.\n' "$tool" >&2
    exit 1
  fi
done

xtool --version
status=0
if auth=$(timeout 15s xtool auth status) && [[ "$auth" == 'Logged in.'* ]]; then
  echo 'Apple Developer login is saved.'
else
  echo 'Apple Developer login is unavailable. Run PATH="$HOME/.local/bin:$PATH" xtool auth login in WSL.' >&2
  status=1
fi

device=()
if (( $# == 1 )); then
  device=(-u "$1")
fi
if name=$(timeout 15s ideviceinfo "${device[@]}" -k DeviceName) && [[ -n "$name" ]]; then
  printf 'Paired iPhone: %s\n' "$name"
else
  echo 'Could not read the iPhone. Unlock it, accept Trust, and confirm it appears in Apple Devices on Windows.' >&2
  echo 'Check the Windows relay with setup-iphone-windows.ps1 -Check. Detach the phone from usbipd if attached.' >&2
  status=1
fi

if ! devices=$(timeout 15s xtool devices) || [[ "$devices" != *' [usb]:'* ]]; then
  echo 'xtool did not find a USB iPhone. Check the relay and device pairing.' >&2
  status=1
fi
[[ -z "$devices" ]] || printf '%s\n' "$devices"
exit "$status"
