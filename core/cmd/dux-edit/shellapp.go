package main

import (
	"context"
	"sync/atomic"
	"time"

	"github.com/duxlabs-dev/dux-edit/core/internal/backend"
	"github.com/duxlabs-dev/dux-edit/core/internal/paths"
	"github.com/duxlabs-dev/dux-edit/core/internal/qtruntimeembed"
	"github.com/duxlabs-dev/dux-edit/core/internal/shellembed"
	"github.com/duxlabs-dev/dux-go/shellapp"
)

const (
	appID     = "dux-edit"
	envPrefix = "DUX_EDIT"
	desktopID = "dev.duxlabs.edit"
)

var shellApp = shellapp.New(shellapp.Config{
	ID:         appID,
	EnvPrefix:  envPrefix,
	QSAppID:    desktopID,
	Version:    Version,
	Embedded:   shellembed.UI,
	QtRuntime:  qtruntimeembed.Locator,
	Boot:       bootBackend,
	ExtraEnv:   func(string) []string { return append(paths.UIEnv(envPrefix), takeIgnoreSession()...) },
	ShowMethod: "ui.show",
	OnUIExit:   flushSwaps,
})

var running atomic.Pointer[backend.Backend]

func bootBackend(ctx context.Context) (shellapp.Backend, error) {
	b, err := backend.Start(ctx, appID, Version)
	if err != nil {
		return nil, err
	}
	running.Store(b)
	return b, nil
}

// dux-go leaves through os.Exit when the UI dies, so the deferred Close never runs and the swaps go out here.
func flushSwaps(int, time.Duration, string) {
	if b := running.Load(); b != nil {
		b.FlushSwaps()
	}
}
