// Package client speaks the v2 protocol to the Mac receiver. Error messages
// are meant for the user and never contain secrets or the text being sent.
package client

import (
	"bytes"
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"crypto/sha256"
	"crypto/tls"
	"errors"
	"fmt"
	"net"
	"net/http"
	"strconv"
	"time"

	"github.com/coder/websocket"
	"google.golang.org/protobuf/proto"

	"remember-this/linux/internal/invitation"
	pb "remember-this/linux/internal/protocol"
	"remember-this/linux/internal/store"
)

const (
	maxEnvelope = 1 << 20
	timeout     = 10 * time.Second
)

var (
	errIdentity  = errors.New("the Mac's identity does not match the pairing; nothing was sent")
	errSignature = errors.New("the Mac sent an invalid signature")
	errTooLarge  = errors.New("text is too large: the limit is just under 1 MiB")
)

// Pair consumes a one-time invitation and returns the Mac to remember.
func Pair(ctx context.Context, inv invitation.Invitation, host string, port int, deviceID string, key ed25519.PrivateKey, deviceName string) (store.PairedMac, error) {
	var none store.PairedMac
	request := &pb.PairingRequest{
		RequestId: random(), ReceiverId: inv.ReceiverID, PairingSecret: inv.Secret, SenderId: deviceID,
		SenderSigningPublicKey: key.Public().(ed25519.PublicKey), DeviceName: deviceName, Nonce: random(),
	}
	request.Signature = ed25519.Sign(key, marshal(request))

	c, err := dial(ctx, host, port, "/v2/pair", inv.TLSPin,
		"the Mac closed the connection; keep the pairing window open and generate a new code")
	if err != nil {
		return none, err
	}
	defer c.ws.CloseNow()
	reply, err := c.exchange(ctx, &pb.Envelope{Message: &pb.Envelope_PairingRequest{PairingRequest: request}})
	if err != nil {
		return none, err
	}
	result := reply.GetPairingResult()
	if result == nil || !bytes.Equal(result.RequestId, request.RequestId) || result.ReceiverId != inv.ReceiverID || result.PairingId == "" {
		return none, errors.New("the Mac sent an invalid pairing response")
	}
	unsigned := proto.Clone(result).(*pb.PairingResult)
	unsigned.Signature = nil
	if !ed25519.Verify(inv.SigningKey, marshal(unsigned), result.Signature) {
		return none, errSignature
	}
	if !bytes.Equal(result.ReceiverTlsSpkiSha256, inv.TLSPin) {
		return none, errIdentity
	}
	return store.PairedMac{Host: host, Port: port, ReceiverID: inv.ReceiverID, PairingID: result.PairingId,
		Name: result.DeviceName, SigningKey: inv.SigningKey, TLSPin: inv.TLSPin}, nil
}

// SendText delivers data to the paired Mac's clipboard.
func SendText(ctx context.Context, mac store.PairedMac, data []byte, key ed25519.PrivateKey) error {
	if len(mac.SigningKey) != ed25519.PublicKeySize {
		return errors.New("the saved pairing is unreadable; run rt connect again")
	}
	payload := &pb.TransferPayload{TransferId: uuid(), Utf8Text: data, SessionId: make([]byte, 32), Signature: make([]byte, ed25519.SignatureSize)}
	envelope := &pb.Envelope{Message: &pb.Envelope_TransferPayload{TransferPayload: payload}}
	if proto.Size(envelope) > maxEnvelope {
		return errTooLarge
	}

	c, err := dial(ctx, mac.Host, mac.Port, "/v2/transfer", mac.TLSPin,
		"the Mac closed the connection; if it no longer knows this device, run rt connect again")
	if err != nil {
		return err
	}
	defer c.ws.CloseNow()

	nonce := random()
	reply, err := c.exchange(ctx, &pb.Envelope{Message: &pb.Envelope_SessionHello{SessionHello: &pb.SessionHello{PairingId: mac.PairingID, ClientNonce: nonce}}})
	if err != nil {
		return err
	}
	challenge := reply.GetSessionChallenge()
	if challenge == nil || challenge.PairingId != mac.PairingID || !bytes.Equal(challenge.ClientNonce, nonce) || len(challenge.SessionId) != 32 {
		return errors.New("the Mac sent an invalid session challenge")
	}
	reply, err = c.exchange(ctx, &pb.Envelope{Message: &pb.Envelope_SessionAuthenticate{SessionAuthenticate: &pb.SessionAuthenticate{
		SessionId: challenge.SessionId, Signature: ed25519.Sign(key, marshal(challenge))}}})
	if err != nil {
		return err
	}
	accepted := reply.GetSessionAccepted()
	if accepted == nil || !bytes.Equal(accepted.SessionId, challenge.SessionId) {
		return errors.New("the Mac did not accept the session")
	}
	if !ed25519.Verify(mac.SigningKey, marshal(&pb.SessionAccepted{SessionId: accepted.SessionId}), accepted.Signature) {
		return errSignature
	}

	payload.SessionId, payload.Signature = challenge.SessionId, nil
	payload.Signature = ed25519.Sign(key, marshal(payload))
	reply, err = c.exchange(ctx, envelope)
	if err != nil {
		return err
	}
	receipt := reply.GetTransferReceipt()
	if receipt == nil || receipt.TransferId != payload.TransferId {
		return errors.New("the Mac sent an invalid receipt; delivery is not confirmed")
	}
	if !receipt.Accepted {
		return fmt.Errorf("the Mac rejected the text: %q", receipt.RejectionReason)
	}
	return nil
}

type connection struct {
	ws              *websocket.Conn
	address, closed string
}

// dial opens a WebSocket whose TLS handshake fails unless the server's public
// key matches pin, so not even the HTTP request reaches an unknown peer.
func dial(ctx context.Context, host string, port int, path string, pin []byte, closed string) (*connection, error) {
	address := net.JoinHostPort(host, strconv.Itoa(port))
	ctx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()
	// No Proxy: the connection goes straight to the Mac.
	transport := &http.Transport{DisableKeepAlives: true, TLSClientConfig: &tls.Config{
		MinVersion:         tls.VersionTLS13,
		InsecureSkipVerify: true, // self-signed; VerifyConnection checks the pin
		VerifyConnection: func(state tls.ConnectionState) error {
			if len(state.PeerCertificates) == 0 {
				return errIdentity
			}
			sum := sha256.Sum256(state.PeerCertificates[0].RawSubjectPublicKeyInfo)
			if !bytes.Equal(sum[:], pin) {
				return errIdentity
			}
			return nil
		},
	}}
	ws, _, err := websocket.Dial(ctx, "wss://"+address+path, &websocket.DialOptions{
		HTTPClient:      &http.Client{Transport: transport},
		HTTPHeader:      http.Header{"X-Remember-This-Path": {path}},
		Subprotocols:    []string{"rememberthis.v2"},
		CompressionMode: websocket.CompressionDisabled,
	})
	switch {
	case errors.Is(err, errIdentity):
		return nil, errIdentity
	case err != nil:
		return nil, fmt.Errorf("cannot connect to %s; check that Remember This is running and the address is reachable", address)
	}
	ws.SetReadLimit(maxEnvelope)
	return &connection{ws, address, closed}, nil
}

// exchange sends one envelope and waits for the reply.
func (c *connection) exchange(ctx context.Context, out *pb.Envelope) (*pb.Envelope, error) {
	ctx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()
	err := c.ws.Write(ctx, websocket.MessageBinary, marshal(out))
	var kind websocket.MessageType
	var data []byte
	if err == nil {
		kind, data, err = c.ws.Read(ctx)
	}
	if ctx.Err() != nil {
		return nil, fmt.Errorf("%s did not answer in time", c.address)
	}
	if err != nil {
		return nil, errors.New(c.closed)
	}
	in := &pb.Envelope{}
	if kind != websocket.MessageBinary || proto.Unmarshal(data, in) != nil {
		return nil, fmt.Errorf("%s sent an unreadable reply", c.address)
	}
	return in, nil
}

func marshal(m proto.Message) []byte {
	// Marshalling these generated messages fails only for invalid UTF-8 in
	// string fields, which then fails verification on the other side.
	data, _ := proto.MarshalOptions{Deterministic: true}.Marshal(m)
	return data
}

func random() []byte {
	b := make([]byte, 32)
	rand.Read(b)
	return b
}

func uuid() string {
	b := random()[:16]
	b[6], b[8] = b[6]&0x0f|0x40, b[8]&0x3f|0x80
	return fmt.Sprintf("%x-%x-%x-%x-%x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:])
}
