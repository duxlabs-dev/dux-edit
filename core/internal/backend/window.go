package backend

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"os"
	"strconv"
	"strings"

	"github.com/duxlabs-dev/dux-edit/core/internal/scratchpad"
	"github.com/duxlabs-dev/dux-go/shellapp"
)

func (b *Backend) windowScratchpadSupported(context.Context, map[string]any) any {
	supported := scratchpad.Detect(scratchpad.System()).Kind != scratchpad.None
	return map[string]any{"ok": true, "supported": supported}
}

func (b *Backend) windowScratchpad(ctx context.Context, _ map[string]any) any {
	err := scratchpad.Move(ctx, scratchpad.Detect(scratchpad.System()), b.uiPID())
	switch {
	case err == nil:
		return ok()
	case errors.Is(err, scratchpad.ErrUnsupported):
		return fail("UNSUPPORTED", "")
	}
	return fail("FAILED", err.Error())
}

// The UI child owns our window. dux-go lists the children of every
// instance, so keep the one this process supervises.
func (b *Backend) uiPID() int {
	self := os.Getpid()
	for _, pid := range shellapp.New(shellapp.Config{ID: b.appID}).PIDs() {
		if parentPID(pid) == self {
			return pid
		}
	}
	return 0
}

func parentPID(pid int) int {
	data, err := os.ReadFile(fmt.Sprintf("/proc/%d/stat", pid))
	if err != nil {
		return 0
	}
	// comm may hold spaces and parentheses; state and ppid follow the last ')'.
	end := bytes.LastIndexByte(data, ')')
	if end < 0 {
		return 0
	}
	fields := strings.Fields(string(data[end+1:]))
	if len(fields) < 2 {
		return 0
	}
	ppid, _ := strconv.Atoi(fields[1])
	return ppid
}
