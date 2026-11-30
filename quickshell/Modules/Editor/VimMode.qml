import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "../../Common/VimKeys.js" as VimKeys

// Applies VimKeys plans through the pane's replace path. Off, it takes no key at all.
QtObject {
    id: root

    required property EditorPane editor
    required property TextEdit field
    property real spaceWidth: 0

    readonly property bool active: SettingsData.vimKeys
    readonly property var state: VimKeys.create(active ? "normal" : "insert")
    property string mode: state.mode
    // A count or prefix waiting for its next key, such as "2d" or "g".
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

    readonly property Timer pendingTimer: Timer {
        interval: EditorMetrics.vimPrefixDelay
        onTriggered: {
            VimKeys.clearPending(root.state);
            root.sync();
        }
    }

    function handleKey(event: var): bool {
        if (!active || field.inputMethodComposing)
            return false;
        const key = keyName(event);
        if (key === "" || (key === "Esc" && editor.findOpen))
            return false;
        const action = VimKeys.feed(state, key, context());
        sync();
        if (action === null)
            return false;
        apply(action);
        event.accepted = true;
        return true;
    }

    // Modifiers pass through, apart from Ctrl+R; dead keys and keys without text go to the editor as usual.
    function keyName(event: var): string {
        const mods = event.modifiers & (Qt.ControlModifier | Qt.ShiftModifier | Qt.AltModifier | Qt.MetaModifier);
        if (mods === Qt.ControlModifier && event.key === Qt.Key_R)
            return "Ctrl+R";
        if ((mods & ~Qt.ShiftModifier) !== 0)
            return "";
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
            "clipboard": () => Quickshell.clipboardText
        };
    }

    function apply(action: var): void {
        if (action.yank !== undefined)
            Quickshell.clipboardText = action.yank;
        if (action.edit)
            editor.replaceRange(action.edit.start, action.edit.end, action.edit.text);
        if (action.select)
            field.select(action.select[0], action.select[1]);
        else if (action.cursor !== undefined)
            place(action.cursor);
        if (action.run)
            run(action.run, action.count ?? 1);
    }

    function place(offset: int): void {
        if (field.selectionStart !== field.selectionEnd)
            field.select(offset, offset);
        else
            field.cursorPosition = offset;
    }

    function run(id: string, count: int): void {
        switch (id) {
        case "undo":
            for (let i = 0; i < count && editor.canUndo; i++)
                editor.undo();
            return;
        case "redo":
            for (let i = 0; i < count && editor.canRedo; i++)
                editor.redo();
            return;
        case "find":
            editor.openFind(false);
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
        pending = state.count + state.pending;
        if (pending !== "")
            pendingTimer.restart();
        else
            pendingTimer.stop();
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
    onActiveChanged: {
        VimKeys.reset(state, active ? "normal" : "insert");
        sync();
    }
}
