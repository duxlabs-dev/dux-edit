# Dux Edit (dedit)

![Dux Edit with a document open and syntax highlighting enabled](assets/screenshot.png)

[![GitHub License](https://img.shields.io/github/license/duxlabs-dev/dux-edit?style=for-the-badge&labelColor=101418&color=b9c8da)](https://github.com/duxlabs-dev/dux-edit/blob/master/LICENSE)
[![Discord](https://img.shields.io/badge/discord-join?style=for-the-badge&logo=discord&logoColor=ffffff&label=discord&labelColor=101418&color=5865f2)](https://discord.gg/ppWTpKmPgT)
[![Ko-Fi donate](https://img.shields.io/badge/donate-kofi?style=for-the-badge&logo=ko-fi&logoColor=ffffff&label=ko-fi&labelColor=101418&color=f16061&link=https%3A%2F%2Fko-fi.com%2Fduxlabs)](https://ko-fi.com/duxlabs)

A text editor for notes, config files, code and Markdown.

You shouldn't have to open a project to edit your niri config or jot something down. `dedit` opens files in tabs and keeps your unsaved drafts across restarts, even with autosave off.

There's a Markdown preview, spellcheck, Vim keys and a minimap. If you just want a notepad, leave it in Simple mode.

## Install

Install [the package for your distro](https://duxlabs.dev/docs/dedit/installation) or download `dedit` from [Releases](https://github.com/duxlabs-dev/dux-edit/releases).

### Dependencies

For a source build you'll need Go 1.27.3 or newer, GNU Make (`gmake` on FreeBSD) and [dux-qt-runtime](https://github.com/duxlabs-dev/dux-qt-runtime) 0.4.3 or newer. If the runtime isn't installed, `make` can build it with the Qt [build dependencies](https://github.com/duxlabs-dev/dux-qt-runtime/blob/master/BUILD.md#dependencies).

```sh
git clone --recurse-submodules https://github.com/duxlabs-dev/dux-edit.git
cd dux-edit
make
sudo make install
```

If you're working on the UI, `make run` loads the QML straight from your checkout and reloads it when you save.

## Usage

### CLI

```sh
dedit notes.md todo.txt
dedit -n ~/.config/niri/config.kdl
dedit main.go --line 42 --column 7
```

`-n` opens a separate window. If you closed one with a draft in it, choose **Recover Unsaved Documents** in the main window menu.

If you're editing a compositor config, [Dux Forge](https://github.com/duxlabs-dev/dux-plugins/tree/master/DuxForge) can run the compositor's config check on save and jump to the line it complains about.

## Contributing

Questions and bug reports go in [Issues](https://github.com/duxlabs-dev/dux-edit/issues). PRs are welcome. A small file that reproduces an editing or encoding bug helps a lot.

## License

[MIT](LICENSE) · Copyright © 2026–2027 Dux Labs
