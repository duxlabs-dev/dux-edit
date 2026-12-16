# Dux Edit

<div align="center">
  <a href="https://duxlabs.dev">
    <img src="assets/danklogo.svg" alt="Dux Edit" width="200">
  </a>

### A text and document editor for the dux desktop

Built with [dux-qt-runtime](https://github.com/duxlabs-dev/dux-qt-runtime) and [Go](https://go.dev/)

[![GitHub License](https://img.shields.io/github/license/duxlabs-dev/dux-edit?style=for-the-badge&labelColor=101418&color=b9c8da)](https://github.com/duxlabs-dev/dux-edit/blob/master/LICENSE)
[![Discord](https://img.shields.io/badge/discord-join?style=for-the-badge&logo=discord&logoColor=ffffff&label=discord&labelColor=101418&color=5865f2)](https://discord.gg/ppWTpKmPgT)
[![Ko-Fi donate](https://img.shields.io/badge/donate-kofi?style=for-the-badge&logo=ko-fi&logoColor=ffffff&label=ko-fi&labelColor=101418&color=f16061&link=https%3A%2F%2Fko-fi.com%2Fduxlabs)](https://ko-fi.com/duxlabs)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/hero-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="assets/hero-light.png">
  <img src="assets/hero-dark.png" alt="Dux Edit in light and dark themes, editing and previewing a Markdown document" width="900">
</picture>

</div>

Dux Edit opens any text file without a project around it: notes, config files, scripts, Markdown. It sits between a scratchpad and an IDE, and takes over from the DMS notepad.

- Tabs, drafts that survive a restart, and crash recovery
- Syntax highlighting with [Chroma](https://github.com/alecthomas/chroma), colored from the desktop theme
- Markdown preview and a formatting toolbar, spellcheck, find and replace with regular expressions
- Keeps encodings and line endings as they are, and saves root-owned files through polkit
- Simple and Advanced modes, a minimap and Vim keys

Dux Edit is a Go binary that carries its own QML UI and runs it on [dux-qt-runtime](https://github.com/duxlabs-dev/dux-qt-runtime).

## Installation

Dux Edit is packaged as `dux-edit` (stable) and `dux-edit-git` (development) for Arch (AUR, `dux-edit-bin`), Fedora and CentOS (Copr), Debian and openSUSE (OBS), Ubuntu (PPA) and Void (stable only). Add the [Dux Labs repository](https://duxlabs.dev/docs/repo/) for your distribution and install it:

```sh
paru -S dux-edit-bin             # Arch
sudo dnf install dux-edit        # Fedora, after enabling the duxlabs/dux-repo Copr
sudo apt install dux-edit        # Debian and Ubuntu
sudo zypper install dux-edit     # openSUSE
sudo xbps-install -S dux-edit    # Void
```

Release binaries, building from source and making it your default editor are covered in the [installation guide](https://duxlabs.dev/docs/dedit/installation).

## Using it

```sh
dux-edit                          # open a window or bring back the hidden main window
dux-edit notes.md todo.txt        # open files as tabs in the main window
dux-edit -n notes.md              # open the file in a separate window
dux-edit main.go --line 42 --column 7
```

Use **New Window** (Ctrl+Shift+N) for a separate window and Ctrl+T for a tab. The main window restores your session. To bring back unsaved tabs from a closed secondary window, choose **Recover Unsaved Documents** in the main window menu.

Drafts have automatic recovery even when file autosave is off. If another program changes an open file, autosave pauses for that file. Choose **Save As** to keep both copies, **Reload** to use the disk copy, or **Overwrite** to replace it.

CLI commands, settings, keyboard shortcuts, plugins and the IPC surface are in the [Dux Edit documentation](https://duxlabs.dev/docs/dedit/).

## Development

You need Go and dux-qt-runtime 0.4.3 or newer.

```sh
git clone --recurse-submodules https://github.com/duxlabs-dev/dux-edit.git
cd dux-edit
make run
```

`make run` makes a build without the embedded UI and loads `quickshell/` straight from the repo, with hot reload.

## License

MIT
