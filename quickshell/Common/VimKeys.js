.pragma library

.import "TextOps.js" as TextOps

// A light Vim normal mode, not full Vim. feed() returns null for a key it does not take, or an action
// applied in order: yank, edit (one undo step), select or cursor, run.

var MAX_COUNT = 9999;

function create(mode) {
    return {
        "mode": mode || "normal",
        "pending": "",
        "count": "",
        "anchor": 0,
        "cursor": 0,
        "goal": -1,
        "goalAt": -1
    };
}

function reset(state, mode) {
    state.mode = mode;
    clearPending(state);
    state.goal = -1;
    state.goalAt = -1;
}

function clearPending(state) {
    state.pending = "";
    state.count = "";
}

function isVisual(mode) {
    return mode === "visual" || mode === "visualLine";
}

function isHigh(code) {
    return code >= 0xd800 && code <= 0xdbff;
}

function isLow(code) {
    return code >= 0xdc00 && code <= 0xdfff;
}

// Columns step over a surrogate pair as one character.
function nextCol(text, col) {
    return col + (isHigh(text.charCodeAt(col)) && isLow(text.charCodeAt(col + 1)) ? 2 : 1);
}

function prevCol(text, col) {
    return col - (col >= 2 && isLow(text.charCodeAt(col - 1)) && isHigh(text.charCodeAt(col - 2)) ? 2 : 1);
}

function lastCol(text) {
    return text.length > 0 ? prevCol(text, text.length) : 0;
}

function snapCol(text, col) {
    const clamped = Math.max(0, Math.min(col, lastCol(text)));
    return clamped > 0 && isLow(text.charCodeAt(clamped)) && isHigh(text.charCodeAt(clamped - 1)) ? clamped - 1 : clamped;
}

function firstNonBlank(text) {
    const lead = TextOps.leadingWhitespace(text).length;
    return lead < text.length ? lead : lastCol(text);
}

// 0 blank, 1 punctuation, 2 word, as Vim's w, b and e see them.
function classOf(text, col) {
    if (col >= text.length)
        return 0;
    const code = text.charCodeAt(col);
    if (code === 32 || code === 9 || code === 0xa0 || code === 0x3000)
        return 0;
    if ((code >= 48 && code <= 57) || (code >= 65 && code <= 90) || (code >= 97 && code <= 122) || code === 95)
        return 2;
    if (code < 0xc0 || code === 0xd7 || code === 0xf7 || (code >= 0x2000 && code <= 0x206f) || (code >= 0x3000 && code <= 0x303f) || isHigh(code) || isLow(code))
        return 1;
    return 2;
}

function at(index, offset) {
    const line = index.lineAt(offset);
    return {
        "line": line,
        "col": offset - index.startOf(line)
    };
}

function offsetOf(index, pos) {
    return index.startOf(pos.line) + pos.col;
}

// As in Vim, an empty line counts as a word.
function wordForward(index, line, col, count) {
    for (let i = 0; i < count; i++) {
        let text = index.lineText(line);
        const cls = classOf(text, col);
        if (cls !== 0)
            while (col < text.length && classOf(text, col) === cls)
                col++;
        for (;;) {
            while (col < text.length && classOf(text, col) === 0)
                col++;
            if (col < text.length)
                break;
            if (line >= index.count - 1)
                return {
                    "line": line,
                    "col": lastCol(text)
                };
            line++;
            col = 0;
            text = index.lineText(line);
            if (text.length === 0)
                break;
        }
    }
    return {
        "line": line,
        "col": col
    };
}

function wordEnd(index, line, col, count) {
    for (let i = 0; i < count; i++) {
        let text = index.lineText(line);
        col = nextCol(text, col);
        for (;;) {
            while (col < text.length && classOf(text, col) === 0)
                col++;
            if (col < text.length)
                break;
            if (line >= index.count - 1)
                return {
                    "line": line,
                    "col": lastCol(text)
                };
            line++;
            col = 0;
            text = index.lineText(line);
        }
        const cls = classOf(text, col);
        while (col + 1 < text.length && classOf(text, col + 1) === cls)
            col++;
    }
    return {
        "line": line,
        "col": col
    };
}

// As in Vim, an empty line counts as a word.
function wordBackward(index, line, col, count) {
    for (let i = 0; i < count; i++) {
        let text = index.lineText(line);
        for (;;) {
            if (col > 0) {
                col--;
                if (classOf(text, col) !== 0)
                    break;
                continue;
            }
            if (line === 0)
                return {
                    "line": 0,
                    "col": 0
                };
            line--;
            text = index.lineText(line);
            col = text.length;
            if (text.length === 0)
                break;
        }
        if (text.length === 0)
            continue;
        const cls = classOf(text, col);
        while (col > 0 && classOf(text, col - 1) === cls)
            col--;
    }
    return {
        "line": line,
        "col": col
    };
}

// -1 when the key is not a motion.
function motion(state, key, index, from, n, hasCount) {
    const here = at(index, from);
    const text = index.lineText(here.line);
    let line = here.line;
    let col = here.col;
    let goal = -1;
    switch (key) {
    case "h":
        for (let i = 0; i < n && col > 0; i++)
            col = prevCol(text, col);
        break;
    case "l":
        for (let i = 0; i < n && col < lastCol(text); i++)
            col = nextCol(text, col);
        break;
    case "Backspace":
        for (let i = 0; i < n; i++) {
            if (col > 0) {
                col = prevCol(index.lineText(line), col);
            } else if (line > 0) {
                line--;
                col = lastCol(index.lineText(line));
            }
        }
        break;
    case " ":
        for (let i = 0; i < n; i++) {
            const current = index.lineText(line);
            if (col < lastCol(current)) {
                col = nextCol(current, col);
            } else if (line < index.count - 1) {
                line++;
                col = 0;
            }
        }
        break;
    case "j":
    case "k":
        goal = state.goalAt === from && state.goal >= 0 ? state.goal : col;
        line = Math.max(0, Math.min(index.count - 1, line + (key === "j" ? n : -n)));
        col = goal === Infinity ? lastCol(index.lineText(line)) : snapCol(index.lineText(line), goal);
        break;
    case "0":
        col = 0;
        break;
    case "^":
        col = firstNonBlank(text);
        break;
    case "$":
        line = Math.min(index.count - 1, line + n - 1);
        col = lastCol(index.lineText(line));
        goal = Infinity;
        break;
    case "Return":
        line = Math.min(index.count - 1, line + n);
        col = firstNonBlank(index.lineText(line));
        break;
    case "G":
        line = hasCount ? Math.min(index.count - 1, n - 1) : index.count - 1;
        col = firstNonBlank(index.lineText(line));
        break;
    case "w":
    case "e":
    case "b":
        {
            const pos = key === "w" ? wordForward(index, line, col, n) : key === "e" ? wordEnd(index, line, col, n) : wordBackward(index, line, col, n);
            line = pos.line;
            col = snapCol(index.lineText(line), pos.col);
        }
        break;
    default:
        return -1;
    }
    const to = index.startOf(line) + col;
    state.goal = goal;
    state.goalAt = goal >= 0 ? to : -1;
    return to;
}

function visualBounds(state, index) {
    const low = Math.min(state.anchor, state.cursor);
    const high = Math.max(state.anchor, state.cursor);
    if (state.mode === "visualLine") {
        const last = index.lineAt(high);
        return [index.startOf(index.lineAt(low)), last < index.count - 1 ? index.startOf(last + 1) : index.endOf(last)];
    }
    const pos = at(index, high);
    const text = index.lineText(pos.line);
    const end = index.startOf(pos.line) + (pos.col < text.length ? nextCol(text, pos.col) : pos.col + 1);
    return [low, Math.min(index.length, end)];
}

function visualSelection(state, index) {
    const bounds = visualBounds(state, index);
    return state.cursor < state.anchor ? [bounds[1], bounds[0]] : bounds;
}

function enterVisual(state, mode, index, from) {
    state.mode = mode;
    state.anchor = from;
    state.cursor = from;
    return {
        "select": visualSelection(state, index)
    };
}

function enterInsert(state, cursor) {
    state.mode = "insert";
    state.goal = -1;
    state.goalAt = -1;
    return {
        "cursor": cursor
    };
}

function leaveVisual(state, cursor) {
    state.mode = "normal";
    return {
        "cursor": cursor
    };
}

function deleteLines(index, read, first, last) {
    const yank = read(index.startOf(first), index.endOf(last)) + "\n";
    if (last < index.count - 1) {
        const start = index.startOf(first);
        return {
            "yank": yank,
            "edit": edit(start, index.startOf(last + 1), ""),
            "cursor": start + firstNonBlank(index.lineText(last + 1))
        };
    }
    if (first > 0)
        return {
            "yank": yank,
            "edit": edit(index.endOf(first - 1), index.endOf(last), ""),
            "cursor": index.startOf(first - 1) + firstNonBlank(index.lineText(first - 1))
        };
    return {
        "yank": yank,
        "edit": edit(0, index.length, ""),
        "cursor": 0
    };
}

function yankLines(index, read, first, last) {
    return read(index.startOf(first), index.endOf(last)) + "\n";
}

function deleteRange(index, read, start, end) {
    const first = at(index, start);
    const last = at(index, end);
    const left = index.lineText(first.line).slice(0, first.col) + index.lineText(last.line).slice(last.col);
    return {
        "yank": read(start, end),
        "edit": edit(start, end, ""),
        "cursor": index.startOf(first.line) + Math.min(first.col, lastCol(left))
    };
}

function joinLines(index, read, first, last) {
    if (last <= first)
        return {};
    const lines = TextOps.readLines(index, read, first, last);
    if (!lines)
        return {};
    const joined = TextOps.joinLines(lines);
    const head = TextOps.joinLines(lines.slice(0, -1)).replace(/[ \t]+$/, "");
    const start = index.startOf(first);
    return {
        "edit": edit(start, index.endOf(last), joined),
        "cursor": start + Math.min(head.length, lastCol(joined))
    };
}

function reindent(index, read, first, last, adding, ctx) {
    const plan = TextOps.reindentPlan(index, read, index.startOf(first), index.endOf(last), adding, ctx.indentUnit, ctx.indentWidth);
    if (!plan)
        return {};
    const newline = plan.text.indexOf("\n");
    return {
        "edit": edit(plan.start, plan.end, plan.text),
        "cursor": plan.start + firstNonBlank(newline < 0 ? plan.text : plan.text.substring(0, newline))
    };
}

// Text ending in a line break goes in as whole lines.
function put(index, from, clip, before, n) {
    const text = String(clip ?? "").replace(/\r\n?/g, "\n");
    if (text === "")
        return {};
    const pos = at(index, from);
    const lineStart = index.startOf(pos.line);
    if (text.endsWith("\n")) {
        const block = text.repeat(n);
        const head = text.substring(0, text.indexOf("\n"));
        if (before)
            return {
                "edit": edit(lineStart, lineStart, block),
                "cursor": lineStart + firstNonBlank(head)
            };
        if (pos.line < index.count - 1) {
            const start = index.startOf(pos.line + 1);
            return {
                "edit": edit(start, start, block),
                "cursor": start + firstNonBlank(head)
            };
        }
        const end = index.endOf(pos.line);
        return {
            "edit": edit(end, end, "\n" + block.slice(0, -1)),
            "cursor": end + 1 + firstNonBlank(head)
        };
    }
    const line = index.lineText(pos.line);
    const block = text.repeat(n);
    const start = before || pos.col >= line.length ? from : lineStart + nextCol(line, pos.col);
    return {
        "edit": edit(start, start, block),
        "cursor": start + prevCol(block, block.length)
    };
}

function edit(start, end, text) {
    return {
        "start": start,
        "end": end,
        "text": text
    };
}

function pendingKey(state, combo, ctx, from, n, hasCount, visual) {
    const index = ctx.index;
    const line = index.lineAt(from);
    const last = Math.min(index.count - 1, line + n - 1);
    switch (combo) {
    case "gg":
        {
            const target = hasCount ? Math.min(index.count - 1, n - 1) : 0;
            state.goal = -1;
            state.goalAt = -1;
            return moved(state, index, index.startOf(target) + firstNonBlank(index.lineText(target)));
        }
    }
    if (visual)
        return {};
    switch (combo) {
    case "gt":
        return {
            "run": hasCount ? "tab" : "nextTab",
            "count": n
        };
    case "gT":
        return {
            "run": "previousTab",
            "count": n
        };
    case "dd":
        return ctx.editable ? deleteLines(index, ctx.read, line, last) : {};
    case "yy":
        return {
            "yank": yankLines(index, ctx.read, line, last)
        };
    case ">>":
    case "<<":
        return ctx.editable ? reindent(index, ctx.read, line, last, combo === ">>", ctx) : {};
    }
    return {};
}

function moved(state, index, to) {
    if (!isVisual(state.mode))
        return {
            "cursor": to
        };
    state.cursor = to;
    return {
        "select": visualSelection(state, index)
    };
}

function normalKey(state, key, ctx, from, n, hasCount) {
    const index = ctx.index;
    const pos = at(index, from);
    const text = index.lineText(pos.line);
    const lineStart = index.startOf(pos.line);
    state.goal = -1;
    state.goalAt = -1;
    switch (key) {
    case "g":
    case "d":
    case "y":
    case ">":
    case "<":
        state.pending = key;
        state.count = hasCount ? String(n) : "";
        return {};
    case "i":
        return enterInsert(state, from);
    case "a":
        return enterInsert(state, pos.col < text.length ? lineStart + nextCol(text, pos.col) : from);
    case "I":
        return enterInsert(state, lineStart + TextOps.leadingWhitespace(text).length);
    case "A":
        return enterInsert(state, lineStart + text.length);
    case "o":
    case "O":
        {
            if (!ctx.editable)
                return {};
            const indent = ctx.read(lineStart, lineStart + TextOps.leadingWhitespace(text).length);
            const below = key === "o";
            const start = below ? lineStart + text.length : lineStart;
            const action = enterInsert(state, below ? start + 1 + indent.length : start + indent.length);
            action.edit = edit(start, start, below ? "\n" + indent : indent + "\n");
            return action;
        }
    case "x":
    case "Delete":
        {
            if (!ctx.editable || pos.col >= text.length)
                return {};
            let end = pos.col;
            for (let i = 0; i < n && end < text.length; i++)
                end = nextCol(text, end);
            return deleteRange(index, ctx.read, from, lineStart + end);
        }
    case "p":
    case "P":
        return ctx.editable ? put(index, from, ctx.clipboard(), key === "P", n) : {};
    case "u":
        return {
            "run": "undo",
            "count": n
        };
    case "Ctrl+R":
        return {
            "run": "redo",
            "count": n
        };
    case "J":
        return ctx.editable ? joinLines(index, ctx.read, pos.line, Math.min(index.count - 1, pos.line + Math.max(n, 2) - 1)) : {};
    case "v":
        return enterVisual(state, "visual", index, from);
    case "V":
        return enterVisual(state, "visualLine", index, from);
    case "/":
        return {
            "run": "find"
        };
    case "n":
        return {
            "run": "findNext"
        };
    case "N":
        return {
            "run": "findPrevious"
        };
    }
    return {};
}

function visualKey(state, key, ctx) {
    const index = ctx.index;
    const bounds = visualBounds(state, index);
    const linewise = state.mode === "visualLine";
    const low = Math.min(state.anchor, state.cursor);
    const first = index.lineAt(low);
    const last = index.lineAt(Math.max(state.anchor, state.cursor));
    switch (key) {
    case "Esc":
        return leaveVisual(state, state.cursor);
    case "v":
    case "V":
        {
            const mode = key === "v" ? "visual" : "visualLine";
            if (state.mode === mode)
                return leaveVisual(state, state.cursor);
            state.mode = mode;
            return {
                "select": visualSelection(state, index)
            };
        }
    case "y":
        {
            const action = leaveVisual(state, low);
            action.yank = linewise ? yankLines(index, ctx.read, first, last) : ctx.read(bounds[0], bounds[1]);
            return action;
        }
    case "d":
    case "x":
    case "Delete":
        if (!ctx.editable)
            return {};
        state.mode = "normal";
        return linewise ? deleteLines(index, ctx.read, first, last) : deleteRange(index, ctx.read, bounds[0], bounds[1]);
    case "c":
        {
            if (!ctx.editable)
                return {};
            const action = enterInsert(state, linewise ? index.startOf(first) : bounds[0]);
            action.yank = linewise ? yankLines(index, ctx.read, first, last) : ctx.read(bounds[0], bounds[1]);
            action.edit = linewise ? edit(index.startOf(first), index.endOf(last), "") : edit(bounds[0], bounds[1], "");
            return action;
        }
    case ">":
    case "<":
        {
            if (!ctx.editable)
                return {};
            const action = reindent(index, ctx.read, first, last, key === ">", ctx);
            if (action.cursor === undefined)
                return leaveVisual(state, state.cursor);
            state.mode = "normal";
            return action;
        }
    case "J":
        {
            if (!ctx.editable)
                return {};
            const action = joinLines(index, ctx.read, first, Math.min(index.count - 1, Math.max(last, first + 1)));
            if (action.cursor === undefined)
                return leaveVisual(state, state.cursor);
            state.mode = "normal";
            return action;
        }
    }
    return {};
}

// The selection is still the one this mode drew; a click or an outside edit ends the visual mode.
function visualIntact(state, ctx) {
    if (state.anchor < 0 || state.cursor < 0 || state.anchor > ctx.index.length || state.cursor > ctx.index.length)
        return false;
    const bounds = visualBounds(state, ctx.index);
    return ctx.selectionStart === bounds[0] && ctx.selectionEnd === bounds[1];
}

function feed(state, key, ctx) {
    if (key === "")
        return null;
    const index = ctx.index;
    if (state.mode === "insert") {
        if (key !== "Esc")
            return null;
        state.mode = "normal";
        clearPending(state);
        const pos = at(index, ctx.cursor);
        const text = index.lineText(pos.line);
        // Leaving insert steps back onto the character just typed.
        return {
            "cursor": index.startOf(pos.line) + Math.min(pos.col > 0 ? prevCol(text, pos.col) : 0, lastCol(text))
        };
    }
    if (isVisual(state.mode) && !visualIntact(state, ctx))
        state.mode = "normal";
    const visual = isVisual(state.mode);
    if (state.pending === "" && (/^[1-9]$/.test(key) || (key === "0" && state.count !== ""))) {
        if (state.count.length < String(MAX_COUNT).length)
            state.count += key;
        return {};
    }
    const hasCount = state.count !== "";
    const n = hasCount ? Math.max(1, Math.min(MAX_COUNT, parseInt(state.count, 10))) : 1;
    const pending = state.pending;
    clearPending(state);
    const from = visual ? state.cursor : ctx.cursor;
    if (pending !== "")
        return pendingKey(state, pending + key, ctx, from, n, hasCount, visual);
    if (visual && key === "g") {
        state.pending = key;
        state.count = hasCount ? String(n) : "";
        return {};
    }
    const to = motion(state, key, index, from, n, hasCount);
    if (to >= 0)
        return moved(state, index, to);
    return visual ? visualKey(state, key, ctx) : normalKey(state, key, ctx, from, n, hasCount);
}
