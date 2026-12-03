package client

import (
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"net"
	"reflect"
	"strconv"
	"strings"
	"testing"
	"time"

	"remember-this/linux/internal/fakereceiver"
	"remember-this/linux/internal/invitation"
	"remember-this/linux/internal/store"
)

const deviceID = "7c9e6679-7425-40de-944b-e07fc1f90ae7"

var _, key, _ = ed25519.GenerateKey(rand.Reader)

func parse(t *testing.T, r *fakereceiver.Receiver) invitation.Invitation {
	t.Helper()
	inv, err := invitation.Parse(r.URI(), time.Now())
	if err != nil {
		t.Fatal(err)
	}
	return inv
}

func pair(r *fakereceiver.Receiver, inv invitation.Invitation) (store.PairedMac, error) {
	return Pair(context.Background(), inv, "127.0.0.1", r.Port, deviceID, key, "ubuntu")
}

func paired(t *testing.T) (*fakereceiver.Receiver, store.PairedMac) {
	t.Helper()
	r := fakereceiver.Start(t)
	mac, err := pair(r, parse(t, r))
	if err != nil {
		t.Fatal(err)
	}
	return r, mac
}

func send(mac store.PairedMac, text string) error {
	return SendText(context.Background(), mac, []byte(text), key)
}

func wantError(t *testing.T, err error, parts ...string) {
	t.Helper()
	if err == nil {
		t.Fatal("expected an error")
	}
	for _, p := range parts {
		if !strings.Contains(err.Error(), p) {
			t.Fatalf("%q lacks %q", err, p)
		}
	}
}

func TestPairThenSend(t *testing.T) {
	r, mac := paired(t)
	if mac.Name != "Test Mac" || mac.Host != "127.0.0.1" || mac.Port != r.Port {
		t.Fatalf("%+v", mac)
	}
	if err := send(mac, "A=1\nB=ș\n"); err != nil {
		t.Fatal(err)
	}
	if got := r.Received(); !reflect.DeepEqual(got, []string{"A=1\nB=ș\n"}) {
		t.Fatalf("%q", got)
	}
}

func TestWrongPin(t *testing.T) {
	r := fakereceiver.Start(t)
	inv := parse(t, r)
	inv.TLSPin = make([]byte, 32)
	_, err := pair(r, inv)
	wantError(t, err, "identity")
	if r.Requests() != 0 {
		t.Fatal("an HTTP request reached an unverified peer")
	}
}

func TestBadSignature(t *testing.T) {
	r := fakereceiver.Start(t)
	r.BadSignature = true
	_, err := pair(r, parse(t, r))
	wantError(t, err, "signature")

	r, mac := paired(t)
	r.BadSignature = true
	wantError(t, send(mac, "x"), "signature")
	if len(r.Received()) != 0 {
		t.Fatal("text sent to an unverified peer")
	}
}

func TestSilentClose(t *testing.T) {
	r := fakereceiver.Start(t)
	r.SilentClose = true
	_, err := pair(r, parse(t, r))
	wantError(t, err, "new code")

	r, mac := paired(t)
	r.SilentClose = true
	wantError(t, send(mac, "x"), "rt connect")
}

func TestUsedSecret(t *testing.T) {
	r := fakereceiver.Start(t)
	inv := parse(t, r)
	if _, err := pair(r, inv); err != nil {
		t.Fatal(err)
	}
	_, err := pair(r, inv)
	wantError(t, err, "new code")
}

func TestRejectedReceipt(t *testing.T) {
	r, mac := paired(t)
	r.RejectTransfer = true
	wantError(t, send(mac, "x"), "replayed or invalid transfer")

	r, mac = paired(t)
	r.WrongReceiptID = true
	wantError(t, send(mac, "x"), "receipt")
}

func TestOversized(t *testing.T) {
	r, mac := paired(t)
	before := r.Requests()
	wantError(t, send(mac, strings.Repeat("a", 1<<20)), "1 MiB")
	if r.Requests() != before {
		t.Fatal("connected for oversized text")
	}
	if err := send(mac, strings.Repeat("a", 1<<20-1024)); err != nil {
		t.Fatal(err)
	}
}

func TestUnreachableAndStall(t *testing.T) {
	l, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	closed := l.Addr().(*net.TCPAddr).Port
	l.Close()
	r, mac := paired(t)
	unreachable := mac
	unreachable.Port = closed
	wantError(t, send(unreachable, "x"), "127.0.0.1:"+strconv.Itoa(closed))

	r.Stall = true
	ctx, cancel := context.WithTimeout(context.Background(), 200*time.Millisecond)
	defer cancel()
	wantError(t, SendText(ctx, mac, []byte("x"), key), "127.0.0.1:"+strconv.Itoa(r.Port), "did not answer")
}
