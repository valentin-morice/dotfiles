package main

import (
	"bufio"
	"encoding/json"
	"io"
	"testing"
	"time"

	"github.com/godbus/dbus/v5"
)

func TestFormatPasskey(t *testing.T) {
	for in, want := range map[uint32]string{0: "000000", 42: "000042", 123456: "123456"} {
		if got := FormatPasskey(in); got != want {
			t.Errorf("FormatPasskey(%d) = %q, want %q", in, got, want)
		}
	}
}

func TestParsePasskey(t *testing.T) {
	good := map[string]uint32{"0": 0, "000042": 42, " 123456 ": 123456, "999999": 999999}
	for in, want := range good {
		if got, ok := ParsePasskey(in); !ok || got != want {
			t.Errorf("ParsePasskey(%q) = %d,%v, want %d,true", in, got, ok, want)
		}
	}
	for _, in := range []string{"", "1234567", "12a456", "-1", "  "} {
		if _, ok := ParsePasskey(in); ok {
			t.Errorf("ParsePasskey(%q) accepted", in)
		}
	}
}

func TestValidPin(t *testing.T) {
	if !ValidPin("0000") || !ValidPin("abcdefghijklmnop") {
		t.Error("valid PIN rejected")
	}
	if ValidPin("") || ValidPin("abcdefghijklmnopq") {
		t.Error("invalid PIN accepted")
	}
}

func TestServiceName(t *testing.T) {
	if got := ServiceName("0000110B-0000-1000-8000-00805f9b34fb"); got != "Audio Sink" {
		t.Errorf("got %q", got)
	}
	if got := ServiceName("deadbeef-0000"); got != "deadbeef-0000" {
		t.Errorf("unknown uuid should pass through, got %q", got)
	}
}

// harness: an agent whose events can be read back and replied to.
type harness struct {
	t      *testing.T
	agent  *Agent
	events *bufio.Scanner
}

func newHarness(t *testing.T) *harness {
	r, w := io.Pipe()
	t.Cleanup(func() { w.Close() })
	a := NewAgent(w)
	a.nameOf = func(dbus.ObjectPath) string { return "MX Keys" }
	return &harness{t: t, agent: a, events: bufio.NewScanner(r)}
}

func (h *harness) next() Event {
	h.t.Helper()
	got := make(chan Event, 1)
	go func() {
		var ev Event
		if h.events.Scan() {
			_ = json.Unmarshal(h.events.Bytes(), &ev)
		}
		got <- ev
	}()
	select {
	case ev := <-got:
		return ev
	case <-time.After(2 * time.Second):
		h.t.Fatal("no event")
		return Event{}
	}
}

func wait[T any](t *testing.T, ch <-chan T) T {
	t.Helper()
	select {
	case v := <-ch:
		return v
	case <-time.After(2 * time.Second):
		t.Fatal("call never returned")
		var zero T
		return zero
	}
}

func TestConfirmAcceptAndReject(t *testing.T) {
	for _, ok := range []bool{true, false} {
		h := newHarness(t)
		res := make(chan *dbus.Error, 1)
		go func() { res <- h.agent.RequestConfirmation("/org/bluez/hci0/dev_X", 42) }()
		ev := h.next()
		if ev.Kind != "confirm" || ev.Code != "000042" || ev.Name != "MX Keys" || ev.ID == 0 {
			t.Fatalf("event = %+v", ev)
		}
		h.agent.Deliver(Reply{ID: ev.ID, OK: ok})
		err := wait(t, res)
		if ok && err != nil {
			t.Errorf("accepted confirm returned %v", err)
		}
		if !ok && (err == nil || err.Name != "org.bluez.Error.Rejected") {
			t.Errorf("rejected confirm returned %v", err)
		}
	}
}

func TestPasskeyEntry(t *testing.T) {
	h := newHarness(t)
	type result struct {
		p   uint32
		err *dbus.Error
	}
	res := make(chan result, 1)
	go func() { p, err := h.agent.RequestPasskey("/dev"); res <- result{p, err} }()
	ev := h.next()
	if ev.Kind != "enter-passkey" {
		t.Fatalf("event = %+v", ev)
	}
	h.agent.Deliver(Reply{ID: ev.ID, OK: true, Value: "004213"})
	if r := wait(t, res); r.err != nil || r.p != 4213 {
		t.Errorf("got %d, %v", r.p, r.err)
	}

	// Garbage is rejected, not passed to BlueZ.
	go func() { p, err := h.agent.RequestPasskey("/dev"); res <- result{p, err} }()
	ev = h.next()
	h.agent.Deliver(Reply{ID: ev.ID, OK: true, Value: "12ab"})
	if r := wait(t, res); r.err == nil || r.err.Name != "org.bluez.Error.Rejected" {
		t.Errorf("bad passkey returned %v", r.err)
	}
}

func TestPinEntry(t *testing.T) {
	h := newHarness(t)
	res := make(chan string, 1)
	go func() { pin, _ := h.agent.RequestPinCode("/dev"); res <- pin }()
	ev := h.next()
	h.agent.Deliver(Reply{ID: ev.ID, OK: true, Value: "0000"})
	if pin := wait(t, res); pin != "0000" {
		t.Errorf("pin = %q", pin)
	}
}

func TestCancelUnblocksPending(t *testing.T) {
	h := newHarness(t)
	res := make(chan *dbus.Error, 1)
	go func() { res <- h.agent.RequestAuthorization("/dev") }()
	ev := h.next()
	if ev.Kind != "authorize" {
		t.Fatalf("event = %+v", ev)
	}
	go h.agent.Cancel()
	if cancel := h.next(); cancel.Kind != "cancel" {
		t.Fatalf("want cancel event, got %+v", cancel)
	}
	if err := wait(t, res); err == nil || err.Name != "org.bluez.Error.Canceled" {
		t.Errorf("canceled request returned %v", err)
	}
	// A late reply for the canceled id is dropped, not a panic or a hang.
	h.agent.Deliver(Reply{ID: ev.ID, OK: true})
}

func TestDisplayPasskeyNeedsNoReply(t *testing.T) {
	h := newHarness(t)
	res := make(chan *dbus.Error, 1)
	go func() { res <- h.agent.DisplayPasskey("/dev", 7, 3) }()
	ev := h.next()
	if ev.Kind != "display" || ev.Code != "000007" || ev.Entered == nil || *ev.Entered != 3 || ev.ID != 0 {
		t.Fatalf("event = %+v", ev)
	}
	if err := wait(t, res); err != nil {
		t.Errorf("display returned %v", err)
	}
}

func TestAuthorizeServiceTrustedSkipsPrompt(t *testing.T) {
	h := newHarness(t)
	h.agent.isTrusted = func(dbus.ObjectPath) bool { return true }
	if err := h.agent.AuthorizeService("/dev", "0000110b-0000-1000-8000-00805f9b34fb"); err != nil {
		t.Errorf("trusted device prompted/rejected: %v", err)
	}
}
