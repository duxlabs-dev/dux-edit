package backend

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestUIPIDIsTheChildWeSupervise(t *testing.T) {
	runtime := t.TempDir()
	t.Setenv("XDG_RUNTIME_DIR", runtime)
	t.Setenv("FLATPAK_ID", "")

	child := exec.Command("sleep", "30")
	require.NoError(t, child.Start())
	t.Cleanup(func() { _ = child.Process.Kill(); _ = child.Wait() })

	// Another instance's live UI, whose parent is not us, listed first.
	other := os.Getpid()
	write := func(parent, ui int) {
		path := filepath.Join(runtime, fmt.Sprintf("dux-edit-%d.pid", parent))
		require.NoError(t, os.WriteFile(path, []byte(strconv.Itoa(ui)), 0o644))
	}
	write(1, other)
	write(os.Getpid(), child.Process.Pid)

	assert.Equal(t, child.Process.Pid, (&Backend{appID: "dux-edit"}).uiPID())
}
