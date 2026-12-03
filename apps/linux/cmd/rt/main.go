// Command rt sends text to the clipboard of a paired Mac running Remember This.
package main

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"os/signal"
	"strconv"
	"strings"
	"syscall"
	"time"
	"unicode/utf8"

	"golang.org/x/term"

	"remember-this/linux/internal/client"
	"remember-this/linux/internal/invitation"
	"remember-this/linux/internal/store"
)

const (
	defaultPort = 47653
	maxInput    = 1 << 20
	usage       = `Usage:
  rt connect <ip>[:port]   pair with a Mac
  rt <text>                send text to the Mac's clipboard
  command | rt             send the output of a command
  rt -- <text>             send text that starts with "connect"
`
)

var errUsage = errors.New("usage")

type input struct {
	Reader     io.Reader
	IsTTY      bool
	ReadSecret func() (string, error)
}

func main() {
	fd := int(os.Stdin.Fd())
	state, _ := term.GetState(fd) // nil when stdin is not a terminal
	interrupt := make(chan os.Signal, 1)
	signal.Notify(interrupt, os.Interrupt, syscall.SIGTERM)
	go func() {
		<-interrupt
		if state != nil {
			term.Restore(fd, state) // the code prompt turns echo off
		}
		os.Exit(130)
	}()

	os.Exit(run(os.Args[1:], input{
		Reader: os.Stdin,
		IsTTY:  state != nil,
		ReadSecret: func() (string, error) {
			secret, err := term.ReadPassword(fd)
			fmt.Fprintln(os.Stderr)
			return string(secret), err
		},
	}, os.Stderr))
}

func run(args []string, in input, errOut io.Writer) int {
	var err error
	switch {
	case len(args) == 0 && in.IsTTY:
		err = errUsage
	case len(args) == 1 && (args[0] == "-h" || args[0] == "--help"):
		fmt.Fprint(errOut, usage)
		return 0
	case len(args) > 0 && args[0] == "connect":
		if len(args) != 2 {
			err = errUsage
		} else {
			err = connect(args[1], in, errOut)
		}
	default:
		if len(args) > 0 && args[0] == "--" {
			args = args[1:]
		}
		err = send(args, in, errOut)
	}
	switch {
	case err == errUsage:
		fmt.Fprint(errOut, usage)
		return 2
	case err != nil:
		fmt.Fprintf(errOut, "rt: %v\n", err)
		return 1
	}
	return 0
}

func connect(target string, in input, errOut io.Writer) error {
	host, port, err := parseAddress(target)
	if err != nil {
		return err
	}
	var code string
	if in.IsTTY {
		fmt.Fprint(errOut, "Pairing code: ")
		code, err = in.ReadSecret()
	} else {
		code, err = bufio.NewReader(io.LimitReader(in.Reader, 8192)).ReadString('\n')
		if errors.Is(err, io.EOF) {
			err = nil
		}
	}
	if err != nil {
		return errors.New("cannot read the pairing code")
	}
	inv, err := invitation.Parse(code, time.Now())
	if err != nil {
		return err
	}
	s, err := store.Open("")
	if err != nil {
		return err
	}
	deviceID, key, err := s.Identity()
	if err != nil {
		return err
	}
	mac, err := client.Pair(context.Background(), inv, host, port, deviceID, key, deviceName())
	if err != nil {
		return err
	}
	if err := s.Save(mac); err != nil {
		return fmt.Errorf("paired, but cannot save it: %w", err)
	}
	fmt.Fprintf(errOut, "✓ Paired with %q\n", mac.Name)
	return nil
}

func send(words []string, in input, errOut io.Writer) error {
	data := []byte(strings.Join(words, " "))
	s, err := store.Open("")
	if err != nil {
		return err
	}
	mac, err := s.Load()
	if err != nil {
		return err
	}
	if mac == nil {
		return errors.New("not paired yet; run rt connect <ip>")
	}
	if len(words) == 0 {
		if data, err = io.ReadAll(io.LimitReader(in.Reader, maxInput+1)); err != nil {
			return fmt.Errorf("cannot read input: %w", err)
		}
	}
	switch {
	case len(data) == 0:
		return errors.New("nothing to send")
	case len(data) > maxInput:
		return errors.New("text is too large: the limit is just under 1 MiB")
	case !utf8.Valid(data):
		return errors.New("only UTF-8 text can be sent")
	}
	_, key, err := s.Identity()
	if err != nil {
		return err
	}
	if err := client.SendText(context.Background(), *mac, data, key); err != nil {
		return err
	}
	fmt.Fprintln(errOut, "✓ Sent")
	return nil
}

func parseAddress(value string) (string, int, error) {
	invalid := fmt.Errorf("invalid address %q; use <ip> or <ip>:<port>", value)
	host, port := value, defaultPort
	switch {
	case net.ParseIP(value) != nil:
	case strings.HasPrefix(value, "[") && strings.HasSuffix(value, "]"):
		host = value[1 : len(value)-1]
	case strings.Contains(value, ":"):
		h, p, err := net.SplitHostPort(value)
		if err != nil {
			return "", 0, invalid
		}
		n, err := strconv.Atoi(p)
		if err != nil || n < 1 || n > 65535 {
			return "", 0, invalid
		}
		host, port = h, n
	}
	if host == "" || strings.ContainsAny(host, " /?#@%[]") {
		return "", 0, invalid
	}
	return host, port, nil
}

func deviceName() string {
	name, err := os.Hostname()
	if err != nil || name == "" {
		return "linux"
	}
	if r := []rune(name); len(r) > 64 {
		return string(r[:64])
	}
	return name
}
