package main

import (
	"errors"
	"reflect"
	"strconv"
	"strings"
	"testing"

	"remember-this/linux/internal/fakereceiver"
	"remember-this/linux/internal/store"
)

func call(in input, args ...string) (int, string) {
	var out strings.Builder
	code := run(args, in, &out)
	return code, out.String()
}

func terminal(secret string) input {
	return input{Reader: strings.NewReader(""), IsTTY: true, ReadSecret: func() (string, error) { return secret, nil }}
}

func piped(data string) input {
	return input{Reader: strings.NewReader(data), ReadSecret: func() (string, error) { return "", errors.New("no terminal") }}
}

func address(r *fakereceiver.Receiver) string {
	return "127.0.0.1:" + strconv.Itoa(r.Port)
}

func connected(t *testing.T) *fakereceiver.Receiver {
	t.Helper()
	t.Setenv("XDG_CONFIG_HOME", t.TempDir())
	r := fakereceiver.Start(t)
	if code, out := call(terminal(r.URI()), "connect", address(r)); code != 0 || !strings.Contains(out, `✓ Paired with "Test Mac"`) {
		t.Fatalf("%d %s", code, out)
	}
	return r
}

func load(t *testing.T) store.PairedMac {
	t.Helper()
	s, err := store.Open("")
	if err != nil {
		t.Fatal(err)
	}
	mac, err := s.Load()
	if err != nil || mac == nil {
		t.Fatalf("%v %v", mac, err)
	}
	return *mac
}

func TestConnectFromPipe(t *testing.T) {
	t.Setenv("XDG_CONFIG_HOME", t.TempDir())
	r := fakereceiver.Start(t)
	if code, out := call(piped(r.URI()+"\n"), "connect", address(r)); code != 0 {
		t.Fatalf("%d %s", code, out)
	}
}

func TestSend(t *testing.T) {
	cases := []struct {
		in   input
		args []string
		want string
	}{
		{piped("ignored"), []string{"salut", "lume"}, "salut lume"},
		{piped("A=1\nB=2\n"), nil, "A=1\nB=2\n"},
		{terminal(""), []string{"--", "connect"}, "connect"},
	}
	for _, c := range cases {
		r := connected(t)
		code, out := call(c.in, c.args...)
		if code != 0 || !strings.Contains(out, "✓ Sent") {
			t.Fatalf("%d %s", code, out)
		}
		if got := r.Received(); !reflect.DeepEqual(got, []string{c.want}) {
			t.Fatalf("%q", got)
		}
		if strings.Contains(out, c.want) {
			t.Fatalf("text echoed: %s", out)
		}
	}
}

func TestUsage(t *testing.T) {
	for _, args := range [][]string{nil, {"connect"}, {"connect", "a", "b"}} {
		if code, out := call(terminal(""), args...); code != 2 || !strings.Contains(out, "rt connect") {
			t.Fatalf("%v: %d %s", args, code, out)
		}
	}
}

func TestRefusedInput(t *testing.T) {
	r := connected(t)
	for _, data := range []string{"", "\xff", strings.Repeat("a", 1<<20+5)} {
		if code, out := call(piped(data)); code != 1 || !strings.HasPrefix(out, "rt: ") {
			t.Fatalf("%d %.80s", code, out)
		}
	}
	if len(r.Received()) != 0 {
		t.Fatal("something was sent")
	}
}

func TestNotPaired(t *testing.T) {
	t.Setenv("XDG_CONFIG_HOME", t.TempDir())
	if code, out := call(piped("secret")); code != 1 || !strings.Contains(out, "rt connect") {
		t.Fatalf("%d %s", code, out)
	}
}

func TestFailedConnectKeepsPairing(t *testing.T) {
	r := connected(t)
	before := load(t)
	// The secret was consumed, so pairing again with it fails.
	code, out := call(terminal(r.URI()), "connect", address(r))
	if code != 1 {
		t.Fatalf("%d %s", code, out)
	}
	if code, out := call(terminal("rubbish"), "connect", address(r)); code != 1 || strings.Contains(out, "rubbish") {
		t.Fatalf("%d %s", code, out)
	}
	if !reflect.DeepEqual(load(t), before) {
		t.Fatal("pairing changed")
	}
}

func TestParseAddress(t *testing.T) {
	good := map[string]struct {
		host string
		port int
	}{
		"10.0.0.2":        {"10.0.0.2", 47653},
		"mac:5000":        {"mac", 5000},
		"fd7a::1":         {"fd7a::1", 47653},
		"[fd7a::1]":       {"fd7a::1", 47653},
		"[fd7a::1]:47653": {"fd7a::1", 47653},
	}
	for in, want := range good {
		host, port, err := parseAddress(in)
		if err != nil || host != want.host || port != want.port {
			t.Errorf("%q: %q %d %v", in, host, port, err)
		}
	}
	for _, in := range []string{"", "mac:0", "mac:70000", "mac:x", ":5000", "http://mac", "a b"} {
		if _, _, err := parseAddress(in); err == nil {
			t.Errorf("%q accepted", in)
		}
	}
}
