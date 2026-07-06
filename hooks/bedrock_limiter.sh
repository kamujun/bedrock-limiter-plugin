#!/bin/sh
# スクリプト自身の場所からプラグインルートを解決する
# hooks/bedrock_limiter.sh → ../  → plugin root
PLUGIN_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# OS 判別。Windows の Git Bash では uname -s が MINGW64_NT-* / MSYS_NT-* を
# 返すため、これらを windows とみなし実行ファイルに .exe を付与する。
OS=$(uname -s | tr '[:upper:]' '[:lower:]')
EXE=""

case "$OS" in
  mingw* | msys*)
    OS="windows"
    EXE=".exe"
    ;;
esac

ARCH=$(uname -m)
case "$ARCH" in
  x86_64)          ARCH="amd64" ;;
  aarch64 | arm64) ARCH="arm64" ;;
esac

exec "${PLUGIN_ROOT}/go/bin/bedrock-limiter-${OS}-${ARCH}${EXE}" "$@"
