import assert from "node:assert/strict";
import test from "node:test";
import { load } from "./load.mjs";

const vim = load("../Common/VimKeys.js");
const { create } = load("../Common/LineIndex.js");

const NAMES = {
    "<Esc>": "Esc", "<BS>": "Backspace", "<Del>": "Delete", "<CR>": "Return", "<Tab>": "Tab", "<C-r>": "Ctrl+R",
    "<C-d>": "Ctrl+D", "<C-u>": "Ctrl+U", "<Down>": "Down", "<Right>": "Right", "<lt>": "<"
};

// Feeds keys like "3dd<Esc>" to a document written with "|" at the cursor, applying each action the way the
// editor does and typing the keys insert mode passes on. `shown` puts the cursor back as "|", or the selection
// as "[" ... "]".
function session(marked, mode = "normal", options = {}) {
    let cursor = marked.indexOf("|");
    let text = marked.replace("|", "");
    let selection = [cursor, cursor];
    const state = vim.create(mode, options.memory);
    const result = { clip: options.clip ?? "", runs: [], words: [], passed: [], edits: 0, scrolled: 0 };
    const host = {
        context: () => ({
            index: create(text),
            read: (start, end) => text.slice(start, end),
            cursor: cursor,
            selectionStart: Math.min(...selection),
            selectionEnd: Math.max(...selection),
            editable: options.editable ?? true,
            indentUnit: "    ",
            indentWidth: 4,
            halfPage: 2,
            clipboard: () => result.clip
        }),
        apply: action => {
            if (action.yank !== undefined)
                result.clip = action.yank;
            if (action.edit) {
                text = text.slice(0, action.edit.start) + action.edit.text + text.slice(action.edit.end);
                result.edits++;
            }
            if (action.select) {
                selection = Array.from(action.select);
                cursor = action.select[1];
            } else if (action.cursor !== undefined) {
                cursor = action.cursor;
                selection = [cursor, cursor];
            }
            result.scrolled += action.scroll ?? 0;
            if (action.word !== undefined)
                result.words.push(action.word);
            if (action.run)
                result.runs.push(action.count > 1 ? action.run + ":" + action.count : action.run);
        }
    };
    result.type = typed => {
        text = text.slice(0, cursor) + typed + text.slice(cursor);
        cursor += typed.length;
        selection = [cursor, cursor];
    };
    result.keys = sequence => {
        for (const raw of sequence.match(/<[^<>]+>|[\s\S]/g)) {
            const key = NAMES[raw] ?? raw;
            if (vim.press(state, key, host))
                continue;
            result.passed.push(key);
            if (state.mode !== "insert")
                continue;
            if (key === "Backspace") {
                text = text.slice(0, cursor - 1) + text.slice(cursor);
                cursor--;
                selection = [cursor, cursor];
            } else {
                result.type(key === "Return" ? "\n" : key);
            }
        }
        return result;
    };
    Object.defineProperty(result, "shown", {
        get() {
            const [start, end] = [Math.min(...selection), Math.max(...selection)];
            if (start !== end)
                return text.slice(0, start) + "[" + text.slice(start, end) + "]" + text.slice(end);
            return text.slice(0, cursor) + "|" + text.slice(cursor);
        }
    });
    Object.defineProperty(result, "text", { get: () => text });
    Object.defineProperty(result, "cursor", { get: () => cursor });
    Object.defineProperty(result, "mode", { get: () => state.mode });
    Object.defineProperty(result, "pending", { get: () => vim.pendingText(state) });
    return result;
}

const after = (marked, keys, mode) => session(marked, mode).keys(keys).shown;

test("insert mode only takes Esc, which steps back onto the last character", () => {
    const s = session("abc|", "insert");
    s.keys("jx");
    assert.deepEqual(s.passed, ["j", "x"]);
    s.keys("<Esc>");
    assert.equal(s.mode, "normal");
    assert.equal(s.shown, "abcj|x");
    assert.equal(after("|abc", "<Esc>", "insert"), "|abc");
    assert.equal(after("a\n|", "<Esc>", "insert"), "a\n|");
});

test("h and l stay on the line and stop at its last character", () => {
    assert.equal(after("ab|cd\nef", "l"), "abc|d\nef");
    assert.equal(after("ab|cd\nef", "ll"), "abc|d\nef");
    assert.equal(after("ab|cd", "h"), "a|bcd");
    assert.equal(after("ab|cd", "5h"), "|abcd");
    assert.equal(after("a\n|bc", "<BS>"), "|a\nbc");
    assert.equal(after("a|b\ncd", " "), "ab\n|cd");
    assert.equal(after("a|b\ncd", "  "), "ab\nc|d");
});

test("j and k keep the wanted column across short lines", () => {
    assert.equal(after("abcd|ef\nx\nabcdefg", "j"), "abcdef\n|x\nabcdefg");
    assert.equal(after("abcd|ef\nx\nabcdefg", "jj"), "abcdef\nx\nabcd|efg");
    assert.equal(after("abc\nabc\nab|c", "2k"), "ab|c\nabc\nabc");
    assert.equal(after("a|bc\nxyz", "$j"), "abc\nxy|z");
    assert.equal(after("|a\nb", "9j"), "a\n|b");
});

test("line edges, first and last line and counts", () => {
    assert.equal(after("  ab|cd", "0"), "|  abcd");
    assert.equal(after("  ab|cd", "^"), "  |abcd");
    assert.equal(after("  ab|cd", "$"), "  abc|d");
    assert.equal(after("a\n  b\nc|", "gg"), "|a\n  b\nc");
    assert.equal(after("|a\n  b\nc", "G"), "a\n  b\n|c");
    assert.equal(after("|a\n  b\nc", "2G"), "a\n  |b\nc");
    assert.equal(after("|a\n  b\nc", "2gg"), "a\n  |b\nc");
    assert.equal(after("|0123456789ab", "10l"), "0123456789|ab");
});

test("word motions follow Vim's word and punctuation classes", () => {
    assert.equal(after("|foo.bar baz", "w"), "foo|.bar baz");
    assert.equal(after("|foo.bar baz", "3w"), "foo.bar |baz");
    assert.equal(after("foo |bar\n\nnext", "w"), "foo bar\n|\nnext");
    assert.equal(after("foo |bar\n\nnext", "ww"), "foo bar\n\n|next");
    assert.equal(after("|foo bar", "e"), "fo|o bar");
    assert.equal(after("fo|o bar", "e"), "foo ba|r");
    assert.equal(after("foo bar|", "b"), "foo |bar");
    assert.equal(after("foo |bar", "b"), "|foo bar");
    assert.equal(after("one\n\n|two", "b"), "one\n|\ntwo");
    assert.equal(after("last wor|d", "w"), "last wor|d");
    assert.equal(after("|é_ü x", "w"), "é_ü |x");
});

test("surrogate pairs move as one character", () => {
    const smile = "😀";
    assert.equal(after("|a" + smile + "b", "ll"), "a" + smile + "|b");
    assert.equal(after("a" + smile + "|b", "h"), "a|" + smile + "b");
    const s = session("|" + smile + "x");
    s.keys("x");
    assert.equal(s.shown, "|x");
    assert.equal(s.clip, smile);
});

test("x deletes characters on the line and yanks them", () => {
    const s = session("ab|cd\nef");
    s.keys("x");
    assert.equal(s.shown, "ab|d\nef");
    assert.equal(s.clip, "c");
    s.keys("5x");
    assert.equal(s.shown, "a|b\nef");
    assert.equal(after("|\nab", "x"), "|\nab");
});

test("dd deletes lines as one edit and p puts them back below", () => {
    const s = session("one\ntw|o\n  three\nfour");
    s.keys("dd");
    assert.equal(s.shown, "one\n  |three\nfour");
    assert.equal(s.clip, "two\n");
    assert.equal(s.edits, 1);
    s.keys("p");
    assert.equal(s.shown, "one\n  three\n|two\nfour");
    s.keys("2P");
    assert.equal(s.shown, "one\n  three\n|two\ntwo\ntwo\nfour");
    assert.equal(after("a\nb|", "dd"), "|a");
    assert.equal(after("on|ly", "dd"), "|");
    assert.equal(after("a\nb\nc\n|d\ne", "9dd"), "a\nb\n|c");
});

test("yy yanks lines and p at the last line adds a line break first", () => {
    const s = session("a|b\nc");
    s.keys("2yy");
    assert.equal(s.clip, "ab\nc\n");
    s.keys("G");
    s.keys("p");
    assert.equal(s.shown, "ab\nc\n|ab\nc");
});

test("characterwise p goes after the cursor, P at it", () => {
    const s = session("a|bc", "normal", { clip: "XY" });
    s.keys("p");
    assert.equal(s.shown, "abX|Yc");
    s.keys("0P");
    assert.equal(s.shown, "X|YabXYc");
    assert.equal(session("a|b", "normal", { clip: "w\r\n" }).keys("p").shown, "ab\n|w");
});

test("insert commands place the cursor and change the mode", () => {
    assert.equal(after("ab|c", "i"), "ab|c");
    assert.equal(after("ab|c", "a"), "abc|");
    assert.equal(after("  ab|c", "I"), "  |abc");
    assert.equal(after("a|bc\nd", "A"), "abc|\nd");
    const open = session("  a|b\nc");
    open.keys("o");
    assert.equal(open.mode, "insert");
    assert.equal(open.shown, "  ab\n  |\nc");
    assert.equal(after("  a|b", "O"), "  |\n  ab");
    assert.equal(open.keys("x").passed.at(-1), "x");
});

test("u and Ctrl+R run undo and redo with their counts", () => {
    const s = session("a|b");
    s.keys("u3u<C-r>");
    assert.deepEqual(s.runs, ["undo", "undo:3", "redo"]);
});

test("J, >> and << reuse the line commands", () => {
    assert.equal(after("a|\n   b\nc", "J"), "a| b\nc");
    assert.equal(after("f(a|\n)", "J"), "f(a|)");
    assert.equal(after("|a\nb\nc\nd", "3J"), "a b| c\nd");
    assert.equal(after("last|", "J"), "last|");
    assert.equal(after("a|b\nc", ">>"), "    |ab\nc");
    assert.equal(after("a|b\nc", "2>>"), "    |ab\n    c");
    assert.equal(after("      a|b", "<<"), "  |ab");
});

test("find, tabs and unknown keys", () => {
    const s = session("a|b");
    s.keys("/nNgtgT3gtQ:");
    assert.deepEqual(s.runs, ["find", "findNext", "findPrevious", "nextTab", "previousTab", "tab:3"]);
    assert.equal(s.shown, "a|b");
    assert.deepEqual(s.passed, []);
});

test("prefixes and counts wait for the next key and show as pending", () => {
    const s = session("|a\nb");
    s.keys("2d");
    assert.equal(s.pending, "2d");
    s.keys("x");
    assert.equal(s.pending, "");
    assert.equal(s.shown, "|a\nb");
    s.keys("g<Esc>");
    assert.equal(s.pending, "");
    s.keys("\"a2d3i");
    assert.equal(s.pending, "\"a2d3i");
});

test("v extends a characterwise selection and y, d, c act on it", () => {
    const s = session("ab|cdef");
    s.keys("vl");
    assert.equal(s.shown, "ab[cd]ef");
    assert.equal(s.mode, "visual");
    s.keys("y");
    assert.equal(s.clip, "cd");
    assert.equal(s.mode, "normal");
    assert.equal(s.shown, "ab|cdef");
    assert.equal(after("ab|cdef", "vhh"), "[abc]def");
    assert.equal(after("ab|cdef", "vld"), "ab|ef");
    assert.equal(after("abc|d", "vd"), "ab|c");
    const change = session("ab|cdef");
    change.keys("vec");
    assert.equal(change.mode, "insert");
    assert.equal(change.shown, "ab|");
});

test("V selects whole lines; d, y, >, < and J work on them", () => {
    assert.equal(after("a\nb|b\nc", "V"), "a\n[bb\n]c");
    assert.equal(after("a\nb|b\nc", "Vj"), "a\n[bb\nc]");
    assert.equal(after("a\nb|b\nc\nd", "Vjd"), "a\n|d");
    const s = session("a\nb|b\nc");
    s.keys("Vky");
    assert.equal(s.clip, "a\nbb\n");
    assert.equal(after("a\nb|b\nc", "Vj>"), "a\n    |bb\n    c");
    assert.equal(after("a\nb|b\nc", "Vk<Esc>"), "|a\nbb\nc");
    assert.equal(after("|a\nb\nc", "VjJ"), "a| b\nc");
    const change = session("x\n  a|b\nc");
    change.keys("Vc");
    assert.equal(change.shown, "x\n  |\nc");
    assert.equal(change.mode, "insert");
});

test("switching between v and V keeps the anchor; a click ends visual mode", () => {
    assert.equal(after("a|b\ncd", "vjV"), "[ab\ncd]");
    assert.equal(after("a|b\ncd", "Vv"), "a[b]\ncd");
    const s = session("ab|cd");
    s.keys("v");
    assert.equal(s.mode, "visual");
    s.keys("v");
    assert.equal(s.mode, "normal");
});

test("a read-only document moves and yanks but does not change", () => {
    const s = session("on|e\ntwo", "normal", { editable: false });
    s.keys("xddpJ>>oVd");
    assert.equal(s.edits, 0);
    s.keys("<Esc>yy");
    assert.equal(s.clip, "one\n");
});

test("no-op visual commands leave visual mode and clear the selection", () => {
    const unindent = session("|hello");
    unindent.keys("V<");
    assert.equal(unindent.mode, "normal");
    assert.equal(unindent.shown, "|hello");

    const indent = session("|\n");
    indent.keys("V>");
    assert.equal(indent.mode, "normal");
    assert.equal(indent.shown, "|\n");

    const join = session("a\n|b");
    join.keys("VJ");
    assert.equal(join.mode, "normal");
    assert.equal(join.shown, "a\n|b");
});

test("visualIntact rejects offsets past a shortened document", () => {
    const state = vim.create("normal");
    const longText = "0123456789";
    const feedOn = (text, key, cursor, selectionStart, selectionEnd) => vim.feed(state, key, {
        index: create(text),
        read: (start, end) => text.slice(start, end),
        cursor,
        selectionStart,
        selectionEnd,
        editable: true,
        indentUnit: "    ",
        indentWidth: 4,
        clipboard: () => ""
    });
    feedOn(longText, "v", 0, 0, 0);
    feedOn(longText, "8", 0, 0, 1);
    const extended = feedOn(longText, "l", 0, 0, 1);
    assert.deepEqual(Array.from(extended.select), [0, 9]);
    assert.equal(state.mode, "visual");

    const shortText = "01";
    const shortCtx = {
        index: create(shortText),
        read: (start, end) => shortText.slice(start, end),
        cursor: 2,
        selectionStart: 0,
        selectionEnd: 2,
        editable: true,
        indentUnit: "    ",
        indentWidth: 4,
        clipboard: () => ""
    };
    assert.equal(vim.visualIntact(state, shortCtx), false);
    const moved = vim.feed(state, "h", shortCtx);
    assert.equal(state.mode, "normal");
    assert.equal(moved.cursor, 1);
});

test("operators take motions, with counts on either side", () => {
    assert.equal(after("|foo bar baz", "dw"), "|bar baz");
    assert.equal(after("|foo bar baz", "d2w"), "|baz");
    assert.equal(after("|a b c d e f g", "2d3w"), "|g");
    assert.equal(after("foo |bar\nbaz", "dw"), "foo| \nbaz");
    assert.equal(after("foo b|ar baz", "d$"), "foo |b");
    assert.equal(after("foo b|ar baz", "d0"), "|ar baz");
    assert.equal(after("foo b|ar baz", "db"), "foo |ar baz");
    assert.equal(after("|foo bar", "de"), "| bar");
    assert.equal(after("a\nb|b\nc\nd", "dj"), "a\n|d");
    assert.equal(after("a\nb\nc|c\nd", "dk"), "a\n|d");
    assert.equal(after("a\nb|b\nc\nd", "dG"), "|a");
    assert.equal(after("a\nb\nc|c\nd", "dgg"), "|d");
    assert.equal(after("f(|a, b) c", "d%"), "f|, b) c");
    assert.equal(after("|one\ntwo\n\nthree", "d}"), "|\nthree");
    assert.equal(after("|foo bar", "yw$p"), "foo barfoo| ");
    assert.equal(after("|foo bar", "gUw"), "|FOO bar");
    assert.equal(after("|a\nb\nc", ">j"), "    |a\n    b\nc");
});

test("a failed or unknown motion cancels the operator", () => {
    const s = session("fo|o\nbar");
    s.keys("dfzdQdzzyi");
    s.keys("<Esc>");
    assert.equal(s.shown, "fo|o\nbar");
    assert.equal(s.edits, 0);
    assert.equal(s.pending, "");
    assert.equal(after("a\n|b", "dj"), "a\n|b");
});

test("c changes text and types; cw keeps the blank after the word", () => {
    assert.equal(after("|foo bar", "cwnew<Esc>"), "ne|w bar");
    assert.equal(after("|foo bar", "2cwnew<Esc>"), "ne|w");
    assert.equal(after("foo b|ar baz", "c$X<Esc>"), "foo b|X");
    assert.equal(after("foo b|ar baz", "CX<Esc>"), "foo b|X");
    assert.equal(after("a\n  b|b\nc", "ccnew<Esc>"), "a\n  ne|w\nc");
    assert.equal(after("a\n  b|b\nc", "Snew<Esc>"), "a\n  ne|w\nc");
    assert.equal(after("|a\nb\nc", "2ccX<Esc>"), "|X\nc");
    assert.equal(after("a|bc", "sX<Esc>"), "a|Xc");
    const s = session("a\n  b|b\nc");
    s.keys("cc");
    assert.equal(s.clip, "  bb\n");
    assert.equal(s.mode, "insert");
});

test("f, F, t and T find characters on the line; ; and , repeat them", () => {
    assert.equal(after("|a.b.c.d", "f."), "a|.b.c.d");
    assert.equal(after("|a.b.c.d", "2f."), "a.b|.c.d");
    assert.equal(after("|a.b.c.d", "f.;;,"), "a.b|.c.d");
    assert.equal(after("|a.b.c.d", "t.;"), "a.|b.c.d");
    assert.equal(after("a.b.c|.d", "F."), "a.b|.c.d");
    assert.equal(after("a.b.c|d", "T."), "a.b.|cd");
    assert.equal(after("|call(x, y)", "dt("), "|(x, y)");
    assert.equal(after("|call(x, y)", "df("), "|x, y)");
    assert.equal(after("|a😀b", "f😀x"), "a|b");
});

test("WORD, line and paragraph motions", () => {
    assert.equal(after("|foo.bar baz", "W"), "foo.bar |baz");
    assert.equal(after("|foo.bar baz", "E"), "foo.ba|r baz");
    assert.equal(after("x foo.ba|r", "B"), "x |foo.bar");
    assert.equal(after("foo ba|r", "ge"), "fo|o bar");
    assert.equal(after("a|b\n  cd", "+"), "ab\n  |cd");
    assert.equal(after("  ab\nc|d", "-"), "  |ab\ncd");
    assert.equal(after("|abcdef", "4|"), "abc|def");
    assert.equal(after("|a\n\nb\n\nc", "}}"), "a\n\nb\n|\nc");
    assert.equal(after("a\n\nb\n\n|c", "{"), "a\n\nb\n|\nc");
    assert.equal(after("i|f (a[1])", "%"), "if (a[1]|)");
    assert.equal(after("if (a[1]|)", "%"), "if |(a[1])");
});

test("text objects work with every operator", () => {
    assert.equal(after("foo b|ar baz", "diw"), "foo | baz");
    assert.equal(after("foo b|ar baz", "daw"), "foo |baz");
    assert.equal(after("foo b|ar", "daw"), "fo|o");
    assert.equal(after("a x.|y b", "diW"), "a | b");
    assert.equal(after("say \"h|i\" now", "ci\"yo<Esc>"), "say \"y|o\" now");
    assert.equal(after("s|ay \"hi\" now", "di\""), "say \"|\" now");
    assert.equal(after("say \"h|i\" now", "da\""), "say |now");
    assert.equal(after("f(a, g(|b), c)", "di("), "f(a, g(|), c)");
    assert.equal(after("f(a, g(|b), c)", "2di("), "f(|)");
    assert.equal(after("f(a, g(|b), c)", "dab"), "f(a, g|, c)");
    assert.equal(after("f|(a)", "ci)x<Esc>"), "f(|x)");
    assert.equal(after("f|oo(a)", "di("), "foo(|)");
    assert.equal(after("if {\n  a|a\n  b\n}", "diB"), "if {\n|}");
    assert.equal(after("if {\n  a|a\n}", "ci{x<Esc>"), "if {\n  |x\n}");
    assert.equal(after("a\n\nb|b\ncc\n\nd", "dip"), "a\n\n|\nd");
    assert.equal(after("a\n\nb|b\ncc\n\nd", "dap"), "a\n\n|d");
    assert.equal(session("foo b|ar").keys("yiw").clip, "bar");
});

test("short commands stand for an operator and a motion", () => {
    assert.equal(after("ab|cd", "X"), "a|cd");
    assert.equal(after("ab|cd", "D"), "a|b");
    assert.equal(session("a|b\nc").keys("Y").clip, "ab\n");
    assert.equal(after("a|bc", "~"), "aB|c");
    assert.equal(after("a|bcd", "3~"), "aBC|D");
    assert.equal(after("a|bcd", "2rx"), "ax|xd");
    assert.equal(after("a|bcd", "9rx"), "a|bcd");
    assert.equal(after("  a|bcd", "r<CR>"), "  a\n | cd");
    assert.equal(after("a|b\n  c", "gJ"), "ab|  c");
    assert.equal(after("|foo Bar", "g~~"), "|FOO bAR");
    assert.equal(after("fo|o", "gUU"), "|FOO");
    assert.equal(after("FO|O", "guiw"), "|foo");
});

test(". repeats the last change, typed text included", () => {
    assert.equal(after("|a b c d", "dw."), "|c d");
    assert.equal(after("|a b c d", "dw2."), "|d");
    assert.equal(after("|foo foo foo", "cwbar<Esc>w."), "bar ba|r foo");
    assert.equal(after("|a\nb\nc", "A;<Esc>j.j."), "a;\nb;\nc|;");
    assert.equal(after("|a\nb", "ox<Esc>."), "a\nx\n|x\nb");
    assert.equal(after("|a\nb\nc\nd", "dd."), "|c\nd");
    assert.equal(after("|a\nb\nc", ">>j."), "    a\n    |b\nc");
    assert.equal(after("|abc", "x."), "|c");
    assert.equal(after("(|a) (b)", "ci(z<Esc>f(."), "(z) (|z)");
    assert.equal(after("|abcdef", "vld."), "|ef");
    assert.equal(after("|a\nb\nc\nd\ne", "Vjd."), "|e");
    assert.equal(after("|abc", "yl."), "|abc");
});

test("a count repeats typed text, and an unused indent goes away", () => {
    assert.equal(after("|x", "3iab<Esc>"), "ababa|bx");
    assert.equal(after("|x", "2oy<Esc>"), "x\ny\n|y");
    assert.equal(after("  |x", "o<Esc>"), "  x\n|");
    assert.equal(after("|x", "iab<BS><Esc>"), "|ax");
});

test("registers keep text apart from the clipboard", () => {
    const s = session("|one\ntwo\nthree");
    s.keys("\"ayyj\"_dd");
    assert.equal(s.clip, "");
    assert.equal(s.shown, "one\n|three");
    s.keys("\"ap");
    assert.equal(s.shown, "one\nthree\n|one");
    assert.equal(session("|one\ntwo").keys("yyjdd\"0P").shown, "|one\none");
    assert.equal(session("|ab\ncd").keys("\"ayyj\"Ayy\"ap").text, "ab\ncd\nab\ncd");
    assert.equal(session("|ab").keys("\"+yy").clip, "ab\n");
    const memory = vim.create("normal").memory;
    session("|ab", "normal", { memory }).keys("\"qyy");
    assert.equal(session("|x", "normal", { memory }).keys("\"qp").shown, "x\n|ab");
});

test("text objects, o, case, r, p and gv in visual mode", () => {
    assert.equal(after("foo b|ar baz", "viw"), "foo [bar] baz");
    assert.equal(after("foo b|ar baz", "vaw"), "foo [bar ]baz");
    assert.equal(after("|foo bar baz", "viwaw"), "[foo bar] baz");
    assert.equal(after("f(g(|a, b))", "vi(i("), "f([g(a, b)])");
    assert.equal(after("a\n\nb|b\nc\n\nd", "vip"), "a\n\n[bb\nc\n]\nd");
    assert.equal(after("ab|cd", "vlohd"), "|a");
    assert.equal(after("|abc", "vlU"), "|ABc");
    assert.equal(after("|abc", "vl~"), "|ABc");
    assert.equal(after("|abc", "vlrx"), "|xxc");
    assert.equal(after("|abc\nd", "v$d"), "|d");
    assert.equal(session("|foo bar", "normal", { clip: "new" }).keys("viwp").shown, "ne|w bar");
    assert.equal(session("|foo bar", "normal", { clip: "new" }).keys("viwP").clip, "new");
    assert.equal(session("a|b\nc", "normal", { clip: "new\n" }).keys("Vp").shown, "|new\nc");
    assert.equal(after("|abc", "vl<Esc>$gv"), "[ab]c");
    assert.equal(after("|a\nb", "V2>"), "        |a\nb");
    assert.equal(after("a|b\ncd", "vD"), "|cd");
});

test("half pages move the cursor and the view", () => {
    const s = session("|a\nb\nc\nd\ne\nf");
    s.keys("<C-d>");
    assert.equal(s.shown, "a\nb\n|c\nd\ne\nf");
    assert.equal(s.scrolled, 2);
    s.keys("<C-u>");
    assert.equal(s.shown, "|a\nb\nc\nd\ne\nf");
});

test("arrows stay the editor's own outside a command", () => {
    const s = session("|abc\ndef");
    s.keys("<Down>");
    assert.deepEqual(s.passed, ["Down"]);
    s.keys("d<Right>");
    assert.equal(s.shown, "|bc\ndef");
    assert.equal(after("|abc\ndef", "v<Right>"), "[ab]c\ndef");
});

test("* and # search for the word under the cursor", () => {
    const s = session("foo b|ar");
    s.keys("*#");
    assert.deepEqual(s.runs, ["wordNext", "wordPrevious"]);
    assert.deepEqual(s.words, ["bar", "bar"]);
    assert.equal(s.shown, "foo |bar");
});

test("the : line runs commands and goes to lines", () => {
    const s = session("|a\n  b\nc");
    s.keys(":w");
    assert.equal(s.pending, ":w");
    s.keys("<CR>:wq<CR>:q!<CR>");
    assert.deepEqual(s.runs, ["save", "saveClose", "closeForce"]);
    s.keys(":2<CR>");
    assert.equal(s.shown, "a\n  |b\nc");
    s.keys(":$<CR>");
    assert.equal(s.shown, "a\n  b\n|c");
    s.keys(":wx<BS><CR>:x<Esc>:<BS>");
    assert.deepEqual(s.runs.slice(3), ["save"]);
    assert.equal(s.pending, "");
    s.keys(":constructor<CR>");
    assert.equal(s.runs.at(-1), "unknown");
    assert.deepEqual(s.words, ["constructor"]);
});

test("moving the cursor by other means drops an unfinished command", () => {
    const state = vim.create("normal");
    const at = cursor => ({
        index: create("abc def"), read: () => "", cursor, selectionStart: cursor, selectionEnd: cursor,
        editable: true, indentUnit: " ", indentWidth: 1, halfPage: 1, clipboard: () => ""
    });
    vim.feed(state, "d", at(0));
    assert.equal(vim.pendingText(state), "d");
    assert.equal(vim.feed(state, "w", at(2)).edit, undefined);
});
