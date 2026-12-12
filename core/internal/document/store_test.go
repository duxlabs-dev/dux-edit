package document

import (
	"bytes"
	"context"
	"crypto/md5"
	"encoding/hex"
	"os"
	"path/filepath"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/duxlabs-dev/dux-edit/core/internal/buffer"
	"github.com/duxlabs-dev/dux-edit/core/internal/swap"
	"github.com/duxlabs-dev/dux-edit/core/internal/watch"
)

type fakeNotifier struct {
	mu      sync.Mutex
	onEvent func(string)
}

func (f *fakeNotifier) Add(string) error    { return nil }
func (f *fakeNotifier) Remove(string) error { return nil }
func (f *fakeNotifier) Close() error        { return nil }

func (f *fakeNotifier) emit(path string) {
	f.mu.Lock()
	on := f.onEvent
	f.mu.Unlock()
	on(path)
}

type harness struct {
	*Store
	notifier *fakeNotifier
	mu       sync.Mutex
	events   []map[string]any
}

func newHarness(t *testing.T, swapDir string) *harness {
	t.Helper()
	h := &harness{notifier: &fakeNotifier{}}
	h.Store = NewStore(func(topic string, data any) {
		h.mu.Lock()
		defer h.mu.Unlock()
		h.events = append(h.events, data.(map[string]any))
	})
	h.SetSwapDir(swapDir)
	h.watchSource = func(on func(string)) (watch.Notifier, error) {
		h.notifier.mu.Lock()
		h.notifier.onEvent = on
		h.notifier.mu.Unlock()
		return h.notifier, nil
	}
	t.Cleanup(h.Shutdown)
	return h
}

func (h *harness) changes() []string {
	h.mu.Lock()
	defer h.mu.Unlock()
	var kinds []string
	for _, ev := range h.events {
		if ev["type"] == "changed" {
			kinds = append(kinds, ev["kind"].(string))
		}
	}
	return kinds
}

func (h *harness) open(t *testing.T, req OpenRequest) OpenResult {
	t.Helper()
	raw := h.Open(req)
	res, ok := raw.(OpenResult)
	require.True(t, ok, "open failed: %#v", raw)
	return res
}

func (h *harness) edit(t *testing.T, docID string, version int64, start, removed int, text string) {
	t.Helper()
	d, ok := h.Get(docID)
	require.True(t, ok)
	length := 0
	d.Read(func(b *buffer.Buffer, _ int64) { length = b.Len16() - removed + buffer.Len16(text) })
	h.Edit(docID, version, start, removed, text, length, nil)
	require.Equal(t, version, d.Version())
}

func (h *harness) save(req SaveRequest) any {
	ctx, cancel := context.WithTimeout(context.Background(), time.Second)
	defer cancel()
	return h.Save(ctx, req)
}

func (h *harness) close(req CloseRequest) any {
	ctx, cancel := context.WithTimeout(context.Background(), time.Second)
	defer cancel()
	return h.Close(ctx, req)
}

func (h *harness) eventTypes() []string {
	h.mu.Lock()
	defer h.mu.Unlock()
	var types []string
	for _, ev := range h.events {
		types = append(types, ev["type"].(string))
	}
	return types
}

func qtMD5(s string) string {
	sum := md5.Sum([]byte(s))
	return hex.EncodeToString(sum[:])
}

func TestMixedLineEndingsSurviveAnEdit(t *testing.T) {
	h := newHarness(t, t.TempDir())
	path := filepath.Join(t.TempDir(), "mixed.txt")
	require.NoError(t, os.WriteFile(path, []byte("a\r\nb\nc\r\nd"), 0o644))

	doc := h.open(t, OpenRequest{Path: path})
	require.True(t, doc.MixedEOL)
	require.Equal(t, "crlf", doc.EOL)
	h.edit(t, doc.DocID, 1, 3, 0, "X")
	h.edit(t, doc.DocID, 2, 1, 0, "\nnew")

	res := h.save(SaveRequest{DocID: doc.DocID, Version: 2})
	require.IsType(t, SaveResult{}, res)
	data, err := os.ReadFile(path)
	require.NoError(t, err)
	assert.Equal(t, "a\r\nnew\r\nbX\nc\r\nd", string(data))

	h.save(SaveRequest{DocID: doc.DocID, Version: 2, EOL: "lf"})
	data, err = os.ReadFile(path)
	require.NoError(t, err)
	assert.Equal(t, "a\nnew\nbX\nc\nd", string(data))
}

func TestMixedLineEndingsSurviveMultilineReplacement(t *testing.T) {
	tests := []struct {
		name   string
		before string
		prefix string
		old    string
		text   string
		want   string
	}{
		{
			name:   "sort",
			before: "c\r\nb\na\rd\r\ne", old: "c\nb\na", text: "a\nb\nc",
			want: "a\rb\nc\r\nd\r\ne",
		},
		{
			name:   "duplicate lines keep occurrence order",
			before: "dup\r\nx\ndup\ry\r\nz", old: "dup\nx\ndup", text: "dup\ndup\nx",
			want: "dup\r\ndup\rx\ny\r\nz",
		},
		{
			name:   "duplicate lines are transformed in place",
			before: "dup\r\ndup\nx\rtail\r\nend", old: "dup\ndup\nx", text: "  dup\n  dup\n  x",
			want: "  dup\r\n  dup\n  x\rtail\r\nend",
		},
		{
			name:   "unchanged duplicate between transformed lines",
			before: "dup\r\ndup\nx\rtail\r\nend", old: "dup\ndup\nx", text: "DUP!\ndup\nX!",
			want: "DUP!\r\ndup\nX!\rtail\r\nend",
		},
		{
			name:   "indent",
			before: "c\r\nb\na\rd\r\ne", old: "c\nb\na", text: "  c\n  b\n  a",
			want: "  c\r\n  b\n  a\rd\r\ne",
		},
		{
			name:   "indent into another line's existing text",
			before: "a\r\n  a\nz\rx\r\nend", old: "a\n  a\nz", text: "  a\n    a\n  z",
			want: "  a\r\n    a\n  z\rx\r\nend",
		},
		{
			name:   "case conversion into another line's existing text",
			before: "a\r\nA\nb\rc\r\nd", old: "a\nA\nb", text: "A\nA\nB",
			want: "A\r\nA\nB\rc\r\nd",
		},
		{
			name:   "case-sensitive sort is not a conversion",
			before: "A\r\na\nb\rc\r\nd", old: "A\na\nb", text: "a\nA\nb",
			want: "a\nA\r\nb\rc\r\nd",
		},
		{
			name:   "transformed and moved lines",
			before: "c\r\nb\na\rd\r\ne", old: "c\nb\na", text: "b\nC\na",
			want: "b\nC\r\na\rd\r\ne",
		},
		{
			name:   "partial UTF-16 replacement",
			before: "prefix😀c\r\nb\na\rtail", prefix: "prefix😀", old: "c\nb\na", text: "C\nB\nA",
			want: "prefix😀C\r\nB\nA\rtail",
		},
		{
			name:   "retained lines after deletion",
			before: "c\r\nb\na\rd\r\ne", old: "c\nb\na", text: "b\na",
			want: "b\na\rd\r\ne",
		},
		{
			name:   "join beside retained lines",
			before: "c\r\nb\na\rd\r\ne", old: "c\nb\na\nd", text: "c\nb a\nd",
			want: "c\r\nb a\rd\r\ne",
		},
		{
			name:   "move an unterminated last line",
			before: "a\r\nb\nc\r\nd", old: "a\nb\nc\nd", text: "d\nb\nc\na",
			want: "d\r\nb\nc\r\na",
		},
		{
			name:   "sort preserves an unterminated EOF",
			before: "d\r\nc\nb\r\na", old: "d\nc\nb\na", text: "a\nb\nc\nd",
			want: "a\r\nb\r\nc\nd",
		},
		{
			name:   "sort with trailing newline",
			before: "c\r\nb\na\r\n", old: "c\nb\na\n", text: "a\nb\nc\n",
			want: "a\r\nb\nc\r\n",
		},
		{
			name:   "new lines use dominant ending",
			before: "c\r\nb\na\rd\r\ne", old: "c\nb\na", text: "new\nb\nc\na",
			want: "new\r\nb\nc\r\na\rd\r\ne",
		},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			h := newHarness(t, t.TempDir())
			path := filepath.Join(t.TempDir(), "mixed.txt")
			require.NoError(t, os.WriteFile(path, []byte(test.before), 0o644))
			doc := h.open(t, OpenRequest{Path: path})
			require.True(t, doc.MixedEOL)

			h.edit(t, doc.DocID, 1, buffer.Len16(test.prefix), buffer.Len16(test.old), test.text)
			require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: doc.DocID, Version: 1}))
			data, err := os.ReadFile(path)
			require.NoError(t, err)
			assert.Equal(t, test.want, string(data))
		})
	}
}

func TestMixedLineEndingsSurviveUndoAndRedo(t *testing.T) {
	type historyEdit struct {
		start, removed int
		text           string
		steps          int
		redo           bool
		want           string
	}
	tests := []struct {
		name  string
		edits []historyEdit
	}{
		{
			name: "join and redo branch",
			edits: []historyEdit{
				{0, 5, "c b a", 1, false, "c b a\rd\r\ne"},
				{0, 5, "c\nb\na", 0, false, "c\r\nb\na\rd\r\ne"},
				{0, 5, "c b a", 1, true, "c b a\rd\r\ne"},
				{0, 5, "c\nb\na", 0, false, "c\r\nb\na\rd\r\ne"},
				{0, 2, "", 1, false, "b\na\rd\r\ne"},
				{0, 0, "c\n", 0, false, "c\r\nb\na\rd\r\ne"},
				{0, 2, "", 1, true, "b\na\rd\r\ne"},
			},
		},
		{
			name: "merged newline typing",
			edits: []historyEdit{
				{2, 0, "\n", 1, false, "c\r\n\r\nb\na\rd\r\ne"},
				{3, 0, "\n", 1, false, "c\r\n\r\n\r\nb\na\rd\r\ne"},
				{2, 2, "", 0, false, "c\r\nb\na\rd\r\ne"},
				{2, 0, "\n\n", 1, true, "c\r\n\r\n\r\nb\na\rd\r\ne"},
			},
		},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			h := newHarness(t, t.TempDir())
			path := filepath.Join(t.TempDir(), "mixed.txt")
			require.NoError(t, os.WriteFile(path, []byte("c\r\nb\na\rd\r\ne"), 0o600))
			doc := h.open(t, OpenRequest{Path: path})
			text := doc.Text
			for i, edit := range test.edits {
				next := buffer.New(text)
				_, err := next.Replace(edit.start, edit.removed, edit.text)
				require.NoError(t, err)
				version := int64(i + 1)
				h.Edit(doc.DocID, version, edit.start, edit.removed, edit.text, next.Len16(),
					&UndoState{Steps: edit.steps, Redo: edit.redo})
				require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: doc.DocID, Version: version, MD5: qtMD5(next.Text())}))
				data, err := os.ReadFile(path)
				require.NoError(t, err)
				assert.Equal(t, edit.want, string(data), "edit %d", i)
				text = next.Text()
			}
		})
	}
}

func TestMixedLineEndingsSurviveMultilineResetAndClose(t *testing.T) {
	h := newHarness(t, t.TempDir())
	path := filepath.Join(t.TempDir(), "mixed.txt")
	require.NoError(t, os.WriteFile(path, []byte("c\r\nb\na\rd\r\ne"), 0o644))
	doc := h.open(t, OpenRequest{Path: path})

	require.Equal(t, map[string]any{"ok": true}, h.Reset(doc.DocID, 1, "a\nb\nc\nd\ne", false))
	require.Equal(t, map[string]any{"ok": true}, h.close(CloseRequest{DocID: doc.DocID, Version: 1}))
	restored := h.open(t, OpenRequest{Path: path, SwapID: doc.SwapID})
	require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: restored.DocID}))
	data, err := os.ReadFile(path)
	require.NoError(t, err)
	assert.Equal(t, "a\rb\nc\r\nd\r\ne", string(data))
}

func TestSaveChecksTheFileAndTheText(t *testing.T) {
	h := newHarness(t, t.TempDir())
	path := filepath.Join(t.TempDir(), "note.txt")
	require.NoError(t, os.WriteFile(path, []byte("a\u00a0b"), 0o644))
	doc := h.open(t, OpenRequest{Path: path})
	h.edit(t, doc.DocID, 1, 3, 0, "!")

	assert.Equal(t, Fail(CodeDesync, ""), h.save(SaveRequest{DocID: doc.DocID, Version: 1, MD5: qtMD5("a\u00a0b!")}),
		"TextEdit reports a no-break space as a space")
	res := h.save(SaveRequest{DocID: doc.DocID, Version: 1, MD5: qtMD5("a b!")})
	require.IsType(t, SaveResult{}, res)
	data, err := os.ReadFile(path)
	require.NoError(t, err)
	assert.Equal(t, "a\u00a0b!", string(data), "the file keeps the no-break space")

	require.NoError(t, os.WriteFile(path, []byte("changed elsewhere"), 0o644))
	assert.Equal(t, Fail(CodeConflict, ""), h.save(SaveRequest{DocID: doc.DocID, Version: 1}))
	assert.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: doc.DocID, Version: 1, Force: true}))

	require.NoError(t, os.Remove(path))
	assert.Equal(t, Failure{Code: CodeConflict, Conflict: "deleted"}, h.save(SaveRequest{DocID: doc.DocID, Version: 1}))
	assert.NoFileExists(t, path)
	require.NoError(t, os.WriteFile(path, []byte("reappeared"), 0o600))
	recreate := SaveRequest{DocID: doc.DocID, Version: 1, Recreate: true}
	assert.Equal(t, Failure{Code: CodeConflict, Conflict: "modified"}, h.save(recreate))
	require.NoError(t, os.Remove(path))
	assert.IsType(t, SaveResult{}, h.save(recreate))

	other := filepath.Join(filepath.Dir(path), "other.txt")
	require.NoError(t, os.WriteFile(other, []byte("keep"), 0o644))
	assert.Equal(t, Fail(CodeExists, ""), h.save(SaveRequest{DocID: doc.DocID, Version: 1, Path: other}))
}

func TestOpenFailures(t *testing.T) {
	h := newHarness(t, t.TempDir())
	dir := t.TempDir()
	binary := filepath.Join(dir, "blob")
	require.NoError(t, os.WriteFile(binary, []byte("a\x00b"), 0o644))

	assert.Equal(t, CodeIsDir, h.Open(OpenRequest{Path: dir}).(Failure).Code)
	assert.Equal(t, CodeBinary, h.Open(OpenRequest{Path: binary}).(Failure).Code)
	assert.Equal(t, Fail(CodeNotFound, ""), h.Open(OpenRequest{SwapID: "0123456789abcdef"}))

	missing := h.open(t, OpenRequest{Path: filepath.Join(dir, "new.txt")})
	assert.Equal(t, "", missing.Text)
	assert.True(t, missing.Writable)
}

func TestSwapRecoversUnsavedEdits(t *testing.T) {
	swapDir := t.TempDir()
	path := filepath.Join(t.TempDir(), "note.txt")
	require.NoError(t, os.WriteFile(path, []byte("hello"), 0o644))

	first := newHarness(t, swapDir)
	doc := first.open(t, OpenRequest{Path: path})
	first.edit(t, doc.DocID, 1, 5, 0, " world")
	first.Shutdown()
	assert.FileExists(t, filepath.Join(swapDir, doc.SwapID+".txt"))

	second := newHarness(t, swapDir)
	restored := second.open(t, OpenRequest{Path: path, SwapID: doc.SwapID})
	assert.Equal(t, "hello world", restored.Text)
	assert.True(t, restored.Dirty)
	assert.True(t, restored.Recovered)
	assert.Empty(t, restored.Conflict)

	require.IsType(t, SaveResult{}, second.save(SaveRequest{DocID: restored.DocID}))
	assert.NoFileExists(t, filepath.Join(swapDir, doc.SwapID+".txt"))
	assert.NoFileExists(t, filepath.Join(swapDir, doc.SwapID+".json"))
}

func TestRecoverySkipsSwapsHeldByAnotherInstance(t *testing.T) {
	swapDir := t.TempDir()
	first := newHarness(t, swapDir)
	draft := first.open(t, OpenRequest{})
	first.edit(t, draft.DocID, 1, 0, 0, "draft text")
	first.SetTitle(draft.DocID, "Ideas")
	first.Flush()

	second := newHarness(t, swapDir)
	assert.Empty(t, second.Recovery())
	assert.Equal(t, Fail(CodeLocked, ""), second.Open(OpenRequest{SwapID: draft.SwapID}))

	require.Equal(t, map[string]any{"ok": true}, first.close(CloseRequest{DocID: draft.DocID}))
	assert.Empty(t, second.Recovery())
	require.Len(t, first.Recovery(), 1)

	first.Shutdown()
	items := second.Recovery()
	require.Len(t, items, 1)
	assert.Equal(t, "Ideas", items[0].Title)
	restored := second.open(t, OpenRequest{SwapID: draft.SwapID})
	assert.Equal(t, "draft text", restored.Text)
	assert.Equal(t, "Ideas", restored.Title)
}

// The window lists recovery while it reopens its tabs; that probe must not refuse our own reopen.
func TestReopeningADraftRacesTheRecoveryList(t *testing.T) {
	swapDir := t.TempDir()
	first := newHarness(t, swapDir)
	draft := first.open(t, OpenRequest{})
	first.edit(t, draft.DocID, 1, 0, 0, "draft text")
	first.Flush()
	first.Shutdown()

	for range 100 {
		h := newHarness(t, swapDir)
		var probing atomic.Bool
		probing.Store(true)
		started := make(chan struct{})
		var wg sync.WaitGroup
		wg.Go(func() {
			close(started)
			for probing.Load() {
				h.Recovery()
			}
		})
		<-started
		raw := h.Open(OpenRequest{SwapID: draft.SwapID})
		probing.Store(false)
		wg.Wait()
		require.IsType(t, OpenResult{}, raw, "%#v", raw)
		h.Shutdown()
	}
}

func TestWatchReportsOnlyForeignChanges(t *testing.T) {
	h := newHarness(t, t.TempDir())
	path := filepath.Join(t.TempDir(), "note.txt")
	require.NoError(t, os.WriteFile(path, []byte("hello"), 0o644))
	doc := h.open(t, OpenRequest{Path: path})
	require.True(t, doc.Watched)

	h.edit(t, doc.DocID, 1, 5, 0, "!")
	require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: doc.DocID, Version: 1}))
	h.notifier.emit(path)
	assert.Never(t, func() bool { return len(h.changes()) > 0 }, 300*time.Millisecond, 20*time.Millisecond)

	require.NoError(t, os.WriteFile(path, []byte("from elsewhere"), 0o644))
	h.notifier.emit(path)
	assert.Eventually(t, func() bool { return assert.ObjectsAreEqual([]string{"modified"}, h.changes()) }, time.Second, 10*time.Millisecond)

	require.NoError(t, os.Remove(path))
	h.notifier.emit(path)
	assert.Eventually(t, func() bool { return assert.ObjectsAreEqual([]string{"modified", "deleted"}, h.changes()) }, time.Second, 10*time.Millisecond)
}

func TestResetKeepsWhatTextEditCannotReport(t *testing.T) {
	h := newHarness(t, t.TempDir())
	path := filepath.Join(t.TempDir(), "note.txt")
	require.NoError(t, os.WriteFile(path, []byte("a\u00a0b\nc\u2028d\ne\u00a0"), 0o644))
	doc := h.open(t, OpenRequest{Path: path})

	h.Reset(doc.DocID, 1, "a b\nc\nd!\ne ", false)
	require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: doc.DocID, Version: 1, MD5: qtMD5("a b\nc\nd!\ne ")}))
	data, err := os.ReadFile(path)
	require.NoError(t, err)
	assert.Equal(t, "a\u00a0b\nc\u2028d!\ne\u00a0", string(data))
}

type fakeElevator struct {
	identity string
	replaced []string
	created  int
}

func (f *fakeElevator) Available() string { return "" }

func (f *fakeElevator) Read(string) ([]byte, string, error) { return []byte("secret"), f.identity, nil }

func (f *fakeElevator) Replace(_ string, _ []byte, identity string) (string, error) {
	f.replaced = append(f.replaced, identity)
	return "1:2:9:9", nil
}

func (f *fakeElevator) Create(string, []byte) (string, error) {
	f.created++
	return "1:2:0:1", nil
}

func TestElevatedSaveChecksTheIdentityTheHelperReported(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root can stat everything")
	}
	h := newHarness(t, t.TempDir())
	elevator := &fakeElevator{identity: "1:2:3:4"}
	h.SetElevator(elevator)
	locked := filepath.Join(t.TempDir(), "locked")
	require.NoError(t, os.Mkdir(locked, 0o700))
	path := filepath.Join(locked, "notes.txt")
	require.NoError(t, os.WriteFile(path, []byte("secret"), 0o600))
	require.NoError(t, os.Chmod(locked, 0))
	t.Cleanup(func() { os.Chmod(locked, 0o700) })

	doc := h.open(t, OpenRequest{Path: path, Elevated: true})
	assert.False(t, doc.Recoverable)
	require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: doc.DocID}))
	require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: doc.DocID}))
	assert.Equal(t, []string{"1:2:3:4", "1:2:9:9"}, elevator.replaced, "never the empty identity that skips the check")

	copyPath := filepath.Join(t.TempDir(), "copy.txt")
	res, ok := h.save(SaveRequest{DocID: doc.DocID, Path: copyPath}).(SaveResult)
	require.True(t, ok)
	assert.False(t, res.Elevated, "a copy in the user's directory is written as the user")
	assert.True(t, res.Recoverable)
	assert.Zero(t, elevator.created)
	data, err := os.ReadFile(copyPath)
	require.NoError(t, err)
	assert.Equal(t, "secret", string(data))
}

func TestCloseKeepsTheDocumentWhenItsSwapCannotBeWritten(t *testing.T) {
	swapDir := filepath.Join(t.TempDir(), "swap")
	require.NoError(t, os.Mkdir(swapDir, 0o700))
	h := newHarness(t, swapDir)
	draft := h.open(t, OpenRequest{})
	h.edit(t, draft.DocID, 1, 0, 0, "only copy")

	require.NoError(t, os.Remove(swapDir))
	require.NoError(t, os.WriteFile(swapDir, nil, 0o600))
	failure, failed := h.close(CloseRequest{DocID: draft.DocID, Version: 1}).(Failure)
	require.True(t, failed)
	assert.Equal(t, CodeIO, failure.Code)
	assert.Equal(t, []string{draft.DocID}, h.Flush())
	assert.Equal(t, []string{"swapFailed"}, h.eventTypes())

	require.NoError(t, os.Remove(swapDir))
	require.NoError(t, os.Mkdir(swapDir, 0o700))
	h.edit(t, draft.DocID, 2, 9, 0, "!")
	require.Equal(t, map[string]any{"ok": true}, h.close(CloseRequest{DocID: draft.DocID, Version: 2}))
	text, err := os.ReadFile(filepath.Join(swapDir, draft.SwapID+".txt"))
	require.NoError(t, err)
	assert.Equal(t, "only copy!", string(text))
}

func TestCloseRefusesAMirrorThatIsNotTheEditorsText(t *testing.T) {
	swapDir := t.TempDir()
	h := newHarness(t, swapDir)
	draft := h.open(t, OpenRequest{})
	h.edit(t, draft.DocID, 1, 0, 0, "first ")
	h.Edit(draft.DocID, 2, 99, 0, "second", 12, nil)

	sum := qtMD5("first second")
	assert.Equal(t, Fail(CodeDesync, ""), h.close(CloseRequest{DocID: draft.DocID, Version: 2, MD5: sum}))
	_, open := h.Get(draft.DocID)
	require.True(t, open)

	h.Reset(draft.DocID, 2, "first second", false)
	require.Equal(t, map[string]any{"ok": true}, h.close(CloseRequest{DocID: draft.DocID, Version: 2, MD5: sum}))
	text, err := os.ReadFile(filepath.Join(swapDir, draft.SwapID+".txt"))
	require.NoError(t, err)
	assert.Equal(t, "first second", string(text))
}

func TestCloseWaitsForTheEditsSentBeforeIt(t *testing.T) {
	swapDir := t.TempDir()
	h := newHarness(t, swapDir)
	draft := h.open(t, OpenRequest{})

	done := make(chan any, 1)
	go func() { done <- h.close(CloseRequest{DocID: draft.DocID, Version: 1}) }()
	time.Sleep(20 * time.Millisecond)
	h.Edit(draft.DocID, 1, 0, 0, "late", 4, nil)
	require.Equal(t, map[string]any{"ok": true}, <-done)
	text, err := os.ReadFile(filepath.Join(swapDir, draft.SwapID+".txt"))
	require.NoError(t, err)
	assert.Equal(t, "late", string(text))
}

func TestResetKeepsTheEditsMadeAfterIt(t *testing.T) {
	h := newHarness(t, t.TempDir())
	draft := h.open(t, OpenRequest{})
	h.edit(t, draft.DocID, 1, 0, 0, "ab")

	h.edit(t, draft.DocID, 2, 2, 0, "c")
	h.Reset(draft.DocID, 1, "ab", false)
	d, _ := h.Get(draft.DocID)
	d.Read(func(b *buffer.Buffer, version int64) {
		assert.Equal(t, "abc", b.Text())
		assert.Equal(t, int64(2), version)
	})

	h.Edit(draft.DocID, 3, 99, 0, "x", 4, nil)
	h.Edit(draft.DocID, 4, 4, 0, "e", 5, nil)
	h.Reset(draft.DocID, 3, "abcd", false)
	d.Read(func(b *buffer.Buffer, version int64) {
		assert.Equal(t, "abcde", b.Text())
		assert.Equal(t, int64(4), version)
	})
}

func TestMixedLineEndingsSurviveAClose(t *testing.T) {
	swapDir := t.TempDir()
	path := filepath.Join(t.TempDir(), "mixed.txt")
	require.NoError(t, os.WriteFile(path, []byte("a\r\nb\nc\r\nd\ne\r\nf"), 0o644))

	h := newHarness(t, swapDir)
	doc := h.open(t, OpenRequest{Path: path})
	h.edit(t, doc.DocID, 1, 0, 1, "A")
	h.edit(t, doc.DocID, 2, 10, 1, "F")
	require.Equal(t, map[string]any{"ok": true}, h.close(CloseRequest{DocID: doc.DocID, Version: 2}))

	restored := h.open(t, OpenRequest{Path: path, SwapID: doc.SwapID})
	require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: restored.DocID}))
	raw, err := os.ReadFile(path)
	require.NoError(t, err)
	assert.Equal(t, "A\r\nb\nc\r\nd\ne\r\nF", string(raw))
}

func TestSwapOpensWhenItsFileNoLongerDoes(t *testing.T) {
	swapDir := t.TempDir()
	path := filepath.Join(t.TempDir(), "note.txt")
	require.NoError(t, os.WriteFile(path, []byte("hello"), 0o644))

	h := newHarness(t, swapDir)
	doc := h.open(t, OpenRequest{Path: path})
	h.edit(t, doc.DocID, 1, 5, 0, " world")
	require.Equal(t, map[string]any{"ok": true}, h.close(CloseRequest{DocID: doc.DocID, Version: 1}))

	require.NoError(t, os.WriteFile(path, []byte("a\x00b"), 0o644))
	assert.Equal(t, CodeBinary, h.Open(OpenRequest{Path: path}).(Failure).Code)
	restored := h.open(t, OpenRequest{Path: path, SwapID: doc.SwapID})
	assert.Equal(t, "hello world", restored.Text)
	assert.Equal(t, "modified", restored.Conflict)
	assert.Equal(t, CodeConflict, h.save(SaveRequest{DocID: restored.DocID}).(Failure).Code)
}

func TestSwapOpensAtThePathItWasSavedTo(t *testing.T) {
	swapDir := t.TempDir()
	dir := t.TempDir()
	old, moved := filepath.Join(dir, "old.txt"), filepath.Join(dir, "moved.txt")
	require.NoError(t, os.WriteFile(old, []byte("old"), 0o644))

	h := newHarness(t, swapDir)
	doc := h.open(t, OpenRequest{Path: old})
	require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: doc.DocID, Path: moved}))
	h.edit(t, doc.DocID, 1, 3, 0, "er")
	require.Equal(t, map[string]any{"ok": true}, h.close(CloseRequest{DocID: doc.DocID, Version: 1}))

	restored := h.open(t, OpenRequest{Path: old, SwapID: doc.SwapID})
	assert.Equal(t, moved, restored.Path)
	assert.Equal(t, "older", restored.Text)
	assert.Empty(t, restored.Conflict)
}

func TestOpenTakesOverADocumentTheUILostTrackOf(t *testing.T) {
	h := newHarness(t, t.TempDir())
	draft := h.open(t, OpenRequest{})
	h.edit(t, draft.DocID, 1, 0, 0, "kept")

	again := h.open(t, OpenRequest{SwapID: draft.SwapID})
	assert.Equal(t, "kept", again.Text)
	_, open := h.Get(draft.DocID)
	assert.False(t, open)
}

func TestReloadKeepsTheTextOfAFileThatVanished(t *testing.T) {
	h := newHarness(t, t.TempDir())
	path := filepath.Join(t.TempDir(), "note.txt")
	require.NoError(t, os.WriteFile(path, []byte("hello"), 0o644))
	doc := h.open(t, OpenRequest{Path: path})

	require.NoError(t, os.Remove(path))
	assert.Equal(t, Fail(CodeNotFound, ""), h.Reload(doc.DocID, ""))
	d, _ := h.Get(doc.DocID)
	d.Read(func(b *buffer.Buffer, _ int64) { assert.Equal(t, "hello", b.Text()) })
}

func TestAResetTypedOverAReloadStaysAConflict(t *testing.T) {
	swapDir := t.TempDir()
	h := newHarness(t, swapDir)
	path := filepath.Join(t.TempDir(), "note.txt")
	require.NoError(t, os.WriteFile(path, []byte("hello"), 0o644))
	doc := h.open(t, OpenRequest{Path: path})

	h.Reset(doc.DocID, 1, "mine", true)
	assert.Equal(t, CodeConflict, h.save(SaveRequest{DocID: doc.DocID, Version: 1}).(Failure).Code)
	require.Equal(t, map[string]any{"ok": true}, h.close(CloseRequest{DocID: doc.DocID, Version: 1}))
	assert.Equal(t, "modified", h.open(t, OpenRequest{Path: path, SwapID: doc.SwapID}).Conflict)
}

func TestAnEncodingThatCannotWriteTheFileBackIsNotSavedIn(t *testing.T) {
	h := newHarness(t, t.TempDir())
	path := filepath.Join(t.TempDir(), "sjis.txt")
	// 0x8790 decodes to U+2252, which Shift_JIS writes back as 0x81E0.
	raw := []byte{0x87, 0x90, '\n'}
	require.NoError(t, os.WriteFile(path, raw, 0o644))

	doc := h.open(t, OpenRequest{Path: path, Encoding: "shift_jis"})
	require.True(t, doc.ReadOnly)
	assert.Equal(t, CodeUnencodable, h.save(SaveRequest{DocID: doc.DocID}).(Failure).Code)
	onDisk, err := os.ReadFile(path)
	require.NoError(t, err)
	assert.Equal(t, raw, onDisk)

	require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: doc.DocID, Encoding: "utf-8"}))
	onDisk, err = os.ReadFile(path)
	require.NoError(t, err)
	assert.Equal(t, "≒\n", string(onDisk))
}

func TestOpenAndReloadReportIndentHints(t *testing.T) {
	h := newHarness(t, t.TempDir())
	dir := t.TempDir()
	require.NoError(t, os.WriteFile(filepath.Join(dir, ".editorconfig"), []byte("root = true\n[*]\nindent_style = space\nindent_size = 2\n"), 0o644))
	path := filepath.Join(dir, "main.c")
	require.NoError(t, os.WriteFile(path, []byte("int x;\n"), 0o644))

	doc := h.open(t, OpenRequest{Path: path})
	assert.Equal(t, "space", doc.IndentStyle)
	assert.Equal(t, 2, doc.IndentWidth)

	require.NoError(t, os.WriteFile(path, []byte("int x;\n/* vim: set noet ts=8: */\n"), 0o644))
	reloaded := h.Reload(doc.DocID, "").(OpenResult)
	assert.Equal(t, "tab", reloaded.IndentStyle)
	assert.Equal(t, 8, reloaded.IndentWidth)
}

func TestSameSizeRewriteWithRestoredTimestampConflicts(t *testing.T) {
	h := newHarness(t, t.TempDir())
	path := filepath.Join(t.TempDir(), "note.txt")
	require.NoError(t, os.WriteFile(path, []byte("mine"), 0o600))
	info, err := os.Stat(path)
	require.NoError(t, err)
	doc := h.open(t, OpenRequest{Path: path})
	h.edit(t, doc.DocID, 1, 4, 0, "!")
	require.NoError(t, os.WriteFile(path, []byte("them"), 0o600))
	require.NoError(t, os.Chtimes(path, info.ModTime(), info.ModTime()))
	d, _ := h.Get(doc.DocID)
	h.checkDisk(d)
	assert.Equal(t, []string{"modified"}, h.changes())
	require.Equal(t, map[string]any{"ok": true}, h.close(CloseRequest{DocID: doc.DocID, Version: 1}))
	restored := h.open(t, OpenRequest{SwapID: doc.SwapID})
	assert.Equal(t, "modified", restored.Conflict)
	assert.Equal(t, "mine!", restored.Text)
	assert.Equal(t, Fail(CodeConflict, ""), h.save(SaveRequest{DocID: restored.DocID}))
	raw, err := os.ReadFile(path)
	require.NoError(t, err)
	assert.Equal(t, "them", string(raw))
}

func TestKeptClosePreservesCleanFileChangedBeforeWatchEvent(t *testing.T) {
	for _, kind := range []string{"deleted", "modified"} {
		t.Run(kind, func(t *testing.T) {
			h := newHarness(t, t.TempDir())
			path := filepath.Join(t.TempDir(), "note.txt")
			require.NoError(t, os.WriteFile(path, []byte("original"), 0o600))
			doc := h.open(t, OpenRequest{Path: path})
			require.NoError(t, os.Remove(path))
			if kind == "modified" {
				require.NoError(t, os.WriteFile(path, []byte("other"), 0o600))
			}
			require.Equal(t, map[string]any{"ok": true}, h.close(CloseRequest{DocID: doc.DocID}))
			restored := h.open(t, OpenRequest{Path: path, SwapID: doc.SwapID})
			assert.Equal(t, "original", restored.Text)
			assert.Equal(t, kind, restored.Conflict)
			assert.True(t, restored.Dirty)
		})
	}
}

func TestDraftCheckpointsWhileTypingAndAfterDeletion(t *testing.T) {
	dir := t.TempDir()
	h := newHarness(t, dir)
	doc := h.open(t, OpenRequest{})
	path := filepath.Join(dir, doc.SwapID+".txt")
	h.edit(t, doc.DocID, 1, 0, 0, "abc")
	version := int64(1)
	require.Eventually(t, func() bool {
		version++
		h.Edit(doc.DocID, version, 0, 1, string('a'+rune(version)), 3, nil)
		raw, err := os.ReadFile(path)
		return err == nil && len(raw) == 3 && string(raw[1:]) == "bc"
	}, 3*time.Second, 100*time.Millisecond)
	h.edit(t, doc.DocID, version+1, 0, 3, "")
	require.Eventually(t, func() bool {
		raw, err := os.ReadFile(path)
		return err == nil && len(raw) == 0
	}, 3*time.Second, 20*time.Millisecond)
}

func TestInvalidDeltaCannotReplaceLastGoodDraft(t *testing.T) {
	dir := t.TempDir()
	h := newHarness(t, dir)
	doc := h.open(t, OpenRequest{})
	h.edit(t, doc.DocID, 1, 0, 0, "keep")
	h.Edit(doc.DocID, 2, 0, 4, "", 7, nil)
	h.Flush()
	raw, err := os.ReadFile(filepath.Join(dir, doc.SwapID+".txt"))
	require.NoError(t, err)
	assert.Equal(t, "keep", string(raw))
}

func TestInterruptedFirstSwapIsRecoverableWithoutSidecar(t *testing.T) {
	dir := t.TempDir()
	h := newHarness(t, dir)
	require.NoError(t, os.WriteFile(filepath.Join(dir, "draft.txt"), []byte("last edit"), 0o600))
	items := h.Recovery()
	require.Len(t, items, 1)
	doc := h.open(t, OpenRequest{SwapID: items[0].SwapID})
	assert.Equal(t, "last edit", doc.Text)
	assert.True(t, doc.Dirty)
	assert.Empty(t, doc.Path)
}

func TestAFileAnotherWindowIsSavingIsNotWrittenOver(t *testing.T) {
	dir := t.TempDir()
	files := t.TempDir()
	path, copyFrom := filepath.Join(files, "shared"), filepath.Join(files, "other")
	require.NoError(t, os.WriteFile(path, []byte("old"), 0o600))
	require.NoError(t, os.WriteFile(copyFrom, []byte("old"), 0o600))
	h := newHarness(t, dir)
	doc := h.open(t, OpenRequest{Path: path})
	h.edit(t, doc.DocID, 1, 0, 3, "one")
	source := h.open(t, OpenRequest{Path: copyFrom})
	h.edit(t, source.DocID, 1, 0, 3, "two")

	other, err := swap.Dir(dir).Lock(saveLockID(path))
	require.NoError(t, err)
	fail, failed := h.save(SaveRequest{DocID: doc.DocID, Version: 1}).(Failure)
	require.True(t, failed, "saved while the other window held the file")
	assert.Equal(t, CodeConflict, fail.Code)
	fail, failed = h.save(SaveRequest{DocID: source.DocID, Version: 1, Path: path, Overwrite: true}).(Failure)
	require.True(t, failed, "Save As wrote over the file the other window held")
	assert.Equal(t, CodeLocked, fail.Code)
	written, err := os.ReadFile(path)
	require.NoError(t, err)
	assert.Equal(t, "old", string(written))
	other.Release()
	require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: doc.DocID, Version: 1}))
}

func TestHardLinksToOneFileShareTheSaveLock(t *testing.T) {
	dir := t.TempDir()
	files := t.TempDir()
	path, link := filepath.Join(files, "shared"), filepath.Join(files, "link")
	require.NoError(t, os.WriteFile(path, []byte("old"), 0o600))
	require.NoError(t, os.Link(path, link))
	h := newHarness(t, dir)
	doc := h.open(t, OpenRequest{Path: link})
	h.edit(t, doc.DocID, 1, 0, 3, "new")

	other, err := swap.Dir(dir).Lock(saveLockID(path))
	require.NoError(t, err)
	fail, failed := h.save(SaveRequest{DocID: doc.DocID, Version: 1}).(Failure)
	require.True(t, failed, "saved through the link while the other window held the file")
	assert.Equal(t, CodeConflict, fail.Code)
	other.Release()
	require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: doc.DocID, Version: 1}))
}

func TestADraftThatOutgrewTheOpenLimitIsStillRestored(t *testing.T) {
	dir := t.TempDir()
	text := bytes.Repeat([]byte("x"), MaxOpenBytes+1)
	require.NoError(t, os.WriteFile(filepath.Join(dir, "big.txt"), text, 0o600))
	h := newHarness(t, dir)
	fail, failed := h.Open(OpenRequest{SwapID: "big"}).(Failure)
	require.True(t, failed)
	assert.Equal(t, CodeConfirmLarge, fail.Code)
	doc := h.open(t, OpenRequest{SwapID: "big", Force: true})
	assert.Len(t, doc.Text, len(text))
	assert.True(t, doc.Dirty)
}

func TestASessionTabOpensWhenTheSwapDirCannotTakeItsLock(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root ignores directory modes")
	}
	dir := t.TempDir()
	h := newHarness(t, dir)
	path := filepath.Join(t.TempDir(), "note.txt")
	require.NoError(t, os.WriteFile(path, []byte("hello"), 0o644))
	require.NoError(t, os.Chmod(dir, 0o500))
	t.Cleanup(func() { os.Chmod(dir, 0o700) })
	doc := h.open(t, OpenRequest{Path: path, SwapID: "tab"})
	assert.Equal(t, "hello", doc.Text)
	assert.False(t, doc.Dirty)
}

func TestASessionTabOpensWhenTheSwapDirCannotBeMade(t *testing.T) {
	state := filepath.Join(t.TempDir(), "state")
	t.Setenv("XDG_STATE_HOME", state)
	require.NoError(t, os.MkdirAll(filepath.Join(state, "dux", "edit"), 0o755))
	require.NoError(t, os.WriteFile(filepath.Join(state, "dux", "edit", "swap"), nil, 0o600))
	h := newHarness(t, "")
	path := filepath.Join(t.TempDir(), "note.txt")
	require.NoError(t, os.WriteFile(path, []byte("hello"), 0o644))
	doc := h.open(t, OpenRequest{Path: path, SwapID: "tab"})
	assert.Equal(t, "hello", doc.Text)
	assert.False(t, doc.Dirty)
}

func TestASaveStillWritesWhenTheSwapDirCannotTakeItsLock(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root ignores directory modes")
	}
	dir := t.TempDir()
	h := newHarness(t, dir)
	path := filepath.Join(t.TempDir(), "note.txt")
	require.NoError(t, os.WriteFile(path, []byte("old"), 0o644))
	doc := h.open(t, OpenRequest{Path: path})
	h.edit(t, doc.DocID, 1, 0, 3, "new")
	require.NoError(t, os.Chmod(dir, 0o500))
	t.Cleanup(func() { os.Chmod(dir, 0o700) })
	require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: doc.DocID, Version: 1}))
	written, err := os.ReadFile(path)
	require.NoError(t, err)
	assert.Equal(t, "new", string(written))
}

func TestAHardLinkedFileStillSavesWhenTheSwapDirCannotTakeItsCopy(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root ignores directory modes")
	}
	dir := t.TempDir()
	h := newHarness(t, dir)
	files := t.TempDir()
	path, link := filepath.Join(files, "note.txt"), filepath.Join(files, "link.txt")
	require.NoError(t, os.WriteFile(path, []byte("old"), 0o644))
	require.NoError(t, os.Link(path, link))
	doc := h.open(t, OpenRequest{Path: path})
	h.edit(t, doc.DocID, 1, 0, 3, "new")
	require.NoError(t, os.Chmod(dir, 0o500))
	t.Cleanup(func() { os.Chmod(dir, 0o700) })
	require.IsType(t, SaveResult{}, h.save(SaveRequest{DocID: doc.DocID, Version: 1}))
	for _, name := range []string{path, link} {
		written, err := os.ReadFile(name)
		require.NoError(t, err)
		assert.Equal(t, "new", string(written), "a write in place reaches every link")
	}
}
