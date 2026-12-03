// Package scratchpad moves Dux Edit's window to the compositor's scratchpad.
package scratchpad

import (
	"bufio"
	"bytes"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"

	"github.com/duxlabs-dev/dux-go/shellapp"
	"golang.org/x/sys/unix"
)

type Kind string

const (
	None     Kind = ""
	DMS      Kind = "dms"
	Sway     Kind = "sway"
	Hyprland Kind = "hyprland"
	Mango    Kind = "mango"
)

var (
	ErrUnsupported = errors.New("no scratchpad on this compositor")
	ErrFailed      = errors.New("scratchpad move failed")
)

// Socket is the compositor's IPC socket; for DMS it is niri's.
type Target struct {
	Kind   Kind
	Socket string
}

type Env struct {
	Getenv   func(string) string
	IsSocket func(string) bool
	// PeerPID reports the pid of the process listening on a unix socket.
	PeerPID func(string) (int, bool)
	DMS     func() bool
}

func System() Env {
	return Env{Getenv: os.Getenv, IsSocket: isSocket, PeerPID: peerPID, DMS: dmsAvailable}
}

// Detect picks the IPC socket served by the same process as our Wayland
// display, since a nested session or a stale env var can name a live socket
// of another compositor. When the display's server is unknown it falls back
// to DMS's env order.
func Detect(e Env) Target {
	compositor, known := e.PeerPID(waylandSocket(e.Getenv))
	for _, c := range candidates(e) {
		if known {
			if pid, ok := e.PeerPID(c.Socket); !ok || pid != compositor {
				continue
			}
		}
		// niri has no scratchpad; DMS emulates one with named workspaces.
		if c.Kind == DMS && !e.DMS() {
			return Target{}
		}
		return c
	}
	return Target{}
}

// candidates lists live sockets in DMS's env order; stale vars leak into the systemd user environment.
func candidates(e Env) []Target {
	var found []Target
	if sock := e.Getenv("MANGO_INSTANCE_SIGNATURE"); sock != "" && e.IsSocket(sock) {
		found = append(found, Target{Kind: Mango, Socket: sock})
	}
	if sock := e.Getenv("NIRI_SOCKET"); sock != "" && e.IsSocket(sock) {
		found = append(found, Target{Kind: DMS, Socket: sock})
	}
	if sock := e.Getenv("SWAYSOCK"); sock != "" && e.IsSocket(sock) {
		found = append(found, Target{Kind: Sway, Socket: sock})
	}
	sig := e.Getenv("HYPRLAND_INSTANCE_SIGNATURE")
	if sig == "" {
		return found
	}
	dirs := []string{"/tmp/hypr"}
	if runtime := e.Getenv("XDG_RUNTIME_DIR"); runtime != "" {
		dirs = []string{filepath.Join(runtime, "hypr"), "/tmp/hypr"}
	}
	for _, dir := range dirs {
		if sock := filepath.Join(dir, sig, ".socket.sock"); e.IsSocket(sock) {
			found = append(found, Target{Kind: Hyprland, Socket: sock})
		}
	}
	return found
}

func waylandSocket(getenv func(string) string) string {
	display := getenv("WAYLAND_DISPLAY")
	switch {
	case display == "":
		return ""
	case filepath.IsAbs(display):
		return display
	}
	runtime := getenv("XDG_RUNTIME_DIR")
	if runtime == "" {
		return ""
	}
	return filepath.Join(runtime, display)
}

func isSocket(path string) bool {
	info, err := os.Stat(path)
	return err == nil && info.Mode()&os.ModeSocket != 0
}

// peerPID connects and hangs up without speaking the protocol. A pid of 0
// means the server is outside our pid namespace, which proves nothing.
func peerPID(path string) (int, bool) {
	if path == "" {
		return 0, false
	}
	conn, err := net.DialTimeout("unix", path, 500*time.Millisecond)
	if err != nil {
		return 0, false
	}
	defer conn.Close()
	raw, err := conn.(*net.UnixConn).SyscallConn()
	if err != nil {
		return 0, false
	}
	var cred *unix.Ucred
	var credErr error
	if err := raw.Control(func(fd uintptr) {
		cred, credErr = unix.GetsockoptUcred(int(fd), unix.SOL_SOCKET, unix.SO_PEERCRED)
	}); err != nil || credErr != nil {
		return 0, false
	}
	return int(cred.Pid), cred.Pid > 0
}

// Only a DMS shell of this Wayland display; dms routes its ipc call to that same instance.
func dmsAvailable() bool {
	if _, ok := shellapp.New(shellapp.Config{ID: "dms", LegacyIDs: []string{"danklinux"}}).SessionSocketPath(); !ok {
		return false
	}
	_, err := exec.LookPath("dms")
	return err == nil
}

// Move sends the window of the process pid, our UI, to the scratchpad of t.
func Move(ctx context.Context, t Target, pid int) error {
	if t.Kind == None {
		return ErrUnsupported
	}
	if pid <= 0 {
		return fmt.Errorf("%w: no window to move", ErrFailed)
	}
	ctx, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()
	switch t.Kind {
	case DMS:
		return moveDMS(ctx, t.Socket, pid)
	case Sway:
		return moveSway(ctx, t.Socket, pid)
	case Hyprland:
		return moveHyprland(ctx, t.Socket, pid)
	case Mango:
		return moveMango(ctx, t.Socket, pid)
	}
	return ErrUnsupported
}

// DMS only moves the focused window, so check through niri that it is still ours.
func moveDMS(ctx context.Context, niriSock string, pid int) error {
	focused, err := niriFocusedPID(ctx, niriSock)
	if err != nil {
		return err
	}
	if focused != pid {
		return fmt.Errorf("%w: another window has focus", ErrFailed)
	}
	out, err := exec.CommandContext(ctx, "dms", "ipc", "call", "scratchpad", "move", "special").Output()
	if err != nil {
		return fmt.Errorf("%w: dms ipc: %v", ErrFailed, err)
	}
	return dmsResult(string(out))
}

func niriFocusedPID(ctx context.Context, sock string) (int, error) {
	line, err := lineRequest(ctx, sock, "\"FocusedWindow\"\n")
	if err != nil {
		return 0, err
	}
	var reply struct {
		Ok *struct {
			FocusedWindow *struct {
				PID int `json:"pid"`
			}
		}
		Err string
	}
	if err := json.Unmarshal(line, &reply); err != nil || reply.Ok == nil {
		return 0, fmt.Errorf("%w: niri: %s", ErrFailed, line)
	}
	if reply.Ok.FocusedWindow == nil {
		return 0, nil
	}
	return reply.Ok.FocusedWindow.PID, nil
}

func dmsResult(out string) error {
	lines := strings.Split(strings.TrimSpace(out), "\n")
	switch last := strings.TrimSpace(lines[len(lines)-1]); last {
	case "SCRATCHPAD_MOVED":
		return nil
	case "SCRATCHPAD_UNSUPPORTED_COMPOSITOR":
		return ErrUnsupported
	default:
		return fmt.Errorf("%w: dms: %s", ErrFailed, last)
	}
}

func dial(ctx context.Context, sock string) (net.Conn, error) {
	var d net.Dialer
	conn, err := d.DialContext(ctx, "unix", sock)
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrFailed, err)
	}
	if deadline, ok := ctx.Deadline(); ok {
		_ = conn.SetDeadline(deadline)
	}
	return conn, nil
}

// i3 IPC, which sway and scroll speak: magic, then little-endian length and type.
const (
	i3Magic      = "i3-ipc"
	i3RunCommand = 0
	i3MaxReply   = 64 << 10
)

func moveSway(ctx context.Context, sock string, pid int) error {
	conn, err := dial(ctx, sock)
	if err != nil {
		return err
	}
	defer conn.Close()

	payload := fmt.Sprintf("[pid=%d] move scratchpad", pid)
	msg := make([]byte, 0, len(i3Magic)+8+len(payload))
	msg = append(msg, i3Magic...)
	msg = binary.LittleEndian.AppendUint32(msg, uint32(len(payload)))
	msg = binary.LittleEndian.AppendUint32(msg, i3RunCommand)
	msg = append(msg, payload...)
	if _, err := conn.Write(msg); err != nil {
		return fmt.Errorf("%w: %v", ErrFailed, err)
	}

	header := make([]byte, len(i3Magic)+8)
	if _, err := io.ReadFull(conn, header); err != nil || string(header[:len(i3Magic)]) != i3Magic {
		return fmt.Errorf("%w: bad sway reply", ErrFailed)
	}
	size := binary.LittleEndian.Uint32(header[len(i3Magic):])
	if size > i3MaxReply || binary.LittleEndian.Uint32(header[len(i3Magic)+4:]) != i3RunCommand {
		return fmt.Errorf("%w: bad sway reply", ErrFailed)
	}
	body := make([]byte, size)
	if _, err := io.ReadFull(conn, body); err != nil {
		return fmt.Errorf("%w: %v", ErrFailed, err)
	}
	var results []struct {
		Success bool   `json:"success"`
		Error   string `json:"error"`
	}
	if err := json.Unmarshal(body, &results); err != nil || len(results) == 0 {
		return fmt.Errorf("%w: bad sway reply", ErrFailed)
	}
	if !results[0].Success {
		return fmt.Errorf("%w: sway: %s", ErrFailed, results[0].Error)
	}
	return nil
}

// Hyprland answers one request per connection and closes it.
func hyprRequest(ctx context.Context, sock, request string) (string, error) {
	conn, err := dial(ctx, sock)
	if err != nil {
		return "", err
	}
	defer conn.Close()
	if _, err := conn.Write([]byte(request)); err != nil {
		return "", fmt.Errorf("%w: %v", ErrFailed, err)
	}
	reply, err := io.ReadAll(io.LimitReader(conn, 1<<20))
	if err != nil {
		return "", fmt.Errorf("%w: %v", ErrFailed, err)
	}
	return string(reply), nil
}

// A Lua config takes Lua dispatchers; older releases answer j/status with "unknown request".
func moveHyprland(ctx context.Context, sock string, pid int) error {
	status, err := hyprRequest(ctx, sock, "j/status")
	if err != nil {
		return err
	}
	var parsed struct {
		ConfigProvider string `json:"configProvider"`
	}
	dispatch := fmt.Sprintf("dispatch movetoworkspacesilent special,pid:%d", pid)
	if json.Unmarshal([]byte(status), &parsed) == nil && parsed.ConfigProvider == "lua" {
		dispatch = fmt.Sprintf(`dispatch hl.dsp.window.move({ workspace = "special", window = "pid:%d", follow = false })`, pid)
	}
	reply, err := hyprRequest(ctx, sock, dispatch)
	if err != nil {
		return err
	}
	if reply = strings.TrimSpace(reply); reply != "ok" {
		return fmt.Errorf("%w: hyprland: %s", ErrFailed, reply)
	}
	return nil
}

// lineRequest sends one request and reads the one-line reply, for mango and niri.
func lineRequest(ctx context.Context, sock, request string) ([]byte, error) {
	conn, err := dial(ctx, sock)
	if err != nil {
		return nil, err
	}
	defer conn.Close()
	if _, err := conn.Write([]byte(request)); err != nil {
		return nil, fmt.Errorf("%w: %v", ErrFailed, err)
	}
	line, err := bufio.NewReader(io.LimitReader(conn, 1<<20)).ReadBytes('\n')
	if err != nil && len(line) == 0 {
		return nil, fmt.Errorf("%w: %v", ErrFailed, err)
	}
	return bytes.TrimSpace(line), nil
}

// mango keeps minimized windows in its scratchpad (toggle_scratchpad shows
// them). Releases without `client,<id>` reject the dispatch rather than
// minimizing the focused window.
func moveMango(ctx context.Context, sock string, pid int) error {
	line, err := lineRequest(ctx, sock, "get all-clients\n")
	if err != nil {
		return err
	}
	var all struct {
		Clients []struct {
			ID  int `json:"id"`
			PID int `json:"pid"`
		} `json:"clients"`
	}
	if err := json.Unmarshal(line, &all); err != nil {
		return fmt.Errorf("%w: mango: %s", ErrFailed, line)
	}
	id := 0
	for _, c := range all.Clients {
		if c.PID == pid {
			id = c.ID
			break
		}
	}
	if id <= 0 {
		return fmt.Errorf("%w: mango lists no window of pid %d", ErrFailed, pid)
	}
	line, err = lineRequest(ctx, sock, fmt.Sprintf("dispatch minimized client,%d\n", id))
	if err != nil {
		return err
	}
	var reply struct {
		Success bool `json:"success"`
	}
	if json.Unmarshal(line, &reply) != nil || !reply.Success {
		return fmt.Errorf("%w: mango: %s", ErrFailed, line)
	}
	return nil
}
