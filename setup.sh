#!/usr/bin/env bash
# Reads links.toml and links each source to its destination.
# Safe to run many times. Existing files are backed up, not deleted.

set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="$DOTFILES/links.toml"
BACKUP="$HOME/.dotfiles_backup/$(date +%Y%m%d_%H%M%S)"

link() {
  local src="$1" dest="$2"

  if [ ! -e "$src" ]; then
    echo "⚠️  skip (missing in repo): $src"
    return
  fi

  mkdir -p "$(dirname "$dest")"

  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
    echo "✅ already linked: $dest"
    return
  fi

  if [ -e "$dest" ] || [ -L "$dest" ]; then
    mkdir -p "$BACKUP"
    mv "$dest" "$BACKUP/$(basename "$dest")"
    echo "📦 backed up: $dest -> $BACKUP/"
  fi

  ln -s "$src" "$dest"
  echo "🔗 linked: $dest -> $src"
}

if [ ! -f "$CONFIG" ]; then
  echo "❌ Config not found: $CONFIG"
  exit 1
fi

pattern='^[[:space:]]*"([^"]+)"[[:space:]]*=[[:space:]]*"([^"]+)"'

while IFS= read -r line || [ -n "$line" ]; do
  if [[ "$line" =~ $pattern ]]; then
    src="${BASH_REMATCH[1]}"
    dest="${BASH_REMATCH[2]}"

    # Relative source -> inside the repo
    [[ "$src" = /* ]] || src="$DOTFILES/$src"
    # Expand ~ in destination
    dest="${dest/#\~/$HOME}"

    link "$src" "$dest"
  fi
done < "$CONFIG"

if command -v termux-reload-settings >/dev/null 2>&1; then
  termux-reload-settings
  echo "🔄 Termux settings reloaded"
fi

echo "Done! 🎉"

