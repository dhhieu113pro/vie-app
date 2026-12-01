#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${WSL_DISTRO_NAME:-}" ]]; then
  echo 'Run this inside Ubuntu on WSL 2.' >&2
  exit 2
fi

export PATH="$HOME/.local/bin:$PATH"
packages=(ca-certificates curl libimobiledevice-utils unzip)
if ! command -v xtool >/dev/null; then
  packages+=(libfuse2t64)
fi
sudo apt-get update
sudo apt-get install -y "${packages[@]}"

if ! command -v xtool >/dev/null; then
  download=$(mktemp)
  trap 'rm -f -- "$download"' EXIT
  curl --fail --location --silent --show-error --retry 3 \
    "https://github.com/xtool-org/xtool/releases/latest/download/xtool-$(uname -m).AppImage" \
    --output "$download"
  mkdir -p "$HOME/.local/bin"
  install -m 755 "$download" "$HOME/.local/bin/xtool"
fi

xtool --version
if ! auth=$(xtool auth status) || [[ "$auth" != 'Logged in.'* ]]; then
  xtool auth login
fi
echo 'Next, run bash scripts/check-iphone-wsl.sh with the iPhone connected.'
