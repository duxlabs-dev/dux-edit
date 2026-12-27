import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "../../Common/VimKeys.js" as VimKeys

// Applies VimKeys plans through the pane's replace path. Off, it takes no key at all.
QtObject {
    id: root

    required property var editor
    required property TextEdit field
    property real spaceWidth: 0

    readonly property bool active: SettingsData.vimKeys
    readonly property var state: VimKeys.createShared(active ? "normal" : "insert")
    property string mode: state.mode
    // An unfinished command, such as "2d" or ":w".
    property string pending: ""
    readonly property bool blockCursor: active && mode === "normal"
    readonly property bool visual: active && VimKeys.isVisual(mode)
    readonly property int selectionStart: visual ? field.selectionStart : -1
    readonly property int selectionEnd: visual ? field.selectionEnd : -1
    // An edit or a tab width change can resize the cell without moving the cursor.
    property real cellWidth: 0
    readonly property rect cellRect: blockCursor ? field.cursorRectangle : Qt.rect(0, 0, 0, 0)
    readonly property int textVersion: blockCursor ? editor.doc.version : -1
    readonly property real tabStop: blockCursor ? field.tabStopDistance : -1

    // Undo positions one command spans, as {from, to, cursor}, so u takes back a whole change with what was typed.
    readonly property var history: ({
            "groups": [],
            "open": null,
            "moved": false
        })
    readonly property bool untouched: !field.canUndo && !field.canRedo
    readonly property var host: ({
            "context": () => root.context(),
            "apply": action => root.apply(action)
        })

    function handleKey(event: var): bool {
        if (!active || field.inputMethodComposing)
            return false;
        const key = keyName(event);
        // Resting in normal mode, Esc closes the find bar.
        if (key === "" || (key === "Esc" && editor.findOpen && mode === "normal" && pending === ""))
            return false;
        const typing = state.mode === "insert";
        const steps = editor.undoSteps();
        const cursor = field.cursorPosition;
        const taken = VimKeys.press(state, key, host);
        sync();
        if (!taken)
            return false;
        recordChange(typing, steps, cursor);
        event.accepted = true;
        return true;
    }

    function recordChange(typing: bool, steps: int, cursor: int): void {
        const moved = history.moved;
        history.moved = false;
        if (!typing)
            history.open = {
                "from": steps,
                "cursor": cursor
            };
        if (state.mode === "insert" || moved)
            return;
        const open = history.open;
        const to = editor.undoSteps();
        history.open = null;
        if (!open || to <= open.from)
            return;
        const groups = history.groups;
        while (groups.length > 0 && groups[groups.length - 1].to > open.from)
            groups.pop();
        open.to = to;
        groups.push(open);
    }

    function undo(count: int): void {
        let cursor = -1;
        for (let i = 0; i < count && editor.canUndo; i++) {
            const at = editor.undoSteps();
            const group = history.groups.find(entry => entry.from < at && at <= entry.to);
            do
                editor.undo();
            while (group && editor.canUndo && editor.undoSteps() > group.from);
            cursor = group ? group.cursor : field.cursorPosition;
        }
        rest(cursor);
    }

    function redo(count: int): void {
        let cursor = -1;
        for (let i = 0; i < count && editor.canRedo; i++) {
            const at = editor.undoSteps();
            const group = history.groups.find(entry => entry.from <= at && at < entry.to);
            do
                editor.redo();
            while (group && editor.canRedo && editor.undoSteps() < group.to);
            cursor = group ? group.cursor : field.cursorPosition;
        }
        rest(cursor);
    }

    function rest(cursor: int): void {
        history.moved = true;
        if (cursor >= 0)
            place(VimKeys.restingOffset(editor.mirror.index, cursor));
    }

    // Other modifiers pass through; dead keys and keys without text go to the editor as usual.
    function keyName(event: var): string {
        const mods = event.modifiers & (Qt.ControlModifier | Qt.ShiftModifier | Qt.AltModifier | Qt.MetaModifier);
        if (mods === Qt.ControlModifier) {
            switch (event.key) {
            case Qt.Key_R:
                return "Ctrl+R";
            case Qt.Key_D:
                return "Ctrl+D";
            case Qt.Key_U:
                return "Ctrl+U";
            case Qt.Key_BracketLeft:
                return "Esc";
            }
        }
        if ((mods & ~Qt.ShiftModifier) !== 0)
            return "";
        if (mods === 0) {
            switch (event.key) {
            case Qt.Key_Left:
                return "Left";
            case Qt.Key_Right:
                return "Right";
            case Qt.Key_Up:
                return "Up";
            case Qt.Key_Down:
                return "Down";
            case Qt.Key_Home:
                return "Home";
            case Qt.Key_End:
                return "End";
            case Qt.Key_PageUp:
                return "PageUp";
            case Qt.Key_PageDown:
                return "PageDown";
            }
        }
        switch (event.key) {
        case Qt.Key_Escape:
            return "Esc";
        case Qt.Key_Backspace:
            return "Backspace";
        case Qt.Key_Delete:
            return "Delete";
        case Qt.Key_Return:
        case Qt.Key_Enter:
            return "Return";
        case Qt.Key_Tab:
        case Qt.Key_Backtab:
            return "Tab";
        }
        return /^[^\u0000-\u001f\u007f]+$/.test(event.text) ? event.text : "";
    }

    function context(): var {
        return {
            "index": editor.mirror.index,
            "read": editor.readStored,
            "cursor": field.cursorPosition,
            "selectionStart": field.selectionStart,
            "selectionEnd": field.selectionEnd,
            "editable": editor.editable(),
            "indentUnit": editor.indentUnit,
            "indentWidth": editor.indentWidth,
            "halfPage": editor.halfPageLines(),
            "clipboard": () => Quickshell.clipboardText
        };
    }

    function apply(action: var): void {
        if (action.yank !== undefined)
            Quickshell.clipboardText = action.yank;
        if (action.edit)
            editor.replaceRange(action.edit.start, action.edit.end, action.edit.text);
        if (action.scroll)
            editor.scrollLines(action.scroll);
        if (action.select)
            field.select(action.select[0], action.select[1]);
        else if (action.cursor !== undefined)
            place(action.cursor);
        if (action.run)
            run(action.run, action.count ?? 1, action.word ?? "");
    }

    function place(offset: int): void {
        if (field.selectionStart !== field.selectionEnd)
            field.select(offset, offset);
        else
            field.cursorPosition = offset;
    }

    function run(id: string, count: int, word: string): void {
        const doc = editor.doc;
        switch (id) {
        case "undo":
            undo(count);
            return;
        case "redo":
            redo(count);
            return;
        case "find":
            editor.openSearch();
            return;
        case "wordNext":
        case "wordPrevious":
            editor.findWord(word, id === "wordNext");
            return;
        case "closeFind":
            editor.closeFind();
            return;
        case "viewTop":
        case "viewCenter":
        case "viewBottom":
            editor.placeCursorLine(id);
            return;
        case "save":
            Documents.save(doc, null);
            return;
        // Closing destroys this pane, so it waits until the key is handled.
        case "close":
        case "closeForce":
            Qt.callLater(() => Documents.closeTab(Documents.tabs.indexOf(doc), id === "closeForce"));
            return;
        case "saveClose":
            Qt.callLater(() => Documents.saveAndClose(doc));
            return;
        case "newTab":
            Documents.newDraft();
            return;
        case "unknown":
            ToastService.showInfo(I18n.tr("Not a command: %1", "notice after typing an unknown Vim command; %1 is what was typed").arg(word));
            return;
        case "findNext":
            editor.findNext();
            return;
        case "findPrevious":
            editor.findPrevious();
            return;
        case "nextTab":
            Documents.cycle(count);
            return;
        case "previousTab":
            Documents.cycle(-count);
            return;
        case "tab":
            Documents.activate(count - 1);
            return;
        }
    }

    function sync(): void {
        mode = state.mode;
        pending = VimKeys.pendingText(state);
    }

    // A line end or a wrapped edge takes a space.
    function measureCell(): void {
        if (!blockCursor)
            return;
        const position = field.cursorPosition;
        const rect = field.cursorRectangle;
        const index = editor.mirror.index;
        if (position >= index.endOf(index.lineAt(position))) {
            cellWidth = spaceWidth;
            return;
        }
        const code = index.text(position, position + 1).charCodeAt(0);
        const next = field.positionToRectangle(position + (code >= 0xd800 && code <= 0xdbff ? 2 : 1));
        cellWidth = next.y === rect.y && next.x > rect.x ? next.x - rect.x : spaceWidth;
    }

    function checkVisual(): void {
        if (!visual)
            return;
        if (VimKeys.visualIntact(state, context()))
            return;
        VimKeys.reset(state, "normal");
        sync();
    }

    onCellRectChanged: Qt.callLater(root.measureCell)
    onTextVersionChanged: Qt.callLater(root.measureCell)
    onTabStopChanged: Qt.callLater(root.measureCell)
    onSpaceWidthChanged: Qt.callLater(root.measureCell)
    onSelectionStartChanged: {
        if (visual)
            Qt.callLater(root.checkVisual);
    }
    onSelectionEndChanged: {
        if (visual)
            Qt.callLater(root.checkVisual);
    }
    // Loading or reloading the text starts a new undo history.
    onUntouchedChanged: {
        if (untouched)
            history.groups = [];
    }
    onActiveChanged: {
        history.open = null;
        VimKeys.reset(state, active ? "normal" : "insert");
        sync();
    }
}
