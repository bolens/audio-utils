#!/usr/bin/env bash
# Match the repository's CI ShellCheck release on both supported architectures.
set -euo pipefail
version=v0.12.0
case "$(uname -m)" in
  x86_64) arch=x86_64; checksum=28827970d4166f58329182a0593f506ea54b40e34f18414ff43392baff9dc754 ;;
  aarch64|arm64) arch=aarch64; checksum=ce1d8583a588c1065afc6808ee2d80746d463228323281e625300b3c5df35491 ;;
  *) echo "Unsupported ShellCheck architecture" >&2; exit 1 ;;
esac
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 15 --max-time 120 \
  --retry 3 --retry-delay 5 --retry-max-time 300 --max-filesize 33554432 \
  --user-agent audio-utils-ci/1 --header "Cache-Control: no-cache" \
  -o "$scratch/shellcheck.tar.xz" \
  "https://github.com/koalaman/shellcheck/releases/download/${version}/shellcheck-${version}.linux.${arch}.tar.xz"
printf '%s  %s\n' "$checksum" "$scratch/shellcheck.tar.xz" | sha256sum -c -
tar -xJf "$scratch/shellcheck.tar.xz" -C "$scratch" \
  --no-same-owner --no-same-permissions -- "shellcheck-${version}/shellcheck"
test -f "$scratch/shellcheck-${version}/shellcheck"
test ! -L "$scratch/shellcheck-${version}/shellcheck"
install -m 0755 "$scratch/shellcheck-${version}/shellcheck" /usr/local/bin/shellcheck
shellcheck --version
