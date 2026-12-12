package backend

import (
	"context"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/duxlabs-dev/dux-edit/core/internal/paths"
	"github.com/duxlabs-dev/dux-edit/core/internal/swap"
	"github.com/duxlabs-dev/dux-go/ipc"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func startBackend(t *testing.T) *Backend {
	t.Helper()
	dir := t.TempDir()
	// A socket path is capped near 108 bytes, so its dir leaves the test name out.
	runtime, err := os.MkdirTemp("", "dux")
	require.NoError(t, err)
	t.Cleanup(func() { os.RemoveAll(runtime) })
	t.Setenv("XDG_RUNTIME_DIR", runtime)
	t.Setenv("XDG_CONFIG_HOME", filepath.Join(dir, "config"))
	t.Setenv("XDG_STATE_HOME", filepath.Join(dir, "state"))
	t.Setenv("XDG_CACHE_HOME", filepath.Join(dir, "cache"))
	t.Setenv("DBUS_SESSION_BUS_ADDRESS", "unix:path="+filepath.Join(dir, "no-bus"))
	b, err := Start(context.Background(), "dux-edit", "test")
	require.NoError(t, err)
	t.Cleanup(b.Close)
	return b
}

func request(t *testing.T, b *Backend, method string, params map[string]any) map[string]any {
	t.Helper()
	client, err := ipc.Dial(b.SocketPath())
	require.NoError(t, err)
	defer client.Close()

	resp, err := client.Call(ipc.Request{ID: 1, Method: method, Params: params})
	require.NoError(t, err)
	require.Empty(t, resp.Error)
	result, ok := (*resp.Result).(map[string]any)
	require.True(t, ok)
	return result
}

func TestEditsReachTheMirrorInVersionOrder(t *testing.T) {
	b := startBackend(t)
	path := filepath.Join(t.TempDir(), "note.txt")
	require.NoError(t, os.WriteFile(path, []byte("hello"), 0o644))

	opened := request(t, b, "doc.open", map[string]any{"path": path})
	require.Equal(t, "hello", opened["text"])
	docID := opened["docId"]

	request(t, b, "doc.edit", map[string]any{"docId": docID, "version": 2, "start": 6, "removed": 0, "text": "?", "length": 7})
	request(t, b, "doc.edit", map[string]any{"docId": docID, "version": 1, "start": 5, "removed": 0, "text": "!", "length": 6})

	text := request(t, b, "doc.text", map[string]any{"docId": docID, "version": 2})
	assert.Equal(t, "hello!?", text["text"])
}

func TestEditsRejectInvalidUndoMetadata(t *testing.T) {
	b := startBackend(t)
	opened := request(t, b, "doc.open", nil)
	for _, metadata := range []map[string]any{
		{"undoSteps": -1},
		{"undoSteps": 1.5},
		{"undoSteps": "1"},
		{"undoSteps": nil},
		{"undoSteps": 1, "redo": "yes"},
		{"redo": true},
	} {
		params := map[string]any{
			"docId": opened["docId"], "version": 1,
			"start": 0, "removed": 0, "text": "invalid", "length": 7,
		}
		for key, value := range metadata {
			params[key] = value
		}
		result := request(t, b, "doc.edit", params)
		assert.Equal(t, "INVALID", result["code"], "%v", metadata)
	}
	text := request(t, b, "doc.text", map[string]any{"docId": opened["docId"]})
	assert.Empty(t, text["text"])
}

func TestEveryRouteIsDescribed(t *testing.T) {
	b := startBackend(t)
	for _, spec := range Methods {
		// These leave the sandbox: a signal to the test process, a portal dialog, the user's DMS files.
		if slices.Contains([]string{"subscribe", "ui.quit", "dialog.openFiles", "dialog.saveFile", "import.dms"}, spec.Name) {
			continue
		}
		client, err := ipc.Dial(b.SocketPath())
		require.NoError(t, err)
		resp, err := client.Call(ipc.Request{ID: 1, Method: spec.Name})
		client.Close()
		require.NoError(t, err)
		assert.NotContains(t, resp.Error, "unknown method", spec.Name)
	}
}

func TestSecondWindowLeavesMainSessionAndSocketAlone(t *testing.T) {
	t.Setenv("DUX_EDIT_EPHEMERAL", "")
	first := startBackend(t)
	t.Setenv("DUX_EDIT_EPHEMERAL", "1")
	second, err := Start(context.Background(), "dux-edit", "test")
	require.NoError(t, err)
	t.Cleanup(second.Close)
	assert.False(t, first.Ephemeral())
	assert.True(t, second.Ephemeral())
	assert.NotEqual(t, first.SocketPath(), second.SocketPath())
	socket, err := ipc.FindRunningSocket("dux-edit")
	require.NoError(t, err)
	assert.Equal(t, first.SocketPath(), socket)
}

func TestALostStartRaceNeverBecomesASecondWindow(t *testing.T) {
	t.Setenv("DUX_EDIT_EPHEMERAL", "")
	sessionWait = 100 * time.Millisecond
	t.Cleanup(func() { sessionWait = 3 * time.Second })
	startBackend(t)
	_, err := Start(context.Background(), "dux-edit", "test")
	require.ErrorIs(t, err, ErrSessionHeld)
}

func TestARestartWaitsForTheOldCoreToLetGoOfTheSession(t *testing.T) {
	t.Setenv("DUX_EDIT_EPHEMERAL", "1")
	startBackend(t)
	dir, err := paths.StateDir()
	require.NoError(t, err)
	old, err := swap.Dir(dir).Lock("session")
	require.NoError(t, err)
	time.AfterFunc(100*time.Millisecond, old.Release)

	t.Setenv("DUX_EDIT_EPHEMERAL", "")
	next, err := Start(context.Background(), "dux-edit", "test")
	require.NoError(t, err)
	t.Cleanup(next.Close)
	assert.False(t, next.Ephemeral())
}

func TestTabSwitchFlushIsScopedToTheOutgoingDocument(t *testing.T) {
	b := startBackend(t)
	first := request(t, b, "doc.open", nil)
	second := request(t, b, "doc.open", nil)
	for _, doc := range []map[string]any{first, second} {
		request(t, b, "doc.edit", map[string]any{"docId": doc["docId"], "version": 1, "text": "draft", "length": 5})
	}
	reply := request(t, b, "doc.flush", map[string]any{"docId": first["docId"], "version": 1})
	require.Equal(t, true, reply["ok"])
	dir := filepath.Join(os.Getenv("XDG_STATE_HOME"), "dux", "edit", "swap")
	assert.FileExists(t, filepath.Join(dir, first["swapId"].(string)+".txt"))
	assert.NoFileExists(t, filepath.Join(dir, second["swapId"].(string)+".txt"))
}
