.pragma library

.import "TextOps.js" as TextOps

// Cursor motions and text objects on a LineIndex, matching Vim's own. A position is {line, col}; `col` may be
// the line length, which stands for the line break. Motions answer {line, col, kind, goal}, or null on failure;
// `kind` is what an operator covers: "exclusive", "inclusive", "lines", or "exact" for neither of Vim's exceptions.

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

function isBlank(text) {
    return /^[ \t]*$/.test(text);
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

function before(a, b) {
    return a.line < b.line || (a.line === b.line && a.col < b.col);
}

function copy(pos) {
    return {
        "line": pos.line,
        "col": pos.col
    };
}

// 0 blank or line break, 1 punctuation, 2 word, as Vim's w, b and e see them.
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

// A WORD ("big") is any run of non-blank characters.
function classAt(index, pos, big) {
    const cls = classOf(index.lineText(pos.line), pos.col);
    return big && cls !== 0 ? 1 : cls;
}

// Steps one character, the line break included: 0 within the line, 1 onto the next line, 2 onto the line
// break, -1 at the end of the text.
function stepForward(index, pos) {
    const text = index.lineText(pos.line);
    if (pos.col < text.length) {
        pos.col = nextCol(text, pos.col);
        return pos.col < text.length ? 0 : 2;
    }
    if (pos.line >= index.count - 1)
        return -1;
    pos.line++;
    pos.col = 0;
    return 1;
}

function stepBack(index, pos) {
    if (pos.col > 0) {
        pos.col = prevCol(index.lineText(pos.line), pos.col);
        return 0;
    }
    if (pos.line === 0)
        return -1;
    pos.line--;
    pos.col = index.lineText(pos.line).length;
    return 1;
}

function onEmptyLine(index, pos) {
    return pos.col === 0 && index.lineText(pos.line).length === 0;
}

// Leaves the run of `cls` in one direction; false when the text ends first.
function skipClass(index, pos, cls, big, step) {
    while (classAt(index, pos, big) === cls) {
        if (step(index, pos) === -1)
            return false;
    }
    return true;
}

// As in Vim, an empty line counts as a word. `stay` keeps the last step on its line, for an operator.
function wordForward(index, pos, count, big, stay) {
    for (let left = count - 1; left >= 0; left--) {
        const cls = classAt(index, pos, big);
        const lastLine = pos.line === index.count - 1;
        const stop = stay && left === 0;
        const first = stepForward(index, pos);
        if (first === -1 || (first >= 1 && (lastLine || stop)))
            return;
        while (cls !== 0 && classAt(index, pos, big) === cls) {
            const moved = stepForward(index, pos);
            if (moved === -1 || (moved >= 1 && stop))
                return;
        }
        while (classAt(index, pos, big) === 0 && !onEmptyLine(index, pos)) {
            const moved = stepForward(index, pos);
            if (moved === -1 || (moved >= 1 && stop))
                return;
        }
    }
}

// `stay` lets the first step end where it is when already at a word's end.
function wordEnd(index, pos, count, big, stay) {
    for (let i = 0; i < count; i++) {
        const cls = classAt(index, pos, big);
        if (stepForward(index, pos) === -1)
            return;
        if (cls !== 0 && classAt(index, pos, big) === cls) {
            skipClass(index, pos, cls, big, stepForward);
        } else if (!stay || i > 0 || cls === 0) {
            if (!skipClass(index, pos, 0, big, stepForward))
                return;
            skipClass(index, pos, classAt(index, pos, big), big, stepForward);
        }
        stepBack(index, pos);
    }
}

// False when a step starts at the beginning of the text already.
function wordBackward(index, pos, count, big) {
    for (let i = 0; i < count; i++) {
        if (stepBack(index, pos) === -1)
            return false;
        while (classAt(index, pos, big) === 0 && !onEmptyLine(index, pos)) {
            if (stepBack(index, pos) === -1)
                return true;
        }
        if (onEmptyLine(index, pos))
            continue;
        if (!skipClass(index, pos, classAt(index, pos, big), big, stepBack))
            return true;
        stepForward(index, pos);
    }
    return true;
}

function wordEndBackward(index, pos, count, big) {
    for (let i = 0; i < count; i++) {
        const cls = classAt(index, pos, big);
        if (stepBack(index, pos) === -1)
            return false;
        if (cls !== 0 && !skipClass(index, pos, cls, big, stepBack))
            return true;
        while (classAt(index, pos, big) === 0 && !onEmptyLine(index, pos)) {
            if (stepBack(index, pos) === -1)
                return true;
        }
    }
    return true;
}

// The column f, F, t or T reaches, or -1. `skip` moves a repeated t or T past the character it stopped at.
function findChar(text, col, key, char, count, skip) {
    const forward = key === "f" || key === "t";
    const till = key === "t" || key === "T";
    let from = forward ? nextCol(text, col) : col - 1;
    if (till && skip && text.startsWith(char, forward ? from : from - char.length + 1))
        from += forward ? char.length : -char.length;
    let found = -1;
    for (let i = 0; i < count; i++) {
        if (!forward && from < 0)
            return -1;
        found = forward ? text.indexOf(char, from) : text.lastIndexOf(char, from - char.length + 1);
        if (found < 0)
            return -1;
        from = forward ? found + char.length : found - 1;
    }
    if (!till)
        return found;
    return forward ? prevCol(text, found) : found + char.length;
}

// The nearest `open` or `close` from `pos` in one direction that its partner does not cancel, or null.
function findUnmatched(index, pos, open, close, forward, includeHere) {
    const wanted = forward ? close : open;
    const partner = forward ? open : close;
    let depth = 0;
    let col = pos.col + (includeHere ? 0 : forward ? 1 : -1);
    for (let line = pos.line; line >= 0 && line < index.count; line += forward ? 1 : -1) {
        const text = index.lineText(line);
        if (line !== pos.line)
            col = forward ? 0 : text.length - 1;
        for (; forward ? col < text.length : col >= 0; col += forward ? 1 : -1) {
            const c = text[col];
            if (c === partner) {
                depth++;
            } else if (c === wanted) {
                if (depth === 0)
                    return {
                        "line": line,
                        "col": col
                    };
                depth--;
            }
        }
    }
    return null;
}

const PAIRS = ["()", "[]", "{}"];

function matchBracket(index, pos) {
    const text = index.lineText(pos.line);
    for (let col = pos.col; col < text.length; col++) {
        const pair = PAIRS.find(entry => entry.includes(text[col]));
        if (!pair)
            continue;
        return findUnmatched(index, {
            "line": pos.line,
            "col": col
        }, pair[0], pair[1], text[col] === pair[0], false);
    }
    return null;
}

// The empty line that ends the paragraph; null when `count` runs past the text.
function paragraphLine(index, line, count, step) {
    for (let left = count - 1; left >= 0; left--) {
        let inside = index.lineText(line) !== "";
        for (;;) {
            if (line + step < 0 || line + step >= index.count) {
                if (left > 0)
                    return -1;
                break;
            }
            line += step;
            if (index.lineText(line) !== "")
                inside = true;
            else if (inside)
                break;
        }
    }
    return line;
}

const NAMES = {
    "Left": "h",
    "Right": "l",
    "Up": "k",
    "Down": "j",
    "Home": "0",
    "End": "$"
};
const PLAIN = ["h", "j", "k", "l", "w", "W", "b", "B", "e", "E", "ge", "gE", "0", "^", "$", "_", "+", "-", "|", "Return", "Backspace", " ", "G", "gg", ";", ",", "%", "{", "}"];
const WITH_CHAR = ["f", "F", "t", "T"];

function isMotion(key) {
    return PLAIN.includes(key) || NAMES[key] !== undefined;
}

function takesChar(key) {
    return WITH_CHAR.includes(key);
}

// request: {key, char, count, op, visual, goal, find}. `count` is 0 when none was typed, `op` the operator
// waiting for the motion or "", `goal` the column j and k aim for or -1, `find` the last f, F, t or T.
function motion(index, from, request) {
    const key = NAMES[request.key] ?? request.key;
    const n = Math.max(1, request.count);
    const op = request.op;
    const text = index.lineText(from.line);
    const last = index.count - 1;
    const pos = copy(from);
    const exclusive = (line, col) => result(line, col, "exclusive");
    const inclusive = (line, col) => result(line, col, "inclusive");
    const lines = line => result(line, firstNonBlank(index.lineText(line)), "lines");
    switch (key) {
    case "h":
        if (pos.col === 0)
            return null;
        for (let i = 0; i < n && pos.col > 0; i++)
            pos.col = prevCol(text, pos.col);
        return exclusive(pos.line, pos.col);
    case "l":
        {
            const limit = op !== "" || request.visual ? text.length : lastCol(text);
            for (let i = 0; i < n && pos.col < limit; i++)
                pos.col = nextCol(text, pos.col);
            return exclusive(pos.line, pos.col);
        }
    case "Backspace":
        for (let i = 0; i < n; i++) {
            if (pos.col > 0) {
                pos.col = prevCol(index.lineText(pos.line), pos.col);
            } else if (pos.line > 0) {
                pos.line--;
                pos.col = op !== "" ? index.lineText(pos.line).length : lastCol(index.lineText(pos.line));
            }
        }
        return result(pos.line, pos.col, "exact");
    case " ":
        for (let i = 0; i < n; i++) {
            const current = index.lineText(pos.line);
            if (pos.col < (op !== "" && i === n - 1 ? current.length : lastCol(current))) {
                pos.col = nextCol(current, pos.col);
            } else if (pos.line < last) {
                pos.line++;
                pos.col = 0;
            }
        }
        return exclusive(pos.line, pos.col);
    case "j":
    case "k":
        {
            const line = Math.max(0, Math.min(last, pos.line + (key === "j" ? n : -n)));
            if (line === pos.line)
                return null;
            const goal = request.goal >= 0 ? request.goal : pos.col;
            const target = index.lineText(line);
            // A selection takes the line break with it where the line is too short.
            const col = request.visual && goal >= target.length ? target.length : snapCol(target, goal);
            const found = result(line, col, "lines");
            found.goal = goal;
            return found;
        }
    case "0":
        return exclusive(pos.line, 0);
    case "^":
        return exclusive(pos.line, firstNonBlank(text));
    case "|":
        return exclusive(pos.line, snapCol(text, n - 1));
    case "$":
        {
            const line = Math.min(last, pos.line + n - 1);
            if (n > 1 && line === pos.line)
                return null;
            const found = inclusive(line, request.visual ? index.lineText(line).length : lastCol(index.lineText(line)));
            found.goal = Infinity;
            return found;
        }
    case "_":
        return n === 1 || pos.line < last ? lines(Math.min(last, pos.line + n - 1)) : null;
    case "+":
    case "Return":
        return pos.line < last ? lines(Math.min(last, pos.line + n)) : null;
    case "-":
        return pos.line > 0 ? lines(Math.max(0, pos.line - n)) : null;
    case "gg":
        return lines(Math.min(last, n - 1));
    case "G":
        return lines(request.count > 0 ? Math.min(last, n - 1) : last);
    case "w":
    case "W":
        // cw stops at the word's end, unless it starts on a blank.
        if (op === "c" && classOf(text, pos.col) !== 0) {
            wordEnd(index, pos, n, key === "W", true);
            return inclusive(pos.line, pos.col);
        }
        wordForward(index, pos, n, key === "W", op !== "");
        return exclusive(pos.line, pos.col);
    case "e":
    case "E":
        wordEnd(index, pos, n, key === "E", false);
        return inclusive(pos.line, pos.col);
    case "b":
    case "B":
        return wordBackward(index, pos, n, key === "B") || op === "" ? exclusive(pos.line, pos.col) : null;
    case "ge":
    case "gE":
        return wordEndBackward(index, pos, n, key === "gE") || op === "" ? inclusive(pos.line, pos.col) : null;
    case "f":
    case "F":
    case "t":
    case "T":
        return charMotion(text, pos, key, request.char, n, false);
    case ";":
    case ",":
        {
            const find = request.find;
            if (!find)
                return null;
            const swapped = find.key === find.key.toLowerCase() ? find.key.toUpperCase() : find.key.toLowerCase();
            return charMotion(text, pos, key === ";" ? find.key : swapped, find.char, n, true);
        }
    case "%":
        {
            if (request.count > 0)
                return request.count <= 100 ? lines(Math.max(0, Math.floor((request.count * index.count + 99) / 100) - 1)) : null;
            const found = matchBracket(index, pos);
            return found ? inclusive(found.line, found.col) : null;
        }
    case "{":
    case "}":
        {
            const line = paragraphLine(index, pos.line, n, key === "}" ? 1 : -1);
            if (line < 0)
                return null;
            const target = index.lineText(line);
            return key === "}" && line === last && target !== "" ? inclusive(line, lastCol(target)) : exclusive(line, 0);
        }
    }
    return null;
}

function result(line, col, kind) {
    return {
        "line": line,
        "col": col,
        "kind": kind,
        "goal": -1
    };
}

function charMotion(text, pos, key, char, count, repeated) {
    const col = findChar(text, pos.col, key, char, count, repeated);
    if (col < 0)
        return null;
    return result(pos.line, col, key === "f" || key === "t" ? "inclusive" : "exclusive");
}

// Text objects answer {start, end, lines}: positions with `end` left out, or whole lines [start.line, end.line].

const BRACKET_KEYS = {
    "(": "()",
    ")": "()",
    "b": "()",
    "[": "[]",
    "]": "[]",
    "{": "{}",
    "}": "{}",
    "B": "{}",
    "<": "<>",
    ">": "<>"
};
const QUOTES = ["\"", "'", "`"];

function isObject(key) {
    return key === "w" || key === "W" || key === "p" || QUOTES.includes(key) || BRACKET_KEYS[key] !== undefined;
}

function textObject(index, from, around, key, count) {
    if (key === "w" || key === "W")
        return wordObject(index, from, around, key === "W", count);
    if (key === "p")
        return paragraphObject(index, from, around, count);
    if (QUOTES.includes(key))
        return quoteObject(index, from, around, key, count);
    return bracketObject(index, from, around, BRACKET_KEYS[key], count);
}

function wordObject(index, from, around, big, count) {
    const text = index.lineText(from.line);
    const cls = col => {
        const found = classOf(text, col);
        return big && found !== 0 ? 1 : found;
    };
    const runEnd = col => {
        const kind = cls(col);
        while (col < text.length && cls(col) === kind)
            col++;
        return col;
    };
    if (text === "")
        return {
            "start": copy(from),
            "end": copy(from),
            "lines": false
        };
    let start = from.col;
    while (start > 0 && cls(start - 1) === cls(from.col))
        start--;
    let end = start;
    const blankFirst = cls(start) === 0;
    for (let i = 0; i < count; i++) {
        if (end >= text.length)
            return null;
        end = runEnd(end);
        if (!around)
            continue;
        if (end >= text.length && blankFirst)
            return null;
        if (end < text.length && (blankFirst || cls(end) === 0))
            end = runEnd(end);
    }
    // Without a blank after it, the word takes the one before, but never the line's indentation.
    if (around && !blankFirst && cls(end - 1) !== 0) {
        let lead = start;
        while (lead > 0 && cls(lead - 1) === 0)
            lead--;
        if (lead > 0)
            start = lead;
    }
    return {
        "start": {
            "line": from.line,
            "col": start
        },
        "end": {
            "line": from.line,
            "col": end
        },
        "lines": false
    };
}

function paragraphObject(index, from, around, count) {
    const blank = line => isBlank(index.lineText(line));
    const last = index.count - 1;
    const blankFirst = blank(from.line);
    let start = from.line;
    while (start > 0 && blank(start - 1) === blankFirst)
        start--;
    let end = start - 1;
    const extend = kind => {
        while (end < last && blank(end + 1) === kind)
            end++;
    };
    for (let i = 0; i < count; i++) {
        if (end >= last)
            return null;
        extend(blank(end + 1));
        if (!around)
            continue;
        if (end >= last && blankFirst)
            return null;
        extend(!blankFirst);
    }
    if (around && !blankFirst && !blank(end))
        while (start > 0 && blank(start - 1))
            start--;
    return {
        "start": {
            "line": start,
            "col": 0
        },
        "end": {
            "line": end,
            "col": 0
        },
        "lines": true
    };
}

// An opening quote may follow a backslash; a closing one may not.
function nextQuote(text, col, quote, closing) {
    for (; col < text.length; col++) {
        if (closing && text[col] === "\\")
            col++;
        else if (text[col] === quote)
            return col;
    }
    return -1;
}

function previousQuote(text, col, quote) {
    while (--col >= 0) {
        if (text[col] !== quote)
            continue;
        let escapes = 0;
        while (text[col - 1 - escapes] === "\\")
            escapes++;
        if (escapes % 2 === 0)
            return col;
        col -= escapes;
    }
    return -1;
}

function quoteObject(index, from, around, quote, count) {
    const text = index.lineText(from.line);
    let open = -1;
    let close = -1;
    if (text[from.col] === quote) {
        // On a quote, counting from the line start tells whether it opens or closes.
        do {
            open = nextQuote(text, close + 1, quote, false);
            close = open >= 0 ? nextQuote(text, open + 1, quote, true) : -1;
            if (open < 0 || close < 0 || open > from.col)
                return null;
        } while (close < from.col);
    } else {
        open = previousQuote(text, from.col, quote);
        if (open < 0)
            open = nextQuote(text, from.col, quote, false);
        close = open >= 0 ? nextQuote(text, open + 1, quote, true) : -1;
        if (close < 0)
            return null;
    }
    let start = open + 1;
    let end = close;
    if (around || count > 1) {
        start = open;
        end = close + 1;
    }
    if (around) {
        if (classOf(text, end) === 0 && end < text.length)
            while (end < text.length && classOf(text, end) === 0)
                end++;
        else
            while (start > 0 && classOf(text, start - 1) === 0)
                start--;
    }
    return {
        "start": {
            "line": from.line,
            "col": start
        },
        "end": {
            "line": from.line,
            "col": end
        },
        "lines": false
    };
}

function nextBracket(index, from, open) {
    for (let line = from.line; line < index.count; line++) {
        const col = index.lineText(line).indexOf(open, line === from.line ? from.col : 0);
        if (col >= 0)
            return {
                "line": line,
                "col": col
            };
    }
    return null;
}

function bracketObject(index, from, around, pair, count) {
    let open = copy(from);
    const onClose = index.lineText(from.line)[from.col] === pair[1];
    for (let i = 0; i < count && open; i++)
        open = findUnmatched(index, open, pair[0], pair[1], false, i === 0 && !onClose);
    // Outside any, the next one after the cursor counts.
    if (!open && count === 1 && pair !== "<>")
        open = nextBracket(index, from, pair[0]);
    const close = open ? findUnmatched(index, open, pair[0], pair[1], true, false) : null;
    if (!close)
        return null;
    if (around) {
        close.col++;
        return {
            "start": open,
            "end": close,
            "lines": false
        };
    }
    const start = {
        "line": open.line,
        "col": open.col + 1
    };
    // The body of a block on its own lines leaves both brackets' lines alone.
    if (start.col >= index.lineText(start.line).length && start.line < close.line) {
        start.line++;
        start.col = 0;
    }
    if (isBlank(index.lineText(close.line).slice(0, close.col)) && close.line > open.line)
        close.col = 0;
    return {
        "start": start,
        "end": before(close, start) ? copy(start) : close,
        "lines": false
    };
}
