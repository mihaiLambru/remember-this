// Package invitation reads the pairing URI shown by the Mac.
package invitation

import (
	"encoding/base64"
	"errors"
	"net/url"
	"regexp"
	"strings"
	"time"

	"google.golang.org/protobuf/proto"

	pb "remember-this/linux/internal/protocol"
)

type Invitation struct {
	ReceiverID                 string
	SigningKey, TLSPin, Secret []byte
	ExpiresAt                  time.Time
}

var uuid = regexp.MustCompile(`^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$`)

var errInvalid = errors.New("invalid pairing code; copy it again from the Mac")

// Parse validates a pairing URI, tolerating the whitespace and quotes that
// tend to surround pasted text. Errors never include the input: it is secret.
func Parse(uri string, now time.Time) (Invitation, error) {
	u, err := url.Parse(strings.Trim(uri, " \t\r\n\"'"))
	if err != nil || u.Scheme != "rememberthis" || u.Host != "pair" {
		return Invitation{}, errInvalid
	}
	raw, err := base64.RawURLEncoding.DecodeString(u.Query().Get("d"))
	if err != nil {
		return Invitation{}, errInvalid
	}
	var w pb.PairingInvitation
	if proto.Unmarshal(raw, &w) != nil {
		return Invitation{}, errInvalid
	}
	if w.ProtocolMajorVersion != 2 {
		return Invitation{}, errors.New("unsupported pairing code version; update rt and the Mac app")
	}
	id := strings.ToLower(w.ReceiverId)
	if !uuid.MatchString(id) || len(w.ReceiverSigningPublicKey) != 32 || len(w.ReceiverTlsSpkiSha256) != 32 || len(w.PairingSecret) != 32 {
		return Invitation{}, errInvalid
	}
	expires := time.Unix(int64(w.ExpiresAtUnixSeconds), 0)
	if !expires.After(now) {
		return Invitation{}, errors.New("pairing code expired; generate a new code on the Mac")
	}
	return Invitation{id, w.ReceiverSigningPublicKey, w.ReceiverTlsSpkiSha256, w.PairingSecret, expires}, nil
}
