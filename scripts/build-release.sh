#!/usr/bin/env bash
# Builds a self-contained GooseForum release binary (frontend embedded).
#
# Usage:
#   scripts/build-release.sh                      # current OS/arch
#   scripts/build-release.sh linux/amd64 linux/arm64
#   VERSION=v1.2.3 scripts/build-release.sh linux/amd64
#   SKIP_FRONTEND=1 scripts/build-release.sh      # reuse resource/static build
#
# Output: dist/gooseforum_<version>_<os>_<arch>[.exe] and a .tar.gz/.zip
# archive next to it. Mirrors the ldflags used by .goreleaser.yaml.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

MODULE="github.com/leancodebox/GooseForum"
DIST="$ROOT/dist"

need() { command -v "$1" >/dev/null 2>&1 || { echo "error: '$1' not found in PATH" >&2; exit 1; }; }
need go

VERSION="${VERSION:-$(git describe --tags --always --dirty 2>/dev/null || echo dev)}"
COMMIT="${COMMIT:-$(git rev-parse --short HEAD 2>/dev/null || echo unknown)}"
BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

if [[ "${SKIP_FRONTEND:-0}" != "1" ]]; then
  need node
  need pnpm
  want_node="$(cat resource/.node-version 2>/dev/null || true)"
  have_node="$(node --version | sed 's/^v//')"
  if [[ -n "$want_node" && "${have_node%%.*}" != "${want_node%%.*}" ]]; then
    echo "warning: Node $have_node found, project expects $want_node" >&2
  fi
  echo "==> Building frontend"
  pnpm --dir resource install --frozen-lockfile
  (cd resource/icons && go generate ./...)
  pnpm --dir resource build
fi

if [[ ! -d resource/static/dist/react ]]; then
  echo "error: resource/static/dist/react missing; run without SKIP_FRONTEND=1" >&2
  exit 1
fi

targets=("$@")
if [[ ${#targets[@]} -eq 0 ]]; then
  targets=("$(go env GOOS)/$(go env GOARCH)")
fi

LDFLAGS="-s -w \
 -X ${MODULE}/app/bundles/buildinfo.Version=${VERSION} \
 -X ${MODULE}/app/bundles/buildinfo.Commit=${COMMIT} \
 -X ${MODULE}/app/bundles/buildinfo.BuildDate=${BUILD_DATE}"

mkdir -p "$DIST"
for target in "${targets[@]}"; do
  goos="${target%/*}"
  goarch="${target#*/}"
  name="gooseforum_${VERSION}_${goos}_${goarch}"
  ext=""
  [[ "$goos" == "windows" ]] && ext=".exe"

  echo "==> Building $target ($VERSION)"
  CGO_ENABLED=0 GOOS="$goos" GOARCH="$goarch" \
    go build -trimpath -tags=nomsgpack -ldflags "$LDFLAGS" \
    -o "$DIST/$name/gooseforum$ext" .

  cp LICENSE* README* "$DIST/$name/" 2>/dev/null || true
  if [[ "$goos" == "windows" ]]; then
    cp scripts/windows/start.bat "$DIST/$name/"
    (cd "$DIST" && rm -f "$name.zip" && zip -qr "$name.zip" "$name")
    echo "    $DIST/$name.zip"
  else
    tar -C "$DIST" -czf "$DIST/$name.tar.gz" "$name"
    echo "    $DIST/$name.tar.gz"
  fi
done
