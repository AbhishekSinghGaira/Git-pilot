#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
INSTALL_DIR="${GITPILOT_INSTALL_DIR:-$HOME/.local/share/gitpilot}"
BIN_DIR="${GITPILOT_BIN_DIR:-$HOME/.local/bin}"

if ! command -v git >/dev/null 2>&1; then
  echo "Gitpilot requires Git. Install git first." >&2
  exit 1
fi
if ((BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4))); then
  echo "Gitpilot requires Bash 4.4 or newer." >&2
  exit 1
fi

mkdir -p "$INSTALL_DIR" "$BIN_DIR"

find "$INSTALL_DIR" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
cp -R "$ROOT_DIR/bin" "$ROOT_DIR/lib" "$ROOT_DIR/modules" "$ROOT_DIR/hooks" "$INSTALL_DIR/"
chmod +x "$INSTALL_DIR/bin/gitpilot"
ln -sfn "$INSTALL_DIR/bin/gitpilot" "$BIN_DIR/gitpilot"

echo "Gitpilot installed to: $INSTALL_DIR"
echo "Launcher: $BIN_DIR/gitpilot"
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) echo "Add this to your shell profile if $BIN_DIR is not already on PATH:"; echo "  export PATH=\"$BIN_DIR:\$PATH\"" ;;
esac
echo
echo "Next steps:"
echo "  cd /path/to/your/repository"
echo "  gitpilot init"
echo "  gitpilot dashboard"
