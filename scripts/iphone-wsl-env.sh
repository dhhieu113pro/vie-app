# Shared environment for the WSL iPhone commands.
export PATH="$HOME/.local/bin:$PATH"

if [[ -n "${WSL_DISTRO_NAME:-}" && -z "${USBMUXD_SOCKET_ADDRESS:-}" ]]; then
  if command -v wslinfo >/dev/null && [[ "$(wslinfo --networking-mode 2>/dev/null)" == mirrored ]]; then
    host=127.0.0.1
  else
    host=$(ip -4 route show default | awk 'NR == 1 { print $3 }')
    if [[ -z "$host" ]]; then
      echo 'Could not find the Windows host for the usbmux relay. Set USBMUXD_SOCKET_ADDRESS or check WSL networking.' >&2
      return 1
    fi
  fi
  export USBMUXD_SOCKET_ADDRESS="$host:27015"
fi
