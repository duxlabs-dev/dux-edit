package scratchpad

import (
	"bufio"
	"context"
	"encoding/binary"
	"io"
	"net"
	"os"
	"path/filepath"
	"slices"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestDetect(t *testing.T) {
	tests := []struct {
		name    string
		env     map[string]string
		sockets []string
		peers   map[string]int
		dms     bool
		want    Target
	}{
		{
			name:    "stale niri socket loses to live hyprland",
			env:     map[string]string{"NIRI_SOCKET": "/run/niri.old.sock", "HYPRLAND_INSTANCE_SIGNATURE": "sig", "XDG_RUNTIME_DIR": "/run/user/1"},
			sockets: []string{"/run/user/1/hypr/sig/.socket.sock"},
			dms:     true,
			want:    Target{Kind: Hyprland, Socket: "/run/user/1/hypr/sig/.socket.sock"},
		},
		{
			name:    "niri without dms",
			env:     map[string]string{"NIRI_SOCKET": "/run/niri.sock", "SWAYSOCK": "/run/sway.sock"},
			sockets: []string{"/run/niri.sock", "/run/sway.sock"},
			want:    Target{},
		},
		{
			name:    "niri with dms",
			env:     map[string]string{"NIRI_SOCKET": "/run/niri.sock"},
			sockets: []string{"/run/niri.sock"},
			dms:     true,
			want:    Target{Kind: DMS, Socket: "/run/niri.sock"},
		},
		{
			name:    "hyprland falls back to /tmp/hypr",
			env:     map[string]string{"HYPRLAND_INSTANCE_SIGNATURE": "sig", "XDG_RUNTIME_DIR": "/run/user/1"},
			sockets: []string{"/tmp/hypr/sig/.socket.sock"},
			want:    Target{Kind: Hyprland, Socket: "/tmp/hypr/sig/.socket.sock"},
		},
		{
			name:    "mango",
			env:     map[string]string{"MANGO_INSTANCE_SIGNATURE": "/run/mango.sock", "NIRI_SOCKET": "/run/niri.sock"},
			sockets: []string{"/run/mango.sock", "/run/niri.sock"},
			want:    Target{Kind: Mango, Socket: "/run/mango.sock"},
		},
		{
			name:    "live niri of another session loses to the compositor serving our display",
			env:     map[string]string{"NIRI_SOCKET": "/run/niri.sock", "HYPRLAND_INSTANCE_SIGNATURE": "sig", "XDG_RUNTIME_DIR": "/run/user/1", "WAYLAND_DISPLAY": "wayland-1"},
			sockets: []string{"/run/niri.sock", "/run/user/1/hypr/sig/.socket.sock"},
			peers:   map[string]int{"/run/user/1/wayland-1": 200, "/run/niri.sock": 100, "/run/user/1/hypr/sig/.socket.sock": 200},
			dms:     true,
			want:    Target{Kind: Hyprland, Socket: "/run/user/1/hypr/sig/.socket.sock"},
		},
		{
			name:    "absolute WAYLAND_DISPLAY",
			env:     map[string]string{"SWAYSOCK": "/run/sway.sock", "MANGO_INSTANCE_SIGNATURE": "/run/mango.sock", "WAYLAND_DISPLAY": "/run/nested/wl"},
			sockets: []string{"/run/sway.sock", "/run/mango.sock"},
			peers:   map[string]int{"/run/nested/wl": 300, "/run/mango.sock": 100, "/run/sway.sock": 300},
			want:    Target{Kind: Sway, Socket: "/run/sway.sock"},
		},
		{
			name:    "no socket belongs to our compositor",
			env:     map[string]string{"SWAYSOCK": "/run/sway.sock", "XDG_RUNTIME_DIR": "/run/user/1", "WAYLAND_DISPLAY": "wayland-1"},
			sockets: []string{"/run/sway.sock"},
			peers:   map[string]int{"/run/user/1/wayland-1": 200, "/run/sway.sock": 100},
			want:    Target{},
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got := Detect(Env{
				Getenv:   func(k string) string { return tt.env[k] },
				IsSocket: func(p string) bool { return slices.Contains(tt.sockets, p) },
				PeerPID: func(p string) (int, bool) {
					pid, ok := tt.peers[p]
					return pid, ok
				},
				DMS: func() bool { return tt.dms },
			})
			assert.Equal(t, tt.want, got)
		})
	}
}

func TestPeerPID(t *testing.T) {
	sock := filepath.Join(t.TempDir(), "s.sock")
	ln, err := net.Listen("unix", sock)
	require.NoError(t, err)
	t.Cleanup(func() { ln.Close() })

	pid, ok := peerPID(sock)
	assert.True(t, ok)
	assert.Equal(t, os.Getpid(), pid)

	_, ok = peerPID(filepath.Join(t.TempDir(), "missing.sock"))
	assert.False(t, ok)
}

func TestDMSResult(t *testing.T) {
	assert.NoError(t, dmsResult("SCRATCHPAD_MOVED\n"))
	assert.ErrorIs(t, dmsResult("SCRATCHPAD_UNSUPPORTED_COMPOSITOR\n"), ErrUnsupported)
	assert.ErrorIs(t, dmsResult("SCRATCHPAD_NO_FOCUSED_WINDOW\n"), ErrFailed)
}

func serve(t *testing.T, read func(net.Conn) []byte, reply func([]byte) []byte) (string, <-chan string) {
	t.Helper()
	sock := filepath.Join(t.TempDir(), "s.sock")
	ln, err := net.Listen("unix", sock)
	require.NoError(t, err)
	t.Cleanup(func() { ln.Close() })
	got := make(chan string, 8)
	go func() {
		for {
			conn, err := ln.Accept()
			if err != nil {
				return
			}
			req := read(conn)
			got <- string(req)
			_, _ = conn.Write(reply(req))
			conn.Close()
		}
	}()
	return sock, got
}

func drain(got <-chan string) []string {
	var out []string
	for {
		select {
		case req := <-got:
			out = append(out, req)
		default:
			return out
		}
	}
}

func TestMoveSway(t *testing.T) {
	for _, tt := range []struct {
		reply     string
		replyType uint32
		ok        bool
	}{
		{`[{"success":true}]`, i3RunCommand, true},
		{`[{"success":false,"error":"no focused container"}]`, i3RunCommand, false},
		{`[{"success":true}]`, 1, false},
	} {
		sock, got := serve(t, func(c net.Conn) []byte {
			header := make([]byte, 14)
			_, _ = io.ReadFull(c, header)
			body := make([]byte, binary.LittleEndian.Uint32(header[6:]))
			_, _ = io.ReadFull(c, body)
			if string(header[:6]) != "i3-ipc" || binary.LittleEndian.Uint32(header[10:]) != i3RunCommand {
				return nil
			}
			return body
		}, func([]byte) []byte {
			msg := []byte("i3-ipc")
			msg = binary.LittleEndian.AppendUint32(msg, uint32(len(tt.reply)))
			msg = binary.LittleEndian.AppendUint32(msg, tt.replyType)
			return append(msg, tt.reply...)
		})
		err := Move(context.Background(), Target{Kind: Sway, Socket: sock}, 42)
		assert.Equal(t, []string{"[pid=42] move scratchpad"}, drain(got))
		if tt.ok {
			assert.NoError(t, err)
		} else {
			assert.ErrorIs(t, err, ErrFailed)
		}
	}
}

func TestMoveHyprlandPicksDispatcherSyntax(t *testing.T) {
	for _, tt := range []struct {
		status   string
		dispatch string
	}{
		{`{"configProvider":"lua"}`, `dispatch hl.dsp.window.move({ workspace = "special", window = "pid:42", follow = false })`},
		{"unknown request", "dispatch movetoworkspacesilent special,pid:42"},
	} {
		sock, got := serve(t, func(c net.Conn) []byte {
			buf := make([]byte, 512)
			n, _ := c.Read(buf)
			return buf[:n]
		}, func(req []byte) []byte {
			if string(req) == "j/status" {
				return []byte(tt.status)
			}
			return []byte("ok")
		})
		require.NoError(t, Move(context.Background(), Target{Kind: Hyprland, Socket: sock}, 42))
		assert.Equal(t, []string{"j/status", tt.dispatch}, drain(got))
	}
}

func readLine(c net.Conn) []byte {
	line, _ := bufio.NewReader(c).ReadBytes('\n')
	return line
}

func TestMoveMangoTargetsOurClient(t *testing.T) {
	sock, got := serve(t, readLine, func(req []byte) []byte {
		if string(req) == "get all-clients\n" {
			return []byte(`{"clients":[{"id":3,"pid":10,"is_focused":true},{"id":7,"pid":42}]}` + "\n")
		}
		return []byte(`{"success":true}` + "\n")
	})
	require.NoError(t, Move(context.Background(), Target{Kind: Mango, Socket: sock}, 42))
	assert.Equal(t, []string{"get all-clients\n", "dispatch minimized client,7\n"}, drain(got))

	assert.ErrorIs(t, Move(context.Background(), Target{Kind: Mango, Socket: sock}, 99), ErrFailed)
	assert.Equal(t, []string{"get all-clients\n"}, drain(got))
}

func TestMoveDMSRefusesWhenAnotherWindowHasFocus(t *testing.T) {
	for _, reply := range []string{
		`{"Ok":{"FocusedWindow":{"id":5,"pid":10}}}`,
		`{"Ok":{"FocusedWindow":null}}`,
		`{"Err":"boom"}`,
	} {
		sock, got := serve(t, readLine, func([]byte) []byte { return []byte(reply + "\n") })
		assert.ErrorIs(t, Move(context.Background(), Target{Kind: DMS, Socket: sock}, 42), ErrFailed)
		assert.Equal(t, []string{"\"FocusedWindow\"\n"}, drain(got))
	}
}

func TestMoveNeedsOurPID(t *testing.T) {
	assert.ErrorIs(t, Move(context.Background(), Target{}, 42), ErrUnsupported)
	assert.ErrorIs(t, Move(context.Background(), Target{Kind: Sway, Socket: "/nonexistent"}, 0), ErrFailed)
}
