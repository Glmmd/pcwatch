#!/bin/sh
# Builds the PC agent for Windows and Linux (amd64) into ./dist. Needs Go (see agent/go.mod for the version).
set -e
cd "$(dirname "$0")/../agent"
mkdir -p ../dist
for t in windows/amd64 linux/amd64 linux/arm64; do
  os=${t%/*}; arch=${t#*/}; ext=""; [ "$os" = windows ] && ext=.exe
  flags="-s -w"; [ "$os" = windows ] && flags="-s -w -H=windowsgui"   # Windows: tray app, no console window
  CGO_ENABLED=0 GOOS=$os GOARCH=$arch go build -trimpath -ldflags "$flags" -o "../dist/pcwatch-agent-$os-$arch$ext" .
  echo "built dist/pcwatch-agent-$os-$arch$ext"
done
