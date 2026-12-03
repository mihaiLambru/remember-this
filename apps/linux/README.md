# rt: Remember This for Linux

Sends text to the clipboard of a Mac running Remember This, over the local
network or a private VPN such as Tailscale.

## Install

Without Go, download `rt-linux-amd64` or `rt-linux-arm64` (check `uname -m`:
`x86_64` is amd64, `aarch64` is arm64) and its `.sha256` file from a GitHub
Release, then:

```sh
sha256sum -c rt-linux-amd64.sha256
install -D -m 755 rt-linux-amd64 ~/.local/bin/rt
```

Releases include `rt` from the first tag made after it was merged.

From source, you need Go (see `go.mod` for the version).

```sh
./install.sh            # builds into ~/.local/bin/rt
```

To use `rt` on a machine without Go, cross-build one static binary and copy it:

```sh
CGO_ENABLED=0 GOARCH=amd64 go build -trimpath -o rt-amd64 ./cmd/rt
CGO_ENABLED=0 GOARCH=arm64 go build -trimpath -o rt-arm64 ./cmd/rt
```

## Use

On the Mac open **Settings → Pair iPhone…**, choose **Copy pairing code** and
keep that window open until pairing finishes. The code expires after five
minutes and works once.

```sh
rt connect 100.64.0.1       # paste the code at the hidden prompt
rt hello world
cat notes.txt | rt          # sent byte for byte; UTF-8, just under 1 MiB
rt -- connect               # send the literal word
```

One Mac is paired at a time. If its address changes, connect again.

## Security

The pairing code, not the address, establishes trust: `rt` refuses a server
whose TLS key does not match it. The device key and pairing are stored
unencrypted in `~/.config/remember-this/` (directory 0700, files 0600).
Sent text lands on the Mac's clipboard and in its clipboard history, which is
**not encrypted on disk**. Think before sending secrets such as `.env` files.

## Develop

```sh
go vet ./... && go test ./...
scripts/generate-protocol.sh   # needs protoc and protoc-gen-go
```
