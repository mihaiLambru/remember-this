#!/bin/bash
set -euo pipefail

# Requires `protoc` and `protoc-gen-swift` on PATH. Generated sources are
# checked in so normal application builds do not require either tool.
cd "$(dirname "$0")/.."
mkdir -p Sources/RememberThisProtocol
protoc \
  --proto_path=../../packages/protocol \
  --swift_opt=Visibility=Public \
  --swift_out=Sources/RememberThisProtocol \
  ../../packages/protocol/pairing.proto \
  ../../packages/protocol/transfer.proto
