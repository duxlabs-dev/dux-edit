package document

import (
	"errors"
	"os"
	"time"

	"github.com/duxlabs-dev/dux-edit/core/internal/paths"
	"github.com/duxlabs-dev/dux-edit/core/internal/swap"
	"github.com/duxlabs-dev/dux-edit/core/internal/textcodec"
	"github.com/duxlabs-dev/dux-go/log"
)

type restoredSwap struct {
	text string
	side swap.Sidecar
	lock *swap.Lock
}

// restoreSwap returns nil without a failure when the swap does not exist. The lock comes first, so a
// document that is still writing this swap on its way out is seen as LOCKED, never as a missing swap.
func (s *Store) restoreSwap(id string) (*restoredSwap, *Failure) {
	dir, err := s.swaps()
	switch {
	case err != nil && !swapLeftBehind(id):
		// Without a usable swap dir there is no swap; the document still opens from disk.
		return nil, nil
	case err != nil:
		return nil, &Failure{Code: CodeIO, Message: err.Error()}
	}
	lock := s.takeParked(id)
	if lock == nil {
		lock, err = s.lockSwap(dir, id)
	}
	switch {
	case errors.Is(err, swap.ErrLocked):
		return nil, &Failure{Code: CodeLocked}
	case err != nil && !dir.Exists(id):
		// A full or read-only state dir cannot take the lock, and there is no swap to protect.
		return nil, nil
	case err != nil:
		return nil, &Failure{Code: CodeIO, Message: err.Error()}
	case !dir.Exists(id):
		lock.Release()
		return nil, nil
	}
	text, side, err := dir.Read(id)
	if err != nil {
		lock.Release()
		return nil, &Failure{Code: CodeIO, Message: err.Error()}
	}
	return &restoredSwap{text: text, side: side, lock: lock}, nil
}

// swapLeftBehind reports a swap in a dir that could not be made ready.
func swapLeftBehind(id string) bool {
	dir, _ := paths.SwapDir()
	info, err := os.Stat(dir)
	return err == nil && info.IsDir() && swap.Dir(dir).Exists(id)
}

func (s *Store) lockSwap(dir swap.Dir, id string) (*swap.Lock, error) {
	s.swapLockMu.Lock()
	defer s.swapLockMu.Unlock()
	return dir.Lock(id)
}

// swapFree probes the lock; the release unlinks it, so it stays under swapLockMu too.
func (s *Store) swapFree(dir swap.Dir, id string) bool {
	s.swapLockMu.Lock()
	defer s.swapLockMu.Unlock()
	lock, err := dir.Lock(id)
	if err != nil {
		return false
	}
	lock.Release()
	return true
}

func (s *Store) takeParked(id string) *swap.Lock {
	s.mu.Lock()
	defer s.mu.Unlock()
	lock := s.parked[id]
	delete(s.parked, id)
	return lock
}

// parkLocked keeps the lock of a closing document whose swap stays behind. The caller holds d.swapMu.
func (s *Store) parkLocked(d *Doc) {
	lock := d.lock
	d.lock = nil
	if lock == nil {
		return
	}
	dir, err := s.swaps()
	if err != nil || !dir.Exists(d.swapID) {
		lock.Release()
		return
	}
	s.mu.Lock()
	s.parked[d.swapID] = lock
	s.mu.Unlock()
}

func (r *restoredSwap) release() {
	if r != nil {
		r.lock.Release()
	}
}

// apply hands the swap to d, which already holds what is on disk now, and returns the conflict kind.
func (r *restoredSwap) apply(d *Doc, useEncoding bool) string {
	d.lock = r.lock
	d.dirty = true
	if d.path == "" {
		d.title = r.side.Title
	}
	if useEncoding {
		if enc, err := textcodec.Canonical(r.side.Encoding); err == nil {
			d.info.Encoding = enc
			d.info.BOM = r.side.BOM && textcodec.HasBOM(enc)
		}
	}
	if eol, ok := textcodec.ParseEOL(r.side.EOL); ok && !d.info.Mixed {
		d.info.EOL = eol
	}
	onDisk := d.identity
	d.identity = r.side.Identity
	// Older swaps contain just the stat identity.
	if onDisk != "" && d.identity == statPart(onDisk) {
		d.identity = onDisk
	}
	switch {
	case d.path == "" || onDisk == d.identity:
		return ""
	case onDisk == "":
		return "deleted"
	}
	return "modified"
}

func (d *Doc) stopSwapLocked() {
	if d.swapTimer != nil {
		d.swapTimer.Stop()
		d.swapTimer = nil
	}
}

func (s *Store) FlushDoc(d *Doc) error {
	d.swapMu.Lock()
	defer d.swapMu.Unlock()
	if d.released {
		return nil
	}
	return s.writeSwapLocked(d)
}

// writeSwapLocked writes the swap when it is behind the mirror; the caller holds d.swapMu.
func (s *Store) writeSwapLocked(d *Doc) error {
	d.mu.Lock()
	d.stopSwapLocked()
	if !d.swapStale || d.readElevated {
		d.mu.Unlock()
		return nil
	}
	d.swapStale = false
	d.mu.Unlock()

	d.mu.RLock()
	text := d.buf.Text()
	side := swap.Sidecar{
		Path:     d.path,
		Title:    d.title,
		Encoding: d.info.Encoding,
		BOM:      d.info.BOM,
		EOL:      d.info.EOL.String(),
		Identity: d.identity,
		Ends:     encodeEnds(d.ends),
		SavedAt:  time.Now().UnixMilli(),
	}
	d.mu.RUnlock()

	err := s.storeSwap(d, text, side)
	d.mu.Lock()
	reported := d.swapFailed
	d.swapFailed = err != nil
	if err != nil {
		d.swapStale = true
	}
	d.mu.Unlock()
	if err == nil {
		return nil
	}
	log.Warnf("swap %s: %v", d.swapID, err)
	if !reported {
		s.publish("docs", map[string]any{"type": "swapFailed", "docId": d.ID, "message": err.Error()})
	}
	return err
}

func encodeEnds(ends []textcodec.EOL) string {
	if ends == nil {
		return ""
	}
	out := make([]byte, len(ends))
	for i, end := range ends {
		out[i] = '0' + byte(end)
	}
	return string(out)
}

func decodeEnds(encoded string, lines int) ([]textcodec.EOL, bool) {
	if encoded == "" || len(encoded) != lines-1 {
		return nil, false
	}
	ends := make([]textcodec.EOL, len(encoded))
	for i := range len(encoded) {
		end := textcodec.EOL(encoded[i] - '0')
		if end > textcodec.CR {
			return nil, false
		}
		ends[i] = end
	}
	return ends, true
}

func (s *Store) storeSwap(d *Doc, text string, side swap.Sidecar) error {
	dir, err := s.swaps()
	if err != nil {
		return err
	}
	if d.lock == nil {
		lock, err := s.lockSwap(dir, d.swapID)
		if err != nil {
			return err
		}
		d.lock = lock
	}
	return dir.Write(d.swapID, text, side)
}

// removeSwapLocked deletes the swap and its lock. The caller holds d.swapMu.
func (s *Store) removeSwapLocked(d *Doc) {
	if d.lock == nil {
		return
	}
	if dir, err := s.swaps(); err == nil {
		dir.Remove(d.swapID)
	}
	d.lock.Release()
	d.lock = nil
}

func (s *Store) Flush() []string {
	s.mu.Lock()
	docs := make([]*Doc, 0, len(s.docs))
	for _, d := range s.docs {
		docs = append(docs, d)
	}
	s.mu.Unlock()
	var failed []string
	for _, d := range docs {
		if s.FlushDoc(d) != nil {
			failed = append(failed, d.ID)
		}
	}
	return failed
}

// Recovery lists swaps that no open document and no other instance holds.
func (s *Store) Recovery() []RecoveryItem {
	dir, err := s.swaps()
	if err != nil {
		return nil
	}
	entries, err := dir.List()
	if err != nil {
		return nil
	}
	open, parked := s.heldSwaps()
	var items []RecoveryItem
	for _, e := range entries {
		if open[e.ID] {
			continue
		}
		if !parked[e.ID] && !s.swapFree(dir, e.ID) {
			continue
		}
		items = append(items, RecoveryItem{SwapID: e.ID, Path: e.Path, Title: e.Title, SavedAt: e.SavedAt, Size: e.Size})
	}
	return items
}

func (s *Store) heldSwaps() (open, parked map[string]bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	open = make(map[string]bool, len(s.docs))
	for _, d := range s.docs {
		open[d.swapID] = true
	}
	parked = make(map[string]bool, len(s.parked))
	for id := range s.parked {
		parked[id] = true
	}
	return open, parked
}

func (s *Store) DiscardRecovery(swapID string) any {
	if !swap.ValidID(swapID) {
		return Fail(CodeNotFound, "")
	}
	if open, _ := s.heldSwaps(); open[swapID] {
		return Fail(CodeLocked, "")
	}
	dir, err := s.swaps()
	if err != nil {
		return Fail(CodeIO, err.Error())
	}
	lock := s.takeParked(swapID)
	if lock == nil {
		lock, err = s.lockSwap(dir, swapID)
	}
	switch {
	case errors.Is(err, swap.ErrLocked):
		return Fail(CodeLocked, "")
	case errors.Is(err, os.ErrNotExist):
		return map[string]any{"ok": true}
	case err != nil:
		return Fail(CodeIO, err.Error())
	}
	dir.Remove(swapID)
	lock.Release()
	return map[string]any{"ok": true}
}
