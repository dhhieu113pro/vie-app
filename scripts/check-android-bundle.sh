#!/usr/bin/env bash
set -euo pipefail

bundle=${1:?usage: check-android-bundle.sh app-release.aab}
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
unzip -q "$bundle" 'base/lib/*.so' -d "$staging"

for library in libapp.so libflutter.so libvieffi.so libonnxruntime.so libsea_g2p_rs.so libc++_shared.so; do
  if [[ ! -s "$staging/base/lib/arm64-v8a/$library" ]]; then
    echo "Missing ARM64 library: $library" >&2
    exit 1
  fi
done

for library in "$staging"/base/lib/*/*.so; do
  segments=$(readelf --wide --program-headers "$library" | awk '$1 == "LOAD" { print $NF }')
  if [[ -z "$segments" ]]; then
    echo "No ELF load segments in ${library#"$staging/"}" >&2
    exit 1
  fi
  while read -r alignment; do
    if (( alignment < 16384 )); then
      echo "${library#"$staging/"} has a load segment with $alignment alignment" >&2
      exit 1
    fi
  done <<< "$segments"
done
