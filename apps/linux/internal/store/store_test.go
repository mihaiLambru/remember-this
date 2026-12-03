package store

import (
	"bytes"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"
)

func open(t *testing.T, dir string) *Store {
	t.Helper()
	s, err := Open(dir)
	if err != nil {
		t.Fatal(err)
	}
	return s
}

var mac = PairedMac{Host: "100.64.0.1", Port: 47653, ReceiverID: "r", PairingID: "p", Name: "Mac", SigningKey: []byte{1}, TLSPin: []byte{2}}

func TestIdentityStable(t *testing.T) {
	dir := t.TempDir()
	id1, key1, err := open(t, dir).Identity()
	if err != nil {
		t.Fatal(err)
	}
	id2, key2, err := open(t, dir).Identity()
	if err != nil {
		t.Fatal(err)
	}
	if id1 != id2 || !bytes.Equal(key1, key2) || len(id1) != 36 || len(key1) != 64 {
		t.Fatalf("%q %q", id1, id2)
	}
}

func TestPermissions(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "remember-this")
	os.Mkdir(dir, 0o755)
	s := open(t, dir)
	if _, _, err := s.Identity(); err != nil {
		t.Fatal(err)
	}
	if err := s.Save(mac); err != nil {
		t.Fatal(err)
	}
	info, _ := os.Stat(dir)
	if info.Mode().Perm() != 0o700 {
		t.Errorf("dir %v", info.Mode())
	}
	entries, _ := os.ReadDir(dir)
	if len(entries) != 2 {
		t.Errorf("%d files", len(entries))
	}
	for _, e := range entries {
		i, _ := e.Info()
		if i.Mode().Perm() != 0o600 {
			t.Errorf("%s %v", e.Name(), i.Mode())
		}
	}
}

func TestDefaultDirectory(t *testing.T) {
	root := t.TempDir()
	t.Setenv("XDG_CONFIG_HOME", root)
	if err := open(t, "").Save(mac); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(root, "remember-this", "pairing.json")); err != nil {
		t.Fatal(err)
	}
}

func TestSaveLoad(t *testing.T) {
	s := open(t, t.TempDir())
	if got, err := s.Load(); got != nil || err != nil {
		t.Fatalf("%v %v", got, err)
	}
	if err := s.Save(mac); err != nil {
		t.Fatal(err)
	}
	got, err := s.Load()
	if err != nil || !reflect.DeepEqual(*got, mac) {
		t.Fatalf("%+v %v", got, err)
	}
}

func TestCorruptPairing(t *testing.T) {
	for _, content := range []string{`{"host":`, `{}`} {
		dir := t.TempDir()
		os.WriteFile(filepath.Join(dir, "pairing.json"), []byte(content), 0o600)
		_, err := open(t, dir).Load()
		if err == nil || !strings.Contains(err.Error(), "rt connect") {
			t.Fatalf("%q: %v", content, err)
		}
	}
}
