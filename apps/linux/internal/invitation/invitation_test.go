package invitation

import (
	"bytes"
	"encoding/base64"
	"reflect"
	"testing"
	"time"

	"google.golang.org/protobuf/proto"

	pb "remember-this/linux/internal/protocol"
)

var now = time.Unix(1_000_000, 0)

func wire() *pb.PairingInvitation {
	return &pb.PairingInvitation{
		ProtocolMajorVersion:     2,
		ReceiverId:               "0f8fad5b-d9cb-469f-a165-70867728950e",
		ReceiverSigningPublicKey: bytes.Repeat([]byte{1}, 32),
		ReceiverTlsSpkiSha256:    bytes.Repeat([]byte{2}, 32),
		PairingSecret:            bytes.Repeat([]byte{3}, 32),
		ExpiresAtUnixSeconds:     uint64(now.Unix()) + 300,
	}
}

func uri(t *testing.T, w *pb.PairingInvitation) string {
	t.Helper()
	raw, err := proto.Marshal(w)
	if err != nil {
		t.Fatal(err)
	}
	return "rememberthis://pair?d=" + base64.RawURLEncoding.EncodeToString(raw)
}

func TestParseValid(t *testing.T) {
	w := wire()
	got, err := Parse(uri(t, w), now)
	if err != nil {
		t.Fatal(err)
	}
	want := Invitation{w.ReceiverId, w.ReceiverSigningPublicKey, w.ReceiverTlsSpkiSha256, w.PairingSecret, time.Unix(now.Unix()+300, 0)}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("got %+v", got)
	}
}

func TestParseTrimsWhitespaceAndQuotes(t *testing.T) {
	u := uri(t, wire())
	plain, _ := Parse(u, now)
	for _, in := range []string{"  \"" + u + "\"\n", "'" + u + "'", "\t" + u + "\r\n"} {
		got, err := Parse(in, now)
		if err != nil || !reflect.DeepEqual(got, plain) {
			t.Fatalf("%q: %v", in, err)
		}
	}
}

func TestParseRejects(t *testing.T) {
	mutate := func(f func(*pb.PairingInvitation)) string { w := wire(); f(w); return uri(t, w) }
	cases := map[string]string{
		"scheme":   "https://pair?d=AAAA",
		"base64":   "rememberthis://pair?d=!!!",
		"empty":    "",
		"version":  mutate(func(w *pb.PairingInvitation) { w.ProtocolMajorVersion = 1 }),
		"receiver": mutate(func(w *pb.PairingInvitation) { w.ReceiverId = "nope" }),
		"key":      mutate(func(w *pb.PairingInvitation) { w.ReceiverSigningPublicKey = make([]byte, 31) }),
		"pin":      mutate(func(w *pb.PairingInvitation) { w.ReceiverTlsSpkiSha256 = make([]byte, 31) }),
		"secret":   mutate(func(w *pb.PairingInvitation) { w.PairingSecret = make([]byte, 31) }),
		"expired":  mutate(func(w *pb.PairingInvitation) { w.ExpiresAtUnixSeconds = uint64(now.Unix()) }),
	}
	for name, in := range cases {
		if _, err := Parse(in, now); err == nil {
			t.Errorf("%s: accepted", name)
		}
	}
}
