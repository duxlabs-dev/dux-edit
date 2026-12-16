BINARY_NAME=dedit
DESKTOP_ID=dev.duxlabs.edit
CORE_DIR=core
BUILD_DIR=$(CORE_DIR)/bin
SHELL_DIR=quickshell
ASSETS_DIR=assets
PREFIX ?= /usr/local
DESTDIR ?=
INSTALL_DIR=$(PREFIX)/bin
DATA_DIR=$(PREFIX)/share
ICON_DIR=$(DATA_DIR)/icons/hicolor/scalable/apps
APPLICATIONS_DIR=$(DATA_DIR)/applications
METAINFO_DIR=$(DATA_DIR)/metainfo
# polkit reads actions from /usr/share only, whatever the prefix.
POLKIT_ACTIONS_DIR ?= /usr/share/polkit-1/actions

# Embed the dux-qt-runtime library when none is installed, so a plain `make` always starts.
# QTRUNTIME=0 or QTRUNTIME=1 forces either way.
QTRUNTIME ?= $(or $(QTBASE),$(if $(shell /sbin/ldconfig -p 2>/dev/null | grep -E 'libdux-qt-(runtime|base)\.so\.0'),0,1))
export QTRUNTIME

.PHONY: all build dev run clean test test-js fmt vet lint lint-qml update-common update-qtruntime i18n-extract i18n-local i18n-test i18n-push i18n-sync i18n-check check-bin install install-metainfo install-polkit uninstall help

all: build

build:
	@$(MAKE) -C $(CORE_DIR) build

dev:
	@$(MAKE) -C $(CORE_DIR) dev

run: dev
	@$(BUILD_DIR)/$(BINARY_NAME) run -c $(CURDIR)/$(SHELL_DIR)

clean:
	@$(MAKE) -C $(CORE_DIR) clean

test: test-js
	@$(MAKE) -C $(CORE_DIR) test

test-js:
	@node --test $(SHELL_DIR)/tests/

fmt:
	@$(MAKE) -C $(CORE_DIR) fmt

vet:
	@$(MAKE) -C $(CORE_DIR) vet

lint:
	@$(MAKE) -C $(CORE_DIR) lint

lint-qml:
	@./scripts/qmllint-entrypoints.sh

update-common:
	git submodule update --remote --merge dux-qml-common
	nix --extra-experimental-features 'nix-command flakes' flake update dank-qml-common

update-qtruntime:
	git submodule update --remote --merge dux-qt-runtime
	nix --extra-experimental-features 'nix-command flakes' flake update dux-qt-runtime

DUX_GO_MODULES ?= dux-go

# GOWORK=off so a local go.work never leaks checkout paths into go.mod/go.sum.
.PHONY: update-go
update-go:
	cd core && GOWORK=off GOPROXY=direct go get $(addprefix github.com/duxlabs-dev/,$(addsuffix @master,$(DUX_GO_MODULES)))
	cd core && GOWORK=off go mod tidy

i18n-extract:
	@python3 $(SHELL_DIR)/translations/extract_translations.py

i18n-local:
	@python3 scripts/i18nsync.py local

i18n-test:
	@python3 scripts/i18nsync.py test

i18n-push:
	@python3 scripts/i18nsync.py push

i18n-sync:
	@python3 scripts/i18nsync.py sync

i18n-check:
	@python3 scripts/i18nsync.py check

install-metainfo:
	@install -D -m 644 $(ASSETS_DIR)/$(DESKTOP_ID).metainfo.xml $(DESTDIR)$(METAINFO_DIR)/$(DESKTOP_ID).metainfo.xml

# The policy names the installed binary; pkexec refuses any other path.
install-polkit:
	@install -d -m 755 $(DESTDIR)$(POLKIT_ACTIONS_DIR)
	@sed 's|/usr/bin/dedit|$(INSTALL_DIR)/$(BINARY_NAME)|g' $(ASSETS_DIR)/$(DESKTOP_ID).policy > $(DESTDIR)$(POLKIT_ACTIONS_DIR)/$(DESKTOP_ID).policy
	@chmod 644 $(DESTDIR)$(POLKIT_ACTIONS_DIR)/$(DESKTOP_ID).policy

check-bin:
	@test -f $(BUILD_DIR)/$(BINARY_NAME) || { echo "$(BUILD_DIR)/$(BINARY_NAME) not found; run 'make' first"; exit 1; }

install: check-bin install-metainfo install-polkit
	@install -D -m 755 $(BUILD_DIR)/$(BINARY_NAME) $(DESTDIR)$(INSTALL_DIR)/$(BINARY_NAME)
	@install -D -m 644 $(ASSETS_DIR)/$(DESKTOP_ID).svg $(DESTDIR)$(ICON_DIR)/$(DESKTOP_ID).svg
	@install -D -m 644 $(ASSETS_DIR)/$(DESKTOP_ID).desktop $(DESTDIR)$(APPLICATIONS_DIR)/$(DESKTOP_ID).desktop
	@test -n "$(DESTDIR)" || gtk-update-icon-cache -q $(DATA_DIR)/icons/hicolor 2>/dev/null || true
	@test -n "$(DESTDIR)" || update-desktop-database -q $(APPLICATIONS_DIR) 2>/dev/null || true
	@echo "Installed. Launch with '$(BINARY_NAME)' or the desktop entry."

uninstall:
	@rm -f $(DESTDIR)$(INSTALL_DIR)/$(BINARY_NAME)
	@rm -f $(DESTDIR)$(ICON_DIR)/$(DESKTOP_ID).svg
	@rm -f $(DESTDIR)$(APPLICATIONS_DIR)/$(DESKTOP_ID).desktop
	@rm -f $(DESTDIR)$(METAINFO_DIR)/$(DESKTOP_ID).metainfo.xml
	@rm -f $(DESTDIR)$(POLKIT_ACTIONS_DIR)/$(DESKTOP_ID).policy
	@test -n "$(DESTDIR)" || gtk-update-icon-cache -q $(DATA_DIR)/icons/hicolor 2>/dev/null || true
	@test -n "$(DESTDIR)" || update-desktop-database -q $(APPLICATIONS_DIR) 2>/dev/null || true

help:
	@echo "build          - Release build, UI embedded; embeds the dux-qt-runtime library when none is installed (QTRUNTIME=0/1 to force)"
	@echo "dev            - Fast build without the embedded UI"
	@echo "run            - dev build, then run against quickshell/ with hot reload"
	@echo "lint-qml       - qmllint shell.qml through the Quickshell tooling VFS (writes quickshell/.qmlls.ini with `dedit qs tooling`)"
	@echo "test fmt vet lint clean"
	@echo "update-common  - Bump the dux-qml-common submodule and flake input"
	@echo "update-qtruntime - Bump the dux-qt-runtime submodule and flake input"
	@echo "i18n-extract   - Regenerate en.json and template.json from the QML"
	@echo "i18n-sync      - Upload terms to POEditor, download translations, stage them"
	@echo "i18n-push i18n-check i18n-test i18n-local"
	@echo "update-go      - Bump dux-go to master (DUX_GO_MODULES=... to pick)"
	@echo "install        - Binary, icon, desktop entry and metainfo under PREFIX=$(PREFIX), polkit policy in $(POLKIT_ACTIONS_DIR)"
	@echo "uninstall      - Remove them"
