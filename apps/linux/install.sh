#!/bin/bash
# Builds rt and installs it into ~/.local/bin.
set -euo pipefail
cd "$(dirname "$0")"
target="$HOME/.local/bin/rt"

# Inspect, without running it, whatever already has that name.
if [ -e "$target" ] || [ -L "$target" ]; then
  if ! go version -m "$target" 2>/dev/null | grep -q $'path\tremember-this/linux/cmd/rt$'; then
    echo "$target exists and is not Remember This; not overwriting it." >&2
    exit 1
  fi
fi

mkdir -p "$(dirname "$target")"
CGO_ENABLED=0 go build -trimpath -o "$target" ./cmd/rt
echo "Installed $target"
