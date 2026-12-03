// Package store keeps this device's identity and its paired Mac on disk.
package store

import (
	"crypto/ed25519"
	"crypto/rand"
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
)

type PairedMac struct {
	Host       string `json:"host"`
	Port       int    `json:"port"`
	ReceiverID string `json:"receiver_id"`
	PairingID  string `json:"pairing_id"`
	Name       string `json:"name"`
	SigningKey []byte `json:"signing_key"`
	TLSPin     []byte `json:"tls_pin"`
}

type Store struct{ dir string }

type identity struct {
	DeviceID string `json:"device_id"`
	Seed     []byte `json:"seed"`
}

// Open prepares dir, or the default configuration directory when dir is empty.
func Open(dir string) (*Store, error) {
	if dir == "" {
		root := os.Getenv("XDG_CONFIG_HOME")
		if !filepath.IsAbs(root) {
			home, err := os.UserHomeDir()
			if err != nil {
				return nil, err
			}
			root = filepath.Join(home, ".config")
		}
		dir = filepath.Join(root, "remember-this")
	}
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return nil, err
	}
	if err := os.Chmod(dir, 0o700); err != nil {
		return nil, err
	}
	return &Store{dir}, nil
}

// Identity returns the device ID and signing key, creating them once.
func (s *Store) Identity() (string, ed25519.PrivateKey, error) {
	var id identity
	found, err := s.read("identity.json", &id)
	if err == nil && !found {
		var b [16]byte
		rand.Read(b[:])
		b[6], b[8] = b[6]&0x0f|0x40, b[8]&0x3f|0x80
		id = identity{fmt.Sprintf("%x-%x-%x-%x-%x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:]), make([]byte, ed25519.SeedSize)}
		rand.Read(id.Seed)
		err = s.write("identity.json", id)
	}
	if err != nil || len(id.Seed) != ed25519.SeedSize || id.DeviceID == "" {
		return "", nil, fmt.Errorf("cannot use the device identity in %s; delete identity.json there and run rt connect again", s.dir)
	}
	return id.DeviceID, ed25519.NewKeyFromSeed(id.Seed), nil
}

func (s *Store) Save(mac PairedMac) error { return s.write("pairing.json", mac) }

// Load returns nil without an error when no Mac is paired.
func (s *Store) Load() (*PairedMac, error) {
	var mac PairedMac
	found, err := s.read("pairing.json", &mac)
	if err == nil && !found {
		return nil, nil
	}
	if err != nil || mac.Host == "" || mac.Port == 0 || mac.PairingID == "" || len(mac.SigningKey) == 0 || len(mac.TLSPin) == 0 {
		return nil, errors.New("the saved pairing is unreadable; run rt connect again")
	}
	return &mac, nil
}

func (s *Store) read(name string, value any) (bool, error) {
	data, err := os.ReadFile(filepath.Join(s.dir, name))
	if errors.Is(err, fs.ErrNotExist) {
		return false, nil
	}
	if err != nil {
		return false, err
	}
	return true, json.Unmarshal(data, value)
}

// write replaces a file atomically; CreateTemp makes it with mode 0600.
func (s *Store) write(name string, value any) error {
	data, err := json.Marshal(value)
	if err != nil {
		return err
	}
	f, err := os.CreateTemp(s.dir, "."+name+"-*")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	_, err = f.Write(data)
	if err = errors.Join(err, f.Sync(), f.Close()); err != nil {
		return err
	}
	return os.Rename(f.Name(), filepath.Join(s.dir, name))
}
