.pragma library

.import "TextOps.js" as TextOps
.import "VimMotions.js" as Motions

// Vim's normal and visual modes: [count]["register][operator][count]motion or text object, and the commands
// around them. press() feeds one key and applies what it does through the host; feed() returns null for a key it
// does not take, or an action applied in order: yank, edit (one undo step), select or cursor, scroll, run.

const MAX_COUNT = 9999;
const OPERATORS = ["d", "c", "y", ">", "<", "gu", "gU", "g~"];
const COMMANDS = ["i", "a", "I", "A", "o", "O", "x", "X", "Delete", "s", "S", "C", "D", "Y", "p", "P", "J", "gJ", "~", ".", "u", "Ctrl+R", "v", "V", "gv", "/", "n", "N", "*", "#", "gt", "gT", "zz", "zt", "zb", "Ctrl+D", "Ctrl+U"];
const VISUAL_COMMANDS = ["Esc", "v", "V", "o", "O", "x", "X", "Delete", "s", "S", "C", "R", "D", "Y", "p", "P", "J", "gJ", "~", "u", "U", "gv", "/", "zz", "zt", "zb", "Ctrl+D", "Ctrl+U", "PageDown", "PageUp"];
// Outside a command these keep what they do in the editor, such as moving by wrapped rows.
const NATIVE = ["Left", "Right", "Up", "Down", "Home", "End", "PageUp", "PageDown"];
// Commands that are an operator with a fixed motion.
const SHORTHANDS = {
    "x": ["d", "l"],
    "Delete": ["d", "l"],
    "X": ["d", "h"],
    "D": ["d", "$"],
    "C": ["c", "$"],
    "s": ["c", "l"],
    "S": ["c", "lines"],
    "Y": ["y", "lines"]
};
const VISUAL_OPERATORS = {
    "x": "d",
    "Delete": "d",
    "X": "d",
    "D": "d",
    "s": "c",
    "S": "c",
    "C": "c",
    "R": "c",
    "Y": "y",
    "u": "gu",
    "U": "gU",
    "~": "g~"
};
const VISUAL_LINEWISE = ["X", "D", "S", "C", "R", "Y"];

// What every tab shares: registers, the last change for "." and the last f, F, t or T.
const shared = createMemory();

function createMemory() {
    return {
        "registers": {},
        "clip": null,
        "change": null,
        "find": null
    };
}

function createShared(mode) {
    return create(mode, shared);
}

function create(mode, memory) {
    return {
        "mode": mode || "normal",
        "keys": [],
        "keysAt": 0,
        "anchor": 0,
        "cursor": 0,
        "goal": -1,
        "goalAt": -1,
        "lastVisual": null,
        "insert": null,
        "memory": memory || createMemory()
    };
}

function reset(state, mode) {
    state.mode = mode;
    state.insert = null;
    clearPending(state);
    clearGoal(state);
}

function clearPending(state) {
    state.keys = [];
}

function clearGoal(state) {
    state.goal = -1;
    state.goalAt = -1;
}

// The keys of an unfinished command, such as "2d" or ":w".
function pendingText(state) {
    return state.keys.join("");
}

function isVisual(mode) {
    return mode === "visual" || mode === "visualLine";
}

// Reads the keys typed so far as one command: null when they cannot become one, {more: true} when unfinished.
function parse(keys, visual) {
    const more = {
        "more": true
    };
    const command = {
        "count": 0,
        "register": "",
        "op": "",
        "type": "",
        "key": "",
        "char": "",
        "around": false
    };
    let i = 0;
    const number = () => {
        let digits = "";
        while (i < keys.length && /^[0-9]$/.test(keys[i]) && (digits !== "" || keys[i] !== "0"))
            digits += keys[i++];
        if (digits !== "")
            command.count = Math.min(MAX_COUNT, Math.max(1, command.count) * parseInt(digits, 10));
    };
    const next = () => {
        const key = keys[i++];
        return (key === "g" || key === "z") && i < keys.length ? key + keys[i++] : key;
    };
    const unfinished = key => key === undefined || key === "g" || key === "z";
    const char = () => {
        const key = keys[i++];
        if (key === "Tab")
            return "\t";
        return key.length > 2 ? "" : key;
    };
    number();
    while (keys[i] === "\"") {
        if (i + 1 >= keys.length)
            return more;
        if (!/^[a-zA-Z0_+*"]$/.test(keys[i + 1]))
            return null;
        command.register = keys[i + 1];
        i += 2;
        number();
    }
    let key = next();
    if (unfinished(key))
        return more;
    if (OPERATORS.includes(key)) {
        command.op = key;
        if (visual) {
            command.type = "selection";
            return command;
        }
        number();
        key = next();
        if (unfinished(key))
            return more;
        if (key === command.op || (command.op.length === 2 && key === command.op[1])) {
            command.type = "lines";
            return command;
        }
    }
    command.key = key;
    if ((command.op !== "" || visual) && (key === "i" || key === "a")) {
        if (i >= keys.length)
            return more;
        command.type = "object";
        command.around = key === "a";
        command.key = keys[i];
        return Motions.isObject(command.key) ? command : null;
    }
    if (Motions.takesChar(key) || (key === "r" && command.op === "")) {
        if (i >= keys.length)
            return more;
        command.type = key === "r" ? "command" : "motion";
        command.char = key === "r" && keys[i] === "Return" ? "\n" : char();
        return command.char !== "" ? command : null;
    }
    if (Motions.isMotion(key)) {
        command.type = "motion";
        return command;
    }
    if (command.op !== "" || !(visual ? VISUAL_COMMANDS : COMMANDS).includes(key))
        return null;
    command.type = "command";
    return command;
}

function edit(start, end, text) {
    return {
        "start": start,
        "end": end,
        "text": text
    };
}

// The selection

function visualBounds(state, index) {
    const low = Math.min(state.anchor, state.cursor);
    const high = Math.max(state.anchor, state.cursor);
    if (state.mode === "visualLine") {
        const last = index.lineAt(high);
        return [index.startOf(index.lineAt(low)), last < index.count - 1 ? index.startOf(last + 1) : index.endOf(last)];
    }
    const pos = Motions.at(index, high);
    const text = index.lineText(pos.line);
    const end = index.startOf(pos.line) + (pos.col < text.length ? Motions.nextCol(text, pos.col) : pos.col + 1);
    return [low, Math.min(index.length, end)];
}

function visualSelection(state, index) {
    const bounds = visualBounds(state, index);
    return state.cursor < state.anchor ? [bounds[1], bounds[0]] : bounds;
}

// The selection is still the one this mode drew; a click or an outside edit ends the visual mode.
function visualIntact(state, ctx) {
    if (state.anchor < 0 || state.cursor < 0 || state.anchor > ctx.index.length || state.cursor > ctx.index.length)
        return false;
    const bounds = visualBounds(state, ctx.index);
    return ctx.selectionStart === bounds[0] && ctx.selectionEnd === bounds[1];
}

function selectSpan(state, index, mode, anchor, cursor) {
    state.mode = mode;
    state.anchor = anchor;
    state.cursor = cursor;
    return {
        "select": visualSelection(state, index)
    };
}

function rememberVisual(state, index) {
    state.lastVisual = {
        "mode": state.mode,
        "anchor": Motions.at(index, state.anchor),
        "cursor": Motions.at(index, state.cursor)
    };
}

function clampedOffset(index, pos) {
    const line = Math.min(index.count - 1, pos.line);
    return index.startOf(line) + Motions.snapCol(index.lineText(line), pos.col);
}

// Where the normal-mode cursor rests for an offset: on a character, never past the line's last one.
function restingOffset(index, offset) {
    return clampedOffset(index, Motions.at(index, Math.max(0, Math.min(offset, index.length))));
}

function leaveVisual(state, index, cursor) {
    state.mode = "normal";
    return {
        "cursor": restingOffset(index, cursor)
    };
}

// Registers. The unnamed one is the clipboard; "a to "z, "0 and "_ stay inside the editor.

function store(state, action, register, text, lines, yanked) {
    const memory = state.memory;
    const entry = {
        "text": text,
        "lines": lines
    };
    if (register === "_")
        return;
    if (/^[a-z0]$/.test(register)) {
        memory.registers[register] = entry;
        return;
    }
    if (/^[A-Z]$/.test(register)) {
        const name = register.toLowerCase();
        const old = memory.registers[name];
        if (!old) {
            memory.registers[name] = entry;
            return;
        }
        const joined = old.lines || !lines ? old.text : old.text + "\n";
        memory.registers[name] = {
            "text": joined + (old.lines && !lines ? text + "\n" : text),
            "lines": old.lines || lines
        };
        return;
    }
    if (yanked && register === "")
        memory.registers["0"] = entry;
    memory.clip = entry;
    action.yank = text;
}

function recall(state, ctx, register) {
    const memory = state.memory;
    if (/^[a-zA-Z0_]$/.test(register))
        return memory.registers[register.toLowerCase()] ?? null;
    const text = String(ctx.clipboard() ?? "").replace(/\r\n?/g, "\n");
    if (text === "")
        return null;
    // Text from another app that ends in a line break goes in as whole lines.
    return {
        "text": text,
        "lines": memory.clip?.text === text ? memory.clip.lines : text.endsWith("\n")
    };
}

// Ranges: {start, end, lines}, positions with `end` left out, or whole lines [start.line, end.line].

function motionRange(index, from, to, op) {
    const forward = !Motions.before(to, from);
    const start = Motions.copy(forward ? from : to);
    const end = Motions.copy(forward ? to : from);
    if (to.kind === "lines")
        return {
            "start": start,
            "end": end,
            "lines": true
        };
    if (to.kind === "inclusive") {
        const text = index.lineText(end.line);
        if (end.col < text.length)
            end.col = Motions.nextCol(text, end.col);
    }
    if (to.kind === "exact")
        return {
            "start": start,
            "end": end,
            "lines": false
        };
    return trimRange(index, start, end, op, to.kind === "inclusive");
}

// Vim's exceptions for a range over several lines: one that stops at a line start leaves that line out, and one
// that then covers whole lines becomes linewise.
function trimRange(index, start, end, op, inclusive) {
    let lines = false;
    if (end.line > start.line) {
        const leads = start.col <= TextOps.leadingWhitespace(index.lineText(start.line)).length;
        if (!inclusive && end.col === 0) {
            end.line--;
            end.col = index.lineText(end.line).length;
            lines = leads;
        }
        if (!lines && op === "d" && leads && end.line > start.line && Motions.isBlank(index.lineText(end.line).slice(end.col)))
            lines = true;
    }
    return {
        "start": start,
        "end": end,
        "lines": lines
    };
}

function lineRange(first, last) {
    return {
        "start": {
            "line": first,
            "col": 0
        },
        "end": {
            "line": last,
            "col": 0
        },
        "lines": true
    };
}

function selectionRange(state, index, linewise) {
    const low = Motions.at(index, Math.min(state.anchor, state.cursor));
    const high = Motions.at(index, Math.max(state.anchor, state.cursor));
    if (linewise || state.mode === "visualLine")
        return lineRange(low.line, high.line);
    return {
        "start": low,
        "end": Motions.at(index, visualBounds(state, index)[1]),
        "lines": false
    };
}

// Operators

function operate(state, ctx, command, range, cursor, region) {
    const index = ctx.index;
    const first = range.start.line;
    const last = range.end.line;
    const start = range.lines ? index.startOf(first) : Motions.offsetOf(index, range.start);
    const end = range.lines ? index.endOf(last) : Motions.offsetOf(index, range.end);
    const op = command.op;
    if (op !== "y" && !ctx.editable)
        return {};
    const action = {};
    if (op === "y") {
        if (range.lines || end > start)
            store(state, action, command.register, ctx.read(start, end) + (range.lines ? "\n" : ""), range.lines, true);
        action.cursor = cursor;
        return action;
    }
    if (op === "d" && (index.length === 0 || (!range.lines && start === end)))
        return {
            "cursor": cursor
        };
    if (op === "c") {
        if (start !== end || range.lines)
            store(state, action, command.register, ctx.read(start, end) + (range.lines ? "\n" : ""), range.lines, false);
        const lead = range.lines ? TextOps.leadingWhitespace(index.lineText(first)).length : 0;
        const indent = lead > 0 ? ctx.read(start, start + lead) : "";
        return Object.assign(action, enterInsert(state, ctx, command, start + lead, start === end ? null : edit(start, end, indent), {
            "indent": lead,
            "region": region,
            "count": 1
        }));
    }
    remember(state, command, region);
    if (op === "d") {
        store(state, action, command.register, ctx.read(start, end) + (range.lines ? "\n" : ""), range.lines, false);
        return Object.assign(action, range.lines ? deleteLines(index, first, last) : deleteSpan(index, range));
    }
    if (op === ">" || op === "<")
        return shiftLines(ctx, first, last, op === ">", command.type === "selection" ? Math.max(1, command.count) : 1);
    const text = ctx.read(start, end);
    action.edit = edit(start, end, op === "gu" ? text.toLowerCase() : op === "gU" ? text.toUpperCase() : swapCase(text));
    action.cursor = cursor;
    return action;
}

function swapCase(text) {
    return Array.from(text, c => c === c.toLowerCase() ? c.toUpperCase() : c.toLowerCase()).join("");
}

function deleteLines(index, first, last) {
    if (last < index.count - 1) {
        const start = index.startOf(first);
        return {
            "edit": edit(start, index.startOf(last + 1), ""),
            "cursor": start + Motions.firstNonBlank(index.lineText(last + 1))
        };
    }
    if (first > 0)
        return {
            "edit": edit(index.endOf(first - 1), index.endOf(last), ""),
            "cursor": index.startOf(first - 1) + Motions.firstNonBlank(index.lineText(first - 1))
        };
    return {
        "edit": edit(0, index.length, ""),
        "cursor": 0
    };
}

function deleteSpan(index, range) {
    const start = range.start;
    const left = index.lineText(start.line).slice(0, start.col) + index.lineText(range.end.line).slice(range.end.col);
    return {
        "edit": edit(Motions.offsetOf(index, start), Motions.offsetOf(index, range.end), ""),
        "cursor": index.startOf(start.line) + Motions.snapCol(left, start.col)
    };
}

function shiftLines(ctx, first, last, adding, levels) {
    const index = ctx.index;
    const start = index.startOf(first);
    let lines = TextOps.readLines(index, ctx.read, first, last);
    if (!lines)
        return {};
    for (let i = 0; i < Math.min(levels, 100); i++)
        lines = (adding ? TextOps.indentLines(lines, ctx.indentUnit) : TextOps.unindentLines(lines, ctx.indentWidth)).lines;
    return {
        "edit": edit(start, index.endOf(last), lines.join("\n")),
        "cursor": start + Motions.firstNonBlank(lines[0])
    };
}

function joinLines(ctx, first, last, spaced) {
    const index = ctx.index;
    const lines = last > first ? TextOps.readLines(index, ctx.read, first, last) : null;
    if (!lines)
        return {};
    // One space between the lines, unless the first ends in a blank or the next is empty or starts with ")".
    let joined = lines[0];
    let col = 0;
    for (const line of lines.slice(1)) {
        const text = spaced ? line.replace(/^[ \t]+/, "") : line;
        col = joined.length;
        joined += (spaced && text !== "" && text[0] !== ")" && /[^ \t]$/.test(joined) ? " " : "") + text;
    }
    const start = index.startOf(first);
    return {
        "edit": edit(start, index.endOf(last), joined),
        "cursor": start + Motions.snapCol(joined, col)
    };
}

function put(index, from, clip, before, n) {
    const pos = Motions.at(index, from);
    const lineStart = index.startOf(pos.line);
    if (clip.lines) {
        const text = clip.text.endsWith("\n") ? clip.text : clip.text + "\n";
        const block = text.repeat(n);
        const indent = Motions.firstNonBlank(text.substring(0, text.indexOf("\n")));
        if (before || pos.line < index.count - 1) {
            const start = before ? lineStart : index.startOf(pos.line + 1);
            return {
                "edit": edit(start, start, block),
                "cursor": start + indent
            };
        }
        const end = index.endOf(pos.line);
        return {
            "edit": edit(end, end, "\n" + block.slice(0, -1)),
            "cursor": end + 1 + indent
        };
    }
    const line = index.lineText(pos.line);
    const block = clip.text.repeat(n);
    const start = before || pos.col >= line.length ? from : lineStart + Motions.nextCol(line, pos.col);
    return {
        "edit": edit(start, start, block),
        "cursor": !clip.text.includes("\n") ? start + Motions.prevCol(block, block.length) : start > lineStart && block[0] === "\n" ? lineStart + Motions.prevCol(line, start - lineStart) : start
    };
}

function putOverSelection(state, ctx, command) {
    const index = ctx.index;
    const clip = recall(state, ctx, command.register);
    if (!clip || !ctx.editable)
        return leaveVisual(state, index, state.cursor);
    const range = selectionRange(state, index, false);
    const start = range.lines ? index.startOf(range.start.line) : Motions.offsetOf(index, range.start);
    const end = range.lines ? index.endOf(range.end.line) : Motions.offsetOf(index, range.end);
    const body = clip.lines ? clip.text.replace(/\n$/, "") : clip.text;
    let text = new Array(Math.max(1, command.count)).fill(body).join(clip.lines || range.lines ? "\n" : "");
    let cursor = start;
    if (range.lines || clip.lines) {
        const lead = Motions.firstNonBlank(body.split("\n")[0]);
        cursor = start + lead + (range.lines ? 0 : 1);
        if (!range.lines)
            text = "\n" + text + "\n";
    } else if (!text.includes("\n")) {
        cursor = start + Math.max(0, Motions.prevCol(text, text.length));
    }
    const action = {};
    // P keeps the register, so the same text can replace several selections.
    if (command.key === "p")
        store(state, action, "", ctx.read(start, end) + (range.lines ? "\n" : ""), range.lines, false);
    state.mode = "normal";
    action.edit = edit(start, end, text);
    action.cursor = cursor;
    return action;
}

// Typing. The typed text is read back when Esc ends it, for "." and for a count such as 3i.

function enterInsert(state, ctx, command, cursor, change, options) {
    state.mode = "insert";
    clearGoal(state);
    state.insert = {
        "command": command,
        "region": options?.region ?? null,
        "start": cursor,
        "length": ctx.index.length + (change ? change.text.length - (change.end - change.start) : 0),
        "count": options?.count ?? Math.max(1, command.count),
        "open": options?.open ?? "",
        "indent": options?.indent ?? 0
    };
    const action = {
        "cursor": cursor
    };
    if (change)
        action.edit = change;
    return action;
}

// Everything typed since the insert began, or null when the edits were not all in one place.
function typedText(insert, ctx) {
    const grown = ctx.index.length - insert.length;
    if (grown < 0)
        return ctx.cursor <= insert.start ? "" : null;
    if (ctx.cursor < insert.start || ctx.cursor > insert.start + grown)
        return null;
    return ctx.read(insert.start, insert.start + grown);
}

function leaveInsert(state, ctx) {
    const index = ctx.index;
    const insert = state.insert;
    const pos = Motions.at(index, ctx.cursor);
    const text = index.lineText(pos.line);
    state.mode = "normal";
    state.insert = null;
    clearPending(state);
    const typed = insert && ctx.editable ? typedText(insert, ctx) : null;
    if (typed !== null) {
        remember(state, insert.command, insert.region);
        state.memory.change.text = typed;
        // An automatic indent nobody typed after goes away again.
        if (typed === "" && insert.indent > 0 && pos.col === insert.indent && Motions.isBlank(text)) {
            const more = insert.open !== "" ? insert.count - 1 : 0;
            return {
                "edit": edit(index.startOf(pos.line), index.endOf(pos.line), "\n".repeat(more)),
                "cursor": index.startOf(pos.line) + more
            };
        }
        const again = insert.open !== "" ? insert.open + typed : typed;
        if (insert.count > 1 && again !== "") {
            const end = insert.start + typed.length;
            const more = again.repeat(insert.count - 1);
            return {
                "edit": edit(end, end, more),
                "cursor": Math.max(insert.start, end + more.length - (typed.endsWith("\n") || typed === "" ? 0 : 1))
            };
        }
    }
    // Leaving insert steps back onto the character just typed.
    return {
        "cursor": index.startOf(pos.line) + Math.min(pos.col > 0 ? Motions.prevCol(text, pos.col) : 0, Motions.lastCol(text))
    };
}

// Repeating

function remember(state, command, region) {
    state.memory.change = {
        "command": command,
        "region": region ?? null,
        "text": null
    };
}

// The size of a visual selection, so "." can act on as much text from the cursor.
function regionOf(state, index) {
    const low = Motions.at(index, Math.min(state.anchor, state.cursor));
    const high = Motions.at(index, Math.max(state.anchor, state.cursor));
    const down = high.line - low.line;
    return {
        "lines": state.mode === "visualLine",
        "down": down,
        "width": high.col + 1 - (down > 0 ? 0 : low.col)
    };
}

function selectRegion(state, ctx, region) {
    const index = ctx.index;
    const from = Motions.at(index, ctx.cursor);
    const line = Math.min(index.count - 1, from.line + region.down);
    const text = index.lineText(line);
    const width = (region.down > 0 ? 0 : from.col) + region.width - 1;
    const col = region.lines ? 0 : Math.max(0, Math.min(width, text.length));
    return selectSpan(state, index, region.lines ? "visualLine" : "visual", ctx.cursor, index.startOf(line) + col);
}

function repeatChange(state, host, count) {
    const change = state.memory.change;
    if (!change || !host.context().editable)
        return;
    const command = Object.assign({}, change.command);
    if (count > 0)
        command.count = count;
    if (change.region)
        host.apply(selectRegion(state, host.context(), change.region));
    host.apply(execute(state, command, host.context()));
    if (state.mode !== "insert")
        return;
    if (change.text) {
        const at = host.context().cursor;
        host.apply({
            "edit": edit(at, at, change.text),
            "cursor": at + change.text.length
        });
    }
    host.apply(leaveInsert(state, host.context()));
}

// Commands

function moveTo(state, ctx, from, found) {
    const index = ctx.index;
    const visual = isVisual(state.mode);
    const text = index.lineText(found.line);
    const to = index.startOf(found.line) + (visual ? Math.min(found.col, text.length) : Motions.snapCol(text, found.col));
    state.goal = found.goal;
    state.goalAt = found.goal >= 0 ? to : -1;
    if (!visual)
        return {
            "cursor": to
        };
    state.cursor = to;
    return {
        "select": visualSelection(state, index)
    };
}

function findMotion(state, ctx, command, from) {
    const memory = state.memory;
    if (Motions.takesChar(command.key))
        memory.find = {
            "key": command.key,
            "char": command.char
        };
    const pos = Motions.at(ctx.index, from);
    return Motions.motion(ctx.index, pos, {
        "key": command.key,
        "char": command.char,
        "count": command.count,
        "op": command.op,
        "visual": isVisual(state.mode),
        "goal": state.goalAt === from ? state.goal : -1,
        "find": memory.find
    });
}

function execute(state, command, ctx) {
    const visual = isVisual(state.mode);
    const index = ctx.index;
    const from = visual ? state.cursor : ctx.cursor;
    if (command.type === "command")
        return visual ? visualCommand(state, command, ctx) : normalCommand(state, command, ctx);
    if (command.type === "selection")
        return operateOnSelection(state, command, ctx, false);
    if (command.type === "lines") {
        const line = index.lineAt(from);
        const last = Math.min(index.count - 1, line + Math.max(1, command.count) - 1);
        if (command.count > 1 && last === line)
            return {};
        const lineStart = index.startOf(line);
        const cursor = command.op === "y" || last > line ? from : Math.min(from, lineStart + Motions.firstNonBlank(index.lineText(line)));
        return operate(state, ctx, command, lineRange(line, last), cursor, null);
    }
    if (command.type === "object")
        return visual ? selectObject(state, command, ctx) : operateOnObject(state, command, ctx, from);
    const found = findMotion(state, ctx, command, from);
    if (!found)
        return {};
    if (command.op === "")
        return moveTo(state, ctx, from, found);
    clearGoal(state);
    const range = motionRange(index, Motions.at(index, from), found, command.op);
    const stays = command.op === "y" && command.key === "_";
    const back = !stays && Motions.offsetOf(index, found) < from;
    return operate(state, ctx, command, range, back ? clampedOffset(index, found) : from, null);
}

function operateOnObject(state, command, ctx, from) {
    const index = ctx.index;
    const found = Motions.textObject(index, Motions.at(index, from), command.around, command.key, Math.max(1, command.count));
    if (!found)
        return {};
    const range = found.lines ? found : trimRange(index, found.start, found.end, command.op, false);
    const start = Motions.offsetOf(index, found.start);
    return operate(state, ctx, command, range, start, null);
}

function selectObject(state, command, ctx) {
    const index = ctx.index;
    const low = Math.min(state.anchor, state.cursor);
    const [start, end] = visualBounds(state, index);
    const fresh = state.anchor === state.cursor;
    const count = Math.max(1, command.count);
    const word = command.key === "w" || command.key === "W";
    if (!fresh && (word || command.key === "p")) {
        // A word or paragraph object adds the next one to the selection.
        if (state.cursor < state.anchor || end >= index.length)
            return {};
        const next = state.mode === "visualLine" ? end : state.cursor + 1;
        const found = Motions.textObject(index, Motions.at(index, next), command.around, command.key, count);
        if (!found)
            return {};
        return selectSpan(state, index, found.lines ? "visualLine" : state.mode, state.anchor, lastOffset(index, found));
    }
    for (let depth = count; depth < count + 100; depth++) {
        const found = Motions.textObject(index, Motions.at(index, low), command.around, command.key, depth);
        if (!found)
            return {};
        const from = Motions.offsetOf(index, found.start);
        const to = lastOffset(index, found);
        if (to < from)
            return {};
        // Inside brackets already selected, the next pair out is taken.
        if (fresh || from < start || to >= end)
            return selectSpan(state, index, found.lines ? "visualLine" : "visual", from, to);
    }
    return {};
}

function lastOffset(index, found) {
    if (found.lines)
        return index.startOf(found.end.line);
    const end = Motions.copy(found.end);
    Motions.stepBack(index, end);
    return Motions.offsetOf(index, end);
}

function operateOnSelection(state, command, ctx, linewise) {
    const index = ctx.index;
    if (command.op !== "y" && !ctx.editable)
        return {};
    const range = selectionRange(state, index, linewise || command.op === ">" || command.op === "<");
    const region = regionOf(state, index);
    if (linewise)
        region.lines = true;
    const low = range.lines ? index.startOf(range.start.line) : Math.min(state.anchor, state.cursor);
    rememberVisual(state, index);
    state.mode = "normal";
    clearGoal(state);
    const action = operate(state, ctx, command, range, clampedOffset(index, Motions.at(index, low)), region);
    if (action.cursor === undefined)
        action.cursor = clampedOffset(index, Motions.at(index, low));
    return action;
}

function normalCommand(state, command, ctx) {
    const index = ctx.index;
    const from = ctx.cursor;
    const pos = Motions.at(index, from);
    const text = index.lineText(pos.line);
    const lineStart = index.startOf(pos.line);
    const n = Math.max(1, command.count);
    const key = command.key;
    const editable = ctx.editable;
    clearGoal(state);
    if (SHORTHANDS[key]) {
        const [op, target] = SHORTHANDS[key];
        const expanded = Object.assign({}, command, {
            "op": op,
            "type": target === "lines" ? "lines" : "motion",
            "key": target
        });
        return execute(state, expanded, ctx);
    }
    switch (key) {
    case "i":
        return enterInsert(state, ctx, command, from, null);
    case "a":
        return enterInsert(state, ctx, command, pos.col < text.length ? lineStart + Motions.nextCol(text, pos.col) : from, null);
    case "I":
        return enterInsert(state, ctx, command, lineStart + TextOps.leadingWhitespace(text).length, null);
    case "A":
        return enterInsert(state, ctx, command, lineStart + text.length, null);
    case "o":
    case "O":
        {
            if (!editable)
                return {};
            const indent = ctx.read(lineStart, lineStart + TextOps.leadingWhitespace(text).length);
            const below = key === "o";
            const start = below ? lineStart + text.length : lineStart;
            return enterInsert(state, ctx, command, start + indent.length + (below ? 1 : 0), edit(start, start, below ? "\n" + indent : indent + "\n"), {
                "open": "\n" + indent,
                "indent": indent.length
            });
        }
    case "r":
        {
            let end = pos.col;
            for (let i = 0; i < n; i++) {
                if (end >= text.length)
                    return {};
                end = Motions.nextCol(text, end);
            }
            if (!editable)
                return {};
            remember(state, command, null);
            if (command.char === "\n") {
                // Splits the line, with the rest at its indentation.
                const blank = TextOps.leadingWhitespace(text.slice(end)).length;
                const lead = end + blank < text.length ? Math.min(TextOps.leadingWhitespace(text).length, pos.col) : 0;
                return {
                    "edit": edit(from, lineStart + end + blank, "\n" + ctx.read(lineStart, lineStart + lead)),
                    "cursor": from + 1 + Math.max(0, lead - 1)
                };
            }
            const replacement = command.char.repeat(n);
            return {
                "edit": edit(from, lineStart + end, replacement),
                "cursor": from + replacement.length - command.char.length
            };
        }
    case "~":
        {
            if (!editable || text === "")
                return {};
            let end = pos.col;
            for (let i = 0; i < n && end < text.length; i++)
                end = Motions.nextCol(text, end);
            remember(state, command, null);
            const swapped = swapCase(ctx.read(from, lineStart + end));
            const line = text.slice(0, pos.col) + swapped + text.slice(end);
            return {
                "edit": edit(from, lineStart + end, swapped),
                "cursor": lineStart + Motions.snapCol(line, pos.col + swapped.length)
            };
        }
    case "p":
    case "P":
        {
            const clip = editable ? recall(state, ctx, command.register) : null;
            if (!clip)
                return {};
            remember(state, command, null);
            return put(index, from, clip, key === "P", n);
        }
    case "J":
    case "gJ":
        if (!editable)
            return {};
        remember(state, command, null);
        return joinLines(ctx, pos.line, Math.min(index.count - 1, pos.line + Math.max(n, 2) - 1), key === "J");
    case ".":
        return {
            "repeat": command.count
        };
    case "v":
    case "V":
        return selectSpan(state, index, key === "v" ? "visual" : "visualLine", from, from);
    case "gv":
        return selectAgain(state, index);
    case "*":
    case "#":
        {
            const word = wordUnder(text, pos.col);
            return word ? {
                "cursor": lineStart + word[0],
                "run": key === "*" ? "wordNext" : "wordPrevious",
                "word": text.slice(word[0], word[1])
            } : {};
        }
    case "Ctrl+D":
    case "Ctrl+U":
        return scroll(state, command, ctx, from);
    }
    const run = {
        "u": "undo",
        "Ctrl+R": "redo",
        "/": "find",
        "n": "findNext",
        "N": "findPrevious",
        "gt": command.count > 0 ? "tab" : "nextTab",
        "gT": "previousTab",
        "zz": "viewCenter",
        "zt": "viewTop",
        "zb": "viewBottom"
    }[key];
    return run ? {
        "run": run,
        "count": n
    } : {};
}

function visualCommand(state, command, ctx) {
    const index = ctx.index;
    const key = command.key;
    if (VISUAL_OPERATORS[key]) {
        const expanded = Object.assign({}, command, {
            "op": VISUAL_OPERATORS[key],
            "type": "selection"
        });
        return operateOnSelection(state, expanded, ctx, VISUAL_LINEWISE.includes(key));
    }
    switch (key) {
    case "Esc":
        rememberVisual(state, index);
        return leaveVisual(state, index, state.cursor);
    case "v":
    case "V":
        {
            const mode = key === "v" ? "visual" : "visualLine";
            if (state.mode !== mode)
                return selectSpan(state, index, mode, state.anchor, state.cursor);
            rememberVisual(state, index);
            return leaveVisual(state, index, state.cursor);
        }
    case "o":
    case "O":
        return selectSpan(state, index, state.mode, state.cursor, state.anchor);
    case "gv":
        return selectAgain(state, index);
    case "r":
        {
            if (!ctx.editable)
                return {};
            const range = selectionRange(state, index, false);
            const start = range.lines ? index.startOf(range.start.line) : Motions.offsetOf(index, range.start);
            const end = range.lines ? index.endOf(range.end.line) : Motions.offsetOf(index, range.end);
            remember(state, command, regionOf(state, index));
            rememberVisual(state, index);
            state.mode = "normal";
            return {
                "edit": edit(start, end, ctx.read(start, end).replace(/[\ud800-\udbff][\udc00-\udfff]|[^\n]/g, () => command.char)),
                "cursor": clampedOffset(index, range.start)
            };
        }
    case "p":
    case "P":
        rememberVisual(state, index);
        return putOverSelection(state, ctx, command);
    case "J":
    case "gJ":
        {
            if (!ctx.editable)
                return {};
            const range = selectionRange(state, index, true);
            const first = range.start.line;
            remember(state, command, regionOf(state, index));
            rememberVisual(state, index);
            const action = joinLines(ctx, first, Math.min(index.count - 1, Math.max(range.end.line, first + 1)), key === "J");
            if (action.cursor === undefined)
                return leaveVisual(state, index, state.cursor);
            state.mode = "normal";
            return action;
        }
    case "Ctrl+D":
    case "Ctrl+U":
    case "PageDown":
    case "PageUp":
        return scroll(state, command, ctx, state.cursor);
    case "/":
        return {
            "run": "find"
        };
    case "zz":
    case "zt":
    case "zb":
        return {
            "run": key === "zz" ? "viewCenter" : key === "zt" ? "viewTop" : "viewBottom"
        };
    }
    return {};
}

function selectAgain(state, index) {
    const last = state.lastVisual;
    if (!last)
        return {};
    return selectSpan(state, index, last.mode, clampedOffset(index, last.anchor), clampedOffset(index, last.cursor));
}

// The view moves with the cursor, by half a page or by the count.
function scroll(state, command, ctx, from) {
    const down = command.key === "Ctrl+D" || command.key === "PageDown";
    const page = command.key.startsWith("Page") ? 2 : 1;
    const lines = command.count > 0 ? command.count : Math.max(1, ctx.halfPage) * page;
    const found = Motions.motion(ctx.index, Motions.at(ctx.index, from), {
        "key": down ? "j" : "k",
        "count": lines,
        "op": "",
        "visual": isVisual(state.mode),
        "goal": state.goalAt === from ? state.goal : -1
    });
    if (!found)
        return {};
    return Object.assign(moveTo(state, ctx, from, found), {
        "scroll": down ? lines : -lines
    });
}

// The keyword under or after the cursor as [start, end], or null.
function wordUnder(text, col) {
    while (col < text.length && Motions.classOf(text, col) !== 2)
        col++;
    let start = col;
    let end = col;
    while (start > 0 && Motions.classOf(text, start - 1) === 2)
        start--;
    while (end < text.length && Motions.classOf(text, end) === 2)
        end++;
    return end > start ? [start, end] : null;
}

// The ":" line

const EX_COMMANDS = {
    "w": "save",
    "write": "save",
    "q": "close",
    "quit": "close",
    "q!": "closeForce",
    "quit!": "closeForce",
    "wq": "saveClose",
    "x": "saveClose",
    "u": "undo",
    "undo": "undo",
    "red": "redo",
    "redo": "redo",
    "bn": "nextTab",
    "tabn": "nextTab",
    "bp": "previousTab",
    "tabp": "previousTab",
    "tabnew": "newTab",
    "enew": "newTab",
    "noh": "closeFind",
    "nohlsearch": "closeFind"
};

function exKey(state, key, ctx) {
    if (key === "Esc" || (key === "Backspace" && state.keys.length === 1)) {
        clearPending(state);
        return {};
    }
    if (key === "Backspace") {
        state.keys.pop();
        return {};
    }
    if (key !== "Return") {
        if (key.length <= 2)
            state.keys.push(key);
        return {};
    }
    const line = state.keys.slice(1).join("").trim();
    clearPending(state);
    if (line === "")
        return {};
    if (/^(\d+|\$)$/.test(line)) {
        const target = line === "$" ? ctx.index.count - 1 : Math.max(0, Math.min(ctx.index.count, parseInt(line, 10)) - 1);
        return {
            "cursor": ctx.index.startOf(target) + Motions.firstNonBlank(ctx.index.lineText(target))
        };
    }
    const run = Object.prototype.hasOwnProperty.call(EX_COMMANDS, line) ? EX_COMMANDS[line] : "";
    return run !== "" ? {
        "run": run,
        "count": 1
    } : {
        "run": "unknown",
        "word": line
    };
}

function feed(state, key, ctx) {
    if (key === "")
        return null;
    if (state.mode === "insert")
        return key === "Esc" ? leaveInsert(state, ctx) : null;
    if (isVisual(state.mode) && !visualIntact(state, ctx)) {
        state.mode = "normal";
        clearPending(state);
    }
    const visual = isVisual(state.mode);
    const from = visual ? state.cursor : ctx.cursor;
    // A click while a command waits for its next key drops the command.
    if (state.keys.length > 0 && state.keysAt !== from)
        clearPending(state);
    if (state.keys[0] === ":")
        return exKey(state, key, ctx);
    if (state.keys.length === 0) {
        if (!visual && NATIVE.includes(key))
            return null;
        state.keysAt = from;
        if (key === ":" && !visual) {
            state.keys = [key];
            return {};
        }
    } else if (key === "Esc") {
        clearPending(state);
        return {};
    }
    state.keys.push(key);
    const command = parse(state.keys, visual);
    if (command?.more)
        return {};
    clearPending(state);
    return command ? execute(state, command, ctx) : {};
}

// host: context() answers {index, read, cursor, selectionStart, selectionEnd, editable, indentUnit, indentWidth,
// halfPage, clipboard}, apply(action) carries an action out. False when the key is not Vim's to take.
function press(state, key, host) {
    const action = feed(state, key, host.context());
    if (action === null)
        return false;
    if (action.repeat !== undefined)
        repeatChange(state, host, action.repeat);
    else
        host.apply(action);
    return true;
}
