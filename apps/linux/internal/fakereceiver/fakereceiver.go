// Package fakereceiver is a test double for the Mac receiver, following
// LocalReceiver.swift and PairingInvitationManager.accept.
package fakereceiver

import (
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/ed25519"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"encoding/base64"
	"io"
	"log"
	"math/big"
	"net"
	"net/http"
	"net/http/httptest"
	"strconv"
	"sync"
	"testing"
	"time"

	"github.com/coder/websocket"
	"google.golang.org/protobuf/proto"

	pb "remember-this/linux/internal/protocol"
)

const receiverID = "0f8fad5b-d9cb-469f-a165-70867728950e"

type Receiver struct {
	Port int

	// Fault switches; set before connecting.
	BadSignature, SilentClose, RejectTransfer, WrongReceiptID, Stall bool

	mu       sync.Mutex
	key      ed25519.PrivateKey
	pin      []byte
	secret   []byte
	devices  map[string]ed25519.PublicKey
	received []string
	requests int
}

func random() []byte { b := make([]byte, 32); rand.Read(b); return b }

func Start(t testing.TB) *Receiver {
	t.Helper()
	tlsKey, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	template := &x509.Certificate{SerialNumber: big.NewInt(1), NotBefore: time.Now().Add(-time.Hour), NotAfter: time.Now().Add(time.Hour)}
	der, err := x509.CreateCertificate(rand.Reader, template, template, &tlsKey.PublicKey, tlsKey)
	if err != nil {
		t.Fatal(err)
	}
	cert, _ := x509.ParseCertificate(der)
	pin := sha256.Sum256(cert.RawSubjectPublicKeyInfo)
	_, signing, _ := ed25519.GenerateKey(rand.Reader)
	r := &Receiver{key: signing, pin: pin[:], secret: random(), devices: map[string]ed25519.PublicKey{}}

	s := httptest.NewUnstartedServer(http.HandlerFunc(r.serve))
	s.Config.ErrorLog = log.New(io.Discard, "", 0)
	s.TLS = &tls.Config{MinVersion: tls.VersionTLS13, Certificates: []tls.Certificate{{Certificate: [][]byte{der}, PrivateKey: tlsKey}}}
	s.StartTLS()
	t.Cleanup(s.Close)
	_, port, _ := net.SplitHostPort(s.Listener.Addr().String())
	r.Port, _ = strconv.Atoi(port)
	return r
}

// URI is the pairing code the Mac would currently show.
func (r *Receiver) URI() string {
	raw, _ := proto.Marshal(&pb.PairingInvitation{
		ProtocolMajorVersion: 2, ReceiverId: receiverID,
		ReceiverSigningPublicKey: r.key.Public().(ed25519.PublicKey),
		ReceiverTlsSpkiSha256:    r.pin, PairingSecret: r.secret,
		ExpiresAtUnixSeconds: uint64(time.Now().Add(5 * time.Minute).Unix()),
	})
	return "rememberthis://pair?d=" + base64.RawURLEncoding.EncodeToString(raw)
}

func (r *Receiver) Received() []string {
	r.mu.Lock()
	defer r.mu.Unlock()
	return append([]string(nil), r.received...)
}

func (r *Receiver) Requests() int {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.requests
}

func (r *Receiver) sign(m proto.Message) []byte {
	raw, _ := proto.MarshalOptions{Deterministic: true}.Marshal(m)
	signature := ed25519.Sign(r.key, raw)
	if r.BadSignature {
		signature[0] ^= 1
	}
	return signature
}

func verify(key ed25519.PublicKey, m proto.Message, signature []byte) bool {
	raw, _ := proto.MarshalOptions{Deterministic: true}.Marshal(m)
	return len(key) == ed25519.PublicKeySize && ed25519.Verify(key, raw, signature)
}

func read(ctx context.Context, c *websocket.Conn) (*pb.Envelope, bool) {
	kind, data, err := c.Read(ctx)
	e := &pb.Envelope{}
	return e, err == nil && kind == websocket.MessageBinary && proto.Unmarshal(data, e) == nil
}

func write(ctx context.Context, c *websocket.Conn, e *pb.Envelope) {
	data, _ := proto.Marshal(e)
	c.Write(ctx, websocket.MessageBinary, data)
}

func (r *Receiver) serve(w http.ResponseWriter, req *http.Request) {
	r.mu.Lock()
	r.requests++
	r.mu.Unlock()
	path := req.Header.Get("X-Remember-This-Path")
	if path != req.URL.Path || (path != "/v2/pair" && path != "/v2/transfer") || req.Header.Get("Sec-WebSocket-Extensions") != "" {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	c, err := websocket.Accept(w, req, &websocket.AcceptOptions{Subprotocols: []string{"rememberthis.v2"}})
	if err != nil || c.Subprotocol() != "rememberthis.v2" {
		return
	}
	defer c.CloseNow()
	c.SetReadLimit(1 << 20)
	ctx, cancel := context.WithTimeout(req.Context(), 2*time.Second)
	defer cancel()
	first, ok := read(ctx, c)
	if !ok || r.SilentClose {
		return
	}
	if r.Stall {
		<-ctx.Done()
		return
	}
	switch {
	case first.GetPairingRequest() != nil && path == "/v2/pair":
		r.pair(ctx, c, first.GetPairingRequest())
	case first.GetSessionHello() != nil && path == "/v2/transfer":
		r.transfer(ctx, c, first.GetSessionHello())
	}
}

func (r *Receiver) pair(ctx context.Context, c *websocket.Conn, p *pb.PairingRequest) {
	unsigned := proto.Clone(p).(*pb.PairingRequest)
	unsigned.Signature = nil
	r.mu.Lock()
	ok := r.secret != nil && bytes.Equal(p.PairingSecret, r.secret) && p.ReceiverId == receiverID &&
		len(p.RequestId) == 32 && len(p.Nonce) == 32 && len(p.SenderId) == 36 &&
		p.DeviceName != "" && len([]rune(p.DeviceName)) <= 64 && verify(p.SenderSigningPublicKey, unsigned, p.Signature)
	pairingID := "pairing-" + p.SenderId
	if ok {
		r.secret = nil
		r.devices[pairingID] = p.SenderSigningPublicKey
	}
	r.mu.Unlock()
	if !ok {
		return
	}
	result := &pb.PairingResult{RequestId: p.RequestId, PairingId: pairingID, ReceiverId: receiverID, DeviceName: "Test Mac",
		ReceiverSigningPublicKey: r.key.Public().(ed25519.PublicKey), ReceiverTlsSpkiSha256: r.pin, Nonce: random()}
	result.Signature = r.sign(result)
	write(ctx, c, &pb.Envelope{Message: &pb.Envelope_PairingResult{PairingResult: result}})
	c.Read(ctx)
}

func (r *Receiver) transfer(ctx context.Context, c *websocket.Conn, hello *pb.SessionHello) {
	r.mu.Lock()
	device := r.devices[hello.PairingId]
	r.mu.Unlock()
	if device == nil || len(hello.ClientNonce) != 32 {
		return
	}
	challenge := &pb.SessionChallenge{PairingId: hello.PairingId, ClientNonce: hello.ClientNonce, ReceiverNonce: random(), SessionId: random()}
	write(ctx, c, &pb.Envelope{Message: &pb.Envelope_SessionChallenge{SessionChallenge: challenge}})
	auth, ok := read(ctx, c)
	a := auth.GetSessionAuthenticate()
	if !ok || a == nil || !bytes.Equal(a.SessionId, challenge.SessionId) || !verify(device, challenge, a.Signature) {
		return
	}
	accepted := &pb.SessionAccepted{SessionId: challenge.SessionId}
	accepted.Signature = r.sign(accepted)
	write(ctx, c, &pb.Envelope{Message: &pb.Envelope_SessionAccepted{SessionAccepted: accepted}})
	message, ok := read(ctx, c)
	p := message.GetTransferPayload()
	if !ok || p == nil || !bytes.Equal(p.SessionId, challenge.SessionId) || p.TransferId == "" {
		return
	}
	unsigned := proto.Clone(p).(*pb.TransferPayload)
	unsigned.Signature = nil
	if !verify(device, unsigned, p.Signature) {
		return
	}
	receipt := &pb.TransferReceipt{TransferId: p.TransferId, Accepted: !r.RejectTransfer}
	if r.RejectTransfer {
		receipt.RejectionReason = "replayed or invalid transfer"
	} else {
		r.mu.Lock()
		r.received = append(r.received, string(p.Utf8Text))
		r.mu.Unlock()
	}
	if r.WrongReceiptID {
		receipt.TransferId = "other"
	}
	write(ctx, c, &pb.Envelope{Message: &pb.Envelope_TransferReceipt{TransferReceipt: receipt}})
	c.Read(ctx)
}
