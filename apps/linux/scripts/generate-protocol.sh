#!/bin/bash
set -euo pipefail

# Requires `protoc` and `protoc-gen-go` on PATH. Generated sources are checked
# in so normal builds need neither.
cd "$(dirname "$0")/.."
pkg=remember-this/linux/internal/protocol
protoc \
  --proto_path=../../packages/protocol \
  --go_out=. --go_opt=module=remember-this/linux \
  --go_opt="Mpairing.proto=$pkg;protocol" \
  --go_opt="Mtransfer.proto=$pkg;protocol" \
  pairing.proto transfer.proto
