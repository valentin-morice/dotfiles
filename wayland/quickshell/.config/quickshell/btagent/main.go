// qs-bt-agent: a BlueZ pairing agent whose prompts are answered by the
// Quickshell shell (PairingDialog.qml), so devices that show or ask for a code
// (keyboards, phones) can pair from the menu / Settings window, not only
// "just works" ones.
//
// Quickshell runs it as a child process and talks JSON lines over its stdio:
//
//	stdout, one event per line:
//	  {"kind":"ready"}                                  registered as default agent
//	  {"id":3,"kind":"confirm","device":P,"name":N,"code":"123456"}
//	  {"id":4,"kind":"enter-pin","device":P,"name":N}   legacy PIN, 1-16 chars
//	  {"id":5,"kind":"enter-passkey","device":P,"name":N} 6 digits
//	  {"id":6,"kind":"authorize","device":P,"name":N}    incoming pairing
//	  {"id":7,"kind":"authorize-service","device":P,"name":N,"service":"Audio Sink"}
//	  {"kind":"display","device":P,"name":N,"code":"0042","entered":2}
//	  {"kind":"cancel"}                                  BlueZ gave up; close the prompt
//
//	stdin, one reply per request id:
//	  {"id":3,"ok":true}  {"id":4,"ok":true,"value":"0000"}  {"id":6,"ok":false}
//
// "display" events need no reply: the code is shown until pairing ends.
//
// Lifetime: stdin closing (Quickshell quit or restarted) unregisters the agent
// and exits. If bluetoothd restarts, the agent registers again.
package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"os"
	"strconv"
	"strings"
	"sync"

	"github.com/godbus/dbus/v5"
)

const (
	agentPath  = dbus.ObjectPath("/org/quickshell/btagent")
	agentIface = "org.bluez.Agent1"
	// KeyboardDisplay: we can both show a code and let the user type one, so
	// BlueZ picks the strongest pairing method the device supports.
	capability = "KeyboardDisplay"
)

var (
	errRejected = dbus.NewError("org.bluez.Error.Rejected", nil)
	errCanceled = dbus.NewError("org.bluez.Error.Canceled", nil)
)

// Event is one line to Quickshell.
type Event struct {
	ID      uint64 `json:"id,omitempty"`
	Kind    string `json:"kind"`
	Device  string `json:"device,omitempty"`
	Name    string `json:"name,omitempty"`
	Code    string `json:"code,omitempty"`
	Entered *int   `json:"entered,omitempty"`
	Service string `json:"service,omitempty"`
}

// Reply is one line from Quickshell, answering the request with the same id.
type Reply struct {
	ID    uint64 `json:"id"`
	OK    bool   `json:"ok"`
	Value string `json:"value,omitempty"`
}

// Agent implements org.bluez.Agent1. godbus serves each incoming call on its
// own goroutine, so a request blocked waiting for the user never blocks
// Cancel (or a second request).
type Agent struct {
	nameOf    func(dbus.ObjectPath) string // device path -> display name
	isTrusted func(dbus.ObjectPath) bool   // paired + trusted: no prompt

	outMu sync.Mutex
	out   *json.Encoder

	mu      sync.Mutex
	nextID  uint64
	pending map[uint64]chan Reply
}

func NewAgent(out io.Writer) *Agent {
	return &Agent{
		nameOf:    func(p dbus.ObjectPath) string { return string(p) },
		isTrusted: func(dbus.ObjectPath) bool { return false },
		out:       json.NewEncoder(out),
		pending:   map[uint64]chan Reply{},
	}
}

func (a *Agent) emit(ev Event) {
	a.outMu.Lock()
	defer a.outMu.Unlock()
	if err := a.out.Encode(ev); err != nil {
		log.Printf("write event: %v", err)
	}
}

// ask sends a request and waits for its reply. A cancel (from BlueZ, or
// stdin closing) answers every pending request with the zero Reply (id 0):
// answered=false, which callers map to org.bluez.Error.Canceled.
func (a *Agent) ask(ev Event) (Reply, bool) {
	ch := make(chan Reply, 1)
	a.mu.Lock()
	a.nextID++
	ev.ID = a.nextID
	a.pending[ev.ID] = ch
	a.mu.Unlock()

	a.emit(ev)
	r := <-ch
	return r, r.ID != 0
}

// Deliver routes a reply from Quickshell to its waiting request. Unknown ids
// (already canceled) are dropped.
func (a *Agent) Deliver(r Reply) {
	a.mu.Lock()
	ch, ok := a.pending[r.ID]
	delete(a.pending, r.ID)
	a.mu.Unlock()
	if ok {
		ch <- r
	}
}

// cancelAll fails every pending request (reply with id 0 = canceled).
func (a *Agent) cancelAll() {
	a.mu.Lock()
	chans := a.pending
	a.pending = map[uint64]chan Reply{}
	a.mu.Unlock()
	for _, ch := range chans {
		ch <- Reply{}
	}
}

func (a *Agent) event(kind string, dev dbus.ObjectPath) Event {
	return Event{Kind: kind, Device: string(dev), Name: a.nameOf(dev)}
}

// yesNo asks a yes/no question and maps the answer to the D-Bus result.
func (a *Agent) yesNo(ev Event) *dbus.Error {
	r, answered := a.ask(ev)
	if !answered {
		return errCanceled
	}
	if !r.OK {
		return errRejected
	}
	return nil
}

// FormatPasskey renders a BlueZ passkey the way devices show it: 6 digits.
func FormatPasskey(p uint32) string { return fmt.Sprintf("%06d", p) }

// ParsePasskey accepts exactly what a device can show: up to 6 digits.
func ParsePasskey(s string) (uint32, bool) {
	s = strings.TrimSpace(s)
	if s == "" || len(s) > 6 {
		return 0, false
	}
	n, err := strconv.ParseUint(s, 10, 32)
	if err != nil {
		return 0, false
	}
	return uint32(n), true
}

// ValidPin: legacy PIN codes are 1-16 characters (Bluetooth core spec).
func ValidPin(s string) bool { return len(s) >= 1 && len(s) <= 16 }

// --- org.bluez.Agent1 ---------------------------------------------------------

func (a *Agent) Release() *dbus.Error {
	log.Print("released by BlueZ")
	a.cancelAll()
	return nil
}

func (a *Agent) Cancel() *dbus.Error {
	a.cancelAll()
	a.emit(Event{Kind: "cancel"})
	return nil
}

func (a *Agent) RequestPinCode(dev dbus.ObjectPath) (string, *dbus.Error) {
	r, answered := a.ask(a.event("enter-pin", dev))
	if !answered {
		return "", errCanceled
	}
	if !r.OK || !ValidPin(r.Value) {
		return "", errRejected
	}
	return r.Value, nil
}

func (a *Agent) RequestPasskey(dev dbus.ObjectPath) (uint32, *dbus.Error) {
	r, answered := a.ask(a.event("enter-passkey", dev))
	if !answered {
		return 0, errCanceled
	}
	p, valid := ParsePasskey(r.Value)
	if !r.OK || !valid {
		return 0, errRejected
	}
	return p, nil
}

func (a *Agent) DisplayPinCode(dev dbus.ObjectPath, pin string) *dbus.Error {
	ev := a.event("display", dev)
	ev.Code = pin
	a.emit(ev)
	return nil
}

func (a *Agent) DisplayPasskey(dev dbus.ObjectPath, passkey uint32, entered uint16) *dbus.Error {
	ev := a.event("display", dev)
	ev.Code = FormatPasskey(passkey)
	n := int(entered)
	ev.Entered = &n
	a.emit(ev)
	return nil
}

func (a *Agent) RequestConfirmation(dev dbus.ObjectPath, passkey uint32) *dbus.Error {
	ev := a.event("confirm", dev)
	ev.Code = FormatPasskey(passkey)
	return a.yesNo(ev)
}

func (a *Agent) RequestAuthorization(dev dbus.ObjectPath) *dbus.Error {
	return a.yesNo(a.event("authorize", dev))
}

func (a *Agent) AuthorizeService(dev dbus.ObjectPath, uuid string) *dbus.Error {
	// A device you paired and trusted reconnecting its profiles is routine.
	if a.isTrusted(dev) {
		return nil
	}
	ev := a.event("authorize-service", dev)
	ev.Service = ServiceName(uuid)
	return a.yesNo(ev)
}

// ServiceName names the Bluetooth profiles a prompt is likely to be about.
func ServiceName(uuid string) string {
	names := map[string]string{
		"0000110a": "Audio Source", "0000110b": "Audio Sink",
		"0000110c": "Remote Control", "0000110e": "Remote Control",
		"0000111e": "Hands-Free", "0000111f": "Hands-Free",
		"00001108": "Headset", "00001112": "Headset",
		"00001124": "Keyboard / Mouse", "00001812": "Keyboard / Mouse",
		"00001105": "File Transfer", "00001106": "File Transfer",
		"0000112f": "Phone Book", "00001132": "Messages",
		"00001115": "Network", "00001116": "Network",
	}
	if len(uuid) >= 8 {
		if n, ok := names[strings.ToLower(uuid[:8])]; ok {
			return n
		}
	}
	return uuid
}

// --- D-Bus plumbing -------------------------------------------------------------

func deviceProp(conn *dbus.Conn, dev dbus.ObjectPath, prop string) (dbus.Variant, error) {
	return conn.Object("org.bluez", dev).GetProperty("org.bluez.Device1." + prop)
}

func register(conn *dbus.Conn) error {
	mgr := conn.Object("org.bluez", "/org/bluez")
	if err := mgr.Call("org.bluez.AgentManager1.RegisterAgent", 0, agentPath, capability).Err; err != nil {
		return fmt.Errorf("RegisterAgent: %w", err)
	}
	if err := mgr.Call("org.bluez.AgentManager1.RequestDefaultAgent", 0, agentPath).Err; err != nil {
		return fmt.Errorf("RequestDefaultAgent: %w", err)
	}
	return nil
}

func main() {
	log.SetFlags(0)
	log.SetPrefix("qs-bt-agent: ")

	conn, err := dbus.ConnectSystemBus()
	if err != nil {
		log.Fatalf("system bus: %v", err)
	}
	defer conn.Close()

	agent := NewAgent(os.Stdout)
	agent.nameOf = func(dev dbus.ObjectPath) string {
		if v, err := deviceProp(conn, dev, "Alias"); err == nil {
			if s, ok := v.Value().(string); ok && s != "" {
				return s
			}
		}
		return string(dev)
	}
	agent.isTrusted = func(dev dbus.ObjectPath) bool {
		p, err1 := deviceProp(conn, dev, "Paired")
		t, err2 := deviceProp(conn, dev, "Trusted")
		return err1 == nil && err2 == nil && p.Value() == true && t.Value() == true
	}

	if err := conn.Export(agent, agentPath, agentIface); err != nil {
		log.Fatalf("export: %v", err)
	}

	// Re-register whenever bluetoothd (re)appears on the bus.
	if err := conn.AddMatchSignal(
		dbus.WithMatchSender("org.freedesktop.DBus"),
		dbus.WithMatchInterface("org.freedesktop.DBus"),
		dbus.WithMatchMember("NameOwnerChanged"),
		dbus.WithMatchArg(0, "org.bluez"),
	); err != nil {
		log.Fatalf("watch org.bluez: %v", err)
	}
	signals := make(chan *dbus.Signal, 8)
	conn.Signal(signals)

	tryRegister := func() {
		if err := register(conn); err != nil {
			log.Printf("%v (waiting for bluetoothd)", err)
			return
		}
		agent.emit(Event{Kind: "ready"})
	}
	tryRegister()

	// Replies from Quickshell; EOF means it's gone.
	stdinDone := make(chan struct{})
	go func() {
		sc := bufio.NewScanner(os.Stdin)
		for sc.Scan() {
			var r Reply
			if err := json.Unmarshal(sc.Bytes(), &r); err != nil || r.ID == 0 {
				log.Printf("bad reply %q", sc.Text())
				continue
			}
			agent.Deliver(r)
		}
		close(stdinDone)
	}()

	for {
		select {
		case sig := <-signals:
			if sig == nil || len(sig.Body) < 3 {
				continue
			}
			if newOwner, _ := sig.Body[2].(string); newOwner != "" {
				tryRegister()
			} else {
				agent.cancelAll() // bluetoothd went away mid-prompt
			}
		case <-stdinDone:
			agent.cancelAll()
			conn.Object("org.bluez", "/org/bluez").Call("org.bluez.AgentManager1.UnregisterAgent", 0, agentPath)
			return
		}
	}
}
