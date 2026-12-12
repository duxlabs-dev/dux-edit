package main

import (
	"fmt"

	"github.com/spf13/cobra"
)

var rootCmd = &cobra.Command{
	Use:   appID + " [file...]",
	Short: "Text and document editor",
	Long: `Without arguments ` + appID + ` opens a window, reusing the main window if it is hidden.
Files open as tabs in the running app.

Each file can open at a line and column: ` + appID + ` a:LINE[:COL] b:LINE[:COL].
+LINE[:COL] and --line/--column apply to the first file. A file whose name really ends in :LINE is opened as named.

A file named like a command (run, kill, ipc, qs, version, import-dms-notes, ...) needs a path: ` + appID + ` ./run`,
	Args:          cobra.ArbitraryArgs,
	SilenceErrors: true,
	SilenceUsage:  true,
	// Persistent so it also guards run and restart, whose PreRunE belongs to dux-go.
	PersistentPreRunE: preRun,
	PreRunE:           shellApp.ResolveConfig,
	RunE: func(_ *cobra.Command, args []string) error {
		return openFiles(args)
	},
}

var versionCmd = &cobra.Command{
	Use:   "version",
	Short: "Show version information",
	Run: func(*cobra.Command, []string) {
		fmt.Printf("%s %s (commit %s, built %s)\n", appID, Version, Commit, BuildTime)
	},
}

const (
	ignoreSessionFlag  = "ignore-session"
	ignoreSessionUsage = "Start without restoring the last session's tabs; their unsaved changes stay recoverable"
)

func init() {
	rootCmd.PersistentFlags().StringVarP(shellApp.CustomConfigVar(), "config", "c", "", "Path to a UI config dir (containing shell.qml) to use instead of the embedded UI (env: "+envPrefix+"_SHELL_DIR)")
	rootCmd.Flags().IntVarP(&openFlags.line, "line", "l", 0, "Line to jump to in the first file")
	rootCmd.Flags().IntVar(&openFlags.column, "column", 0, "Column to jump to in the first file")
	rootCmd.Flags().BoolVarP(&openFlags.simple, "simple", "s", false, "Open in Simple mode")
	rootCmd.Flags().BoolVarP(&openFlags.newInstance, "new-instance", "n", false, "Start a separate app instead of opening tabs in the running one")
	rootCmd.Flags().BoolVar(&openFlags.newInstance, "new-window", false, "Open a separate window (alias for --new-instance)")
	rootCmd.Flags().BoolVar(&openFlags.ignoreSession, ignoreSessionFlag, false, ignoreSessionUsage)

	rootCmd.AddCommand(versionCmd)
	rootCmd.AddCommand(ipcCmd)
	rootCmd.AddCommand(importDMSCmd)
	for _, cmd := range shellApp.Commands() {
		if cmd.Name() == "run" {
			cmd.Flags().BoolVar(&openFlags.ignoreSession, ignoreSessionFlag, false, ignoreSessionUsage)
		}
		rootCmd.AddCommand(cmd)
	}
}
