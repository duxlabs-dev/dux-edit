import assert from "node:assert/strict";
import test from "node:test";
import { load } from "./load.mjs";

const vim = load("../Common/VimKeys.js");
const { create } = load("../Common/LineIndex.js");

const NAMES = { "<Esc>": "Esc", "<BS>": "Backspace", "<Del>": "Delete", "<CR>": "Return", "<Tab>": "Tab", "<C-r>": "Ctrl+R" };

// Feeds keys like "3dd<Esc>" to a document written with "|" at the cursor, applying each action the way the
// editor does. `shown` puts the cursor back as "|", or the selection as "[" ... "]".
function session(marked, mode = "normal", options = {}) {
    let cursor = marked.indexOf("|");
    let text = marked.replace("|", "");
    let selection = [cursor, cursor];
    const state = vim.create(mode);
    const result = { clip: options.clip ?? "", runs: [], passed: [], edits: 0 };
    result.keys = sequence => {
        for (const raw of sequence.match(/<[^>]+>|[\s\S]/g)) {
            const key = NAMES[raw] ?? raw;
            const action = vim.feed(state, key, {
                index: create(text),
                read: (start, end) => text.slice(start, end),
                cursor: cursor,
                selectionStart: Math.min(...selection),
                selectionEnd: Math.max(...selection),
                editable: options.editable ?? true,
                indentUnit: "    ",
                indentWidth: 4,
                clipboard: () => result.clip
            });
            if (action === null) {
                result.passed.push(key);
                continue;
            }
            if (action.yank !== undefined)
                result.clip = action.yank;
            if (action.edit) {
                text = text.slice(0, action.edit.start) + action.edit.text + text.slice(action.edit.end);
                result.edits++;
            }
            if (action.select) {
                selection = action.select.slice();
                cursor = action.select[1];
            } else if (action.cursor !== undefined) {
                cursor = action.cursor;
                selection = [cursor, cursor];
            }
            if (action.run)
                result.runs.push(action.count > 1 ? action.run + ":" + action.count : action.run);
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
    Object.defineProperty(result, "mode", { get: () => state.mode });
    Object.defineProperty(result, "pending", { get: () => state.count + state.pending });
    return result;
}

const after = (marked, keys, mode) => session(marked, mode).keys(keys).shown;

test("insert mode only takes Esc, which steps back onto the last character", () => {
    const s = session("abc|", "insert");
    s.keys("jx");
    assert.deepEqual(s.passed, ["j", "x"]);
    s.keys("<Esc>");
    assert.equal(s.mode, "normal");
    assert.equal(s.shown, "ab|c");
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
    assert.equal(after("a|  \n   b\nc", "J"), "a| b\nc");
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
    s.keys("dw");
    assert.equal(s.shown, "|a\nb");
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
    assert.equal(change.shown, "x\n|\nc");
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
