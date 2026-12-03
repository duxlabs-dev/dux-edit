package highlight

import (
	"path"
	"path/filepath"
	"strings"

	"github.com/alecthomas/chroma/v2"
	"github.com/alecthomas/chroma/v2/lexers"
)

const (
	SourceOverride = "override"
	SourceFilename = "filename"
	SourceShebang  = "shebang"
	SourceMIME     = "mime"
	SourceContent  = "content"
	SourceNone     = "none"
)

// headBytes is how much of a document detection reads.
const headBytes = 1024

// minAnalyseScore keeps weak hints such as "package " in a note from turning prose into Go.
const minAnalyseScore = 0.1

// GDScript3's analyser matches plain words such as "download" and "tool"; .gd files still match by name.
var proseProneAnalysers = map[string]bool{"GDScript3": true}

// shellCommands start lines in a note of commands. Words that open English sentences (make, go, cat) are left out.
var shellCommands = map[string]bool{
	"git": true, "cd": true, "sudo": true, "ls": true, "mkdir": true, "rm": true, "cp": true, "mv": true,
	"chmod": true, "chown": true, "ln": true, "curl": true, "wget": true, "ssh": true, "scp": true, "rsync": true,
	"tar": true, "grep": true, "sed": true, "awk": true, "echo": true, "export": true,
	"docker": true, "podman": true, "kubectl": true, "npm": true, "npx": true, "pnpm": true, "yarn": true,
	"cargo": true, "pip": true, "pip3": true, "python3": true, "systemctl": true, "journalctl": true,
	"dnf": true, "apt": true, "apt-get": true, "pacman": true, "yay": true, "paru": true, "flatpak": true, "brew": true,
}

var interpreters = map[string]string{
	"node": "javascript", "nodejs": "javascript", "deno": "javascript", "bun": "javascript",
	"ts-node": "typescript", "tsx": "typescript",
	"sh": "bash", "dash": "bash", "ash": "bash", "ksh": "bash", "mksh": "bash", "busybox": "bash",
	"pwsh": "powershell", "tclsh": "tcl", "wish": "tcl", "rscript": "r",
	"runghc": "haskell", "runhaskell": "haskell", "escript": "erlang", "guile": "scheme",
	"sbcl": "common lisp", "osascript": "applescript", "gawk": "awk", "mawk": "awk", "nawk": "awk",
}

// detect picks a lexer for a document without an override.
func detect(filePath, head string) (chroma.Lexer, string) {
	if filePath != "" {
		if l := Match(filepath.Base(filePath)); l != nil {
			return l, SourceFilename
		}
	}
	if l := shebangLexer(head); l != nil {
		return l, SourceShebang
	}
	if mime := sniffMIME(head); mime != "" {
		if l := lexers.MatchMimeType(mime); l != nil {
			return l, SourceMIME
		}
	}
	if looksLikeCommands(head) {
		return lexers.Get("bash"), SourceContent
	}
	if l := analyse(head); l != nil {
		return l, SourceContent
	}
	return lexers.Get("plaintext"), SourceNone
}

func shebangLexer(head string) chroma.Lexer {
	line, _, _ := strings.Cut(head, "\n")
	rest, ok := strings.CutPrefix(line, "#!")
	if !ok {
		return nil
	}
	fields := strings.Fields(rest)
	if len(fields) == 0 {
		return nil
	}
	interp := path.Base(fields[0])
	if interp == "env" {
		interp = envCommand(fields[1:])
	}
	name := strings.ToLower(strings.TrimRight(interp, "0123456789."))
	if name == "" {
		return nil
	}
	if mapped, ok := interpreters[name]; ok {
		name = mapped
	}
	return Lexer(name)
}

// envCommand finds the program in `env [-S] [-i] [NAME=value...] program`.
func envCommand(args []string) string {
	for _, arg := range args {
		switch {
		case arg == "-S" || arg == "--split-string" || arg == "--":
		case strings.HasPrefix(arg, "-S"):
			return path.Base(arg[2:])
		case strings.HasPrefix(arg, "-"), strings.Contains(arg, "="):
		default:
			return path.Base(arg)
		}
	}
	return ""
}

// sniffMIME recognizes the few formats whose first bytes say what they are.
func sniffMIME(head string) string {
	t := strings.TrimLeft(head, " \t\r\n\ufeff")
	lower := strings.ToLower(t[:min(len(t), 16)])
	switch {
	case strings.HasPrefix(lower, "<?xml"):
		return "application/xml"
	case strings.HasPrefix(lower, "<!doctype html"), strings.HasPrefix(lower, "<html"):
		return "text/html"
	case strings.HasPrefix(lower, "<svg"):
		return "image/svg+xml"
	case looksLikeJSON(t):
		return "application/json"
	}
	return ""
}

// looksLikeCommands wants at least two command lines and no more prose lines than command lines.
// Comments and a leading "$ " prompt are allowed.
func looksLikeCommands(head string) bool {
	commands, other := 0, 0
	for line := range strings.Lines(head) {
		line = strings.TrimSpace(line)
		line = strings.TrimPrefix(line, "$ ")
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		word, _, _ := strings.Cut(line, " ")
		if shellCommands[word] || strings.HasPrefix(word, "./") {
			commands++
			continue
		}
		other++
	}
	return commands >= 2 && commands >= other
}

func looksLikeJSON(t string) bool {
	if t == "" || (t[0] != '{' && t[0] != '[') {
		return false
	}
	next := strings.TrimLeft(t[1:], " \t\r\n")
	if next == "" {
		return false
	}
	if t[0] == '{' {
		return next[0] == '"' || next[0] == '}'
	}
	return next[0] == '{' || next[0] == '"' || next[0] == ']'
}

func analyse(head string) chroma.Lexer {
	var best chroma.Lexer
	score := float32(minAnalyseScore)
	for _, l := range lexers.GlobalLexerRegistry.Lexers {
		a, ok := l.(chroma.Analyser)
		if !ok || proseProneAnalysers[l.Config().Name] {
			continue
		}
		if w := a.AnalyseText(head); w > score {
			best, score = l, w
		}
	}
	return best
}
