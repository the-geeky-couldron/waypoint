#!/usr/bin/env bash
# Installs one fixed XcodeGen release. It writes the project the published iPhone file is built from,
# so the download has to match a known checksum.
set -euo pipefail

version=2.49.1
sha256=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b

target="${RUNNER_TEMP:?}/xcodegen"
mkdir -p "$target"
curl --fail --location --silent --show-error --retry 3 \
  "https://github.com/yonaskolb/XcodeGen/releases/download/${version}/xcodegen.zip" --output "$target/xcodegen.zip"
printf '%s  %s\n' "$sha256" "$target/xcodegen.zip" | shasum -a 256 --check
unzip -q "$target/xcodegen.zip" -d "$target"
"$target/xcodegen/bin/xcodegen" --version
echo "$target/xcodegen/bin" >> "$GITHUB_PATH"
