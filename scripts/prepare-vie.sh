#!/usr/bin/env bash
set -euo pipefail

app=$(cd "$(dirname "$0")/.." && pwd)
revision=3739eb6d0b9405552b42834fa6ac6228881bfa57
if [[ "${1:-}" == --revision ]]; then
  printf '%s\n' "$revision"
  exit 0
fi
platform=${1:?usage: scripts/prepare-vie.sh android|ios-device|ios-simulator [native-directory]}
native=${2:-}

case "$platform" in
  android)
    target=aarch64-linux-android
    ;;
  ios-device)
    target=aarch64-apple-ios
    sdk=iphoneos
    ;;
  ios-simulator)
    target=aarch64-apple-ios-sim
    sdk=iphonesimulator
    ;;
  *) echo "Unsupported platform: $platform" >&2; exit 2 ;;
esac

if [[ -z "$native" ]]; then
  if [[ -n "${VIE_CORE_SOURCE:-}" ]]; then
    source=$(cd "$VIE_CORE_SOURCE" && pwd)
    if [[ $(git -C "$source" rev-parse HEAD) != "$revision" ]]; then
      echo "Vie core checkout must match pinned revision $revision" >&2
      exit 1
    fi
  else
    source="$app/.vie/source"
    mkdir -p "$source"
    git init -q "$source"
    if ! git -C "$source" cat-file -e "$revision^{commit}" 2>/dev/null; then
      git -C "$source" fetch --depth 1 https://github.com/dhhieu113pro/vie.git "$revision"
    fi
    git -C "$source" checkout -q --detach "$revision"
  fi
  if [[ "$platform" == android ]]; then
    CARGO_TARGET_DIR="$source/target" "$source/scripts/build-android.sh" "$target"
    native="$source/target/$target/release"
  else
    native="$app/.vie/ios"
    CARGO_TARGET_DIR="$app/.vie/target" "$source/scripts/build-ios-reader.sh" "$target" "$native"
  fi
fi

if [[ "$platform" == android ]]; then
  dest="$app/android/app/src/main/jniLibs/arm64-v8a"
  libraries=(libvieffi.so libonnxruntime.so libsea_g2p_rs.so libc++_shared.so)
  for library in "${libraries[@]}"; do
    test -s "$native/$library"
  done
  mkdir -p "$dest"
  for library in "${libraries[@]}"; do
    install -m 644 "$native/$library" "$dest/$library"
  done
else
  dest="$app/ios/Runner/Frameworks"
  test -s "$native/libvieffi.a"
  test -s "$native/onnxruntime.xcframework/Info.plist"
  mkdir -p "$dest/$sdk"
  install -m 644 "$native/libvieffi.a" "$dest/$sdk/libvieffi.a"
  ditto "$native/onnxruntime.xcframework" "$dest/onnxruntime.xcframework"
fi

printf 'Staged Vie %s for %s in %s\n' "$revision" "$platform" "$dest"
