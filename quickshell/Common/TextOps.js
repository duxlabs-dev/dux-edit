.pragma library

// Lines exclude their trailing "\n".

function leadingWhitespace(text) {
    return /^[ \t]*/.exec(text)[0];
}

function smartHome(text, column) {
    const first = leadingWhitespace(text).length;
    return column === first ? 0 : first;
}

function indentLines(lines, unit) {
    const out = new Array(lines.length);
    const removed = new Array(lines.length).fill(0);
    const added = new Array(lines.length).fill(0);
    let changed = false;
    for (let i = 0; i < lines.length; i++) {
        if (lines[i] === "") {
            out[i] = "";
            continue;
        }
        out[i] = unit + lines[i];
        added[i] = unit.length;
        changed = true;
    }
    return {
        "lines": out,
        "removed": removed,
        "added": added,
        "changed": changed
    };
}

// Removes one level from every line: a leading tab, or up to `width` leading spaces.
function unindentLines(lines, width) {
    const out = new Array(lines.length);
    const removed = new Array(lines.length).fill(0);
    const added = new Array(lines.length).fill(0);
    let changed = false;
    for (let i = 0; i < lines.length; i++) {
        const line = lines[i];
        let cut = 0;
        if (line.charCodeAt(0) === 9)
            cut = 1;
        else
            while (cut < width && line.charCodeAt(cut) === 32)
                cut++;
        out[i] = cut > 0 ? line.substring(cut) : line;
        removed[i] = cut;
        changed = changed || cut > 0;
    }
    return {
        "lines": out,
        "removed": removed,
        "added": added,
        "changed": changed
    };
}

// Maps a column after `removed` units at the line start were replaced by `added` units. Column 0 stays put.
function mapColumn(column, removed, added) {
    if (column === 0)
        return 0;
    return Math.max(0, column - removed) + added;
}

function joinLines(lines) {
    const last = lines.length - 1;
    const parts = [];
    for (let i = 0; i <= last; i++) {
        let text = lines[i];
        if (i > 0)
            text = text.replace(/^[ \t]+/, "");
        if (i < last)
            text = text.replace(/[ \t]+$/, "");
        if (text !== "" || i === 0)
            parts.push(text);
    }
    if (parts.length > 1 && parts[0] === "")
        parts.shift();
    return parts.join(" ");
}

function sortLines(lines) {
    return lines.slice().sort((a, b) => a.localeCompare(b));
}

// Apostrophes stay inside a word.
const SEPARATORS = "\\s\\-_.,;:!?()\\[\\]{}\"/\\\\<>|+*=&%$#@~`^";
const WORD_START = new RegExp("(^|[" + SEPARATORS + "])([^" + SEPARATORS + "])", "g");

function titleCase(text) {
    return text.toLowerCase().replace(WORD_START, (match, before, first) => before + first.toUpperCase());
}

// Line commands are planned on a LineIndex; read(start, end) gives the stored text. A plan is
// {start, end, text, anchor, cursor}: replace [start, end), then select anchor to cursor. Null if nothing to do.

// [first, last] lines under the selection; one ending at a line start leaves that line out.
function selectedLines(index, anchor, cursor) {
    const start = Math.min(anchor, cursor);
    const end = Math.max(anchor, cursor);
    const first = index.lineAt(start);
    const last = index.lineAt(end);
    return [first, last > first && end === index.startOf(last) ? last - 1 : last];
}

// The stored text of lines [first, last], or null when a line separator splits them differently.
function readLines(index, read, first, last) {
    const lines = read(index.startOf(first), index.endOf(last)).split("\n");
    return lines.length === last - first + 1 ? lines : null;
}

function reindentPlan(index, read, anchor, cursor, adding, unit, width) {
    const [first, last] = selectedLines(index, anchor, cursor);
    const lines = readLines(index, read, first, last);
    if (!lines)
        return null;
    const result = adding ? indentLines(lines, unit) : unindentLines(lines, width);
    if (!result.changed)
        return null;
    const start = index.startOf(first);
    const end = index.endOf(last);
    const text = result.lines.join("\n");
    const lastStart = start + text.length - result.lines[result.lines.length - 1].length;
    const place = offset => {
        if (offset > end)
            return offset + text.length - (end - start);
        const line = index.lineAt(offset);
        const i = line - first;
        return (i === 0 ? start : lastStart) + mapColumn(offset - index.startOf(line), result.removed[i], result.added[i]);
    };
    return plan(start, end, text, place(anchor), place(cursor));
}

function deleteLinesPlan(index, anchor, cursor) {
    const [first, last] = selectedLines(index, anchor, cursor);
    const column = cursor - index.startOf(index.lineAt(cursor));
    if (last < index.count - 1) {
        const at = index.startOf(first) + Math.min(column, index.lineText(last + 1).length);
        return plan(index.startOf(first), index.startOf(last + 1), "", at, at);
    }
    if (first > 0) {
        const at = index.startOf(first - 1) + Math.min(column, index.lineText(first - 1).length);
        return plan(index.endOf(first - 1), index.endOf(last), "", at, at);
    }
    return index.length > 0 ? plan(0, index.length, "", 0, 0) : null;
}

function duplicatePlan(index, read, anchor, cursor) {
    const start = Math.min(anchor, cursor);
    const end = Math.max(anchor, cursor);
    if (end > start)
        return plan(end, end, read(start, end), anchor, cursor);
    const line = index.lineAt(cursor);
    const lineEnd = index.endOf(line);
    const at = lineEnd + 1 + cursor - index.startOf(line);
    return plan(lineEnd, lineEnd, "\n" + read(index.startOf(line), lineEnd), at, at);
}

function moveLinesPlan(index, read, anchor, cursor, down) {
    const [first, last] = selectedLines(index, anchor, cursor);
    if (down ? last >= index.count - 1 : first === 0)
        return null;
    const from = down ? first : first - 1;
    const to = down ? last + 1 : last;
    const lines = readLines(index, read, from, to);
    if (!lines)
        return null;
    const other = down ? lines.pop() : lines.shift();
    const text = down ? [other].concat(lines).join("\n") : lines.concat([other]).join("\n");
    const shift = down ? other.length + 1 : -(other.length + 1);
    return plan(index.startOf(from), index.endOf(to), text, anchor + shift, cursor + shift);
}

function joinLinesPlan(index, read, anchor, cursor) {
    const [first, selectedLast] = selectedLines(index, anchor, cursor);
    const last = selectedLast > first ? selectedLast : first + 1;
    if (last >= index.count)
        return null;
    const lines = readLines(index, read, first, last);
    if (!lines)
        return null;
    const text = joinLines(lines);
    const start = index.startOf(first);
    const at = start + (selectedLast > first ? text.length : Math.min(text.length, lines[0].replace(/[ \t]+$/, "").length));
    return plan(start, index.endOf(last), text, at, at);
}

function sortLinesPlan(index, read, anchor, cursor) {
    const [first, last] = selectedLines(index, anchor, cursor);
    if (last <= first)
        return null;
    const lines = readLines(index, read, first, last);
    if (!lines)
        return null;
    const start = index.startOf(first);
    const end = index.endOf(last);
    return plan(start, end, sortLines(lines).join("\n"), start, end);
}

// Whole lines under the selection with their line break, as [start, end]; one more line when already whole.
function lineSelection(index, anchor, cursor) {
    const start = Math.min(anchor, cursor);
    const end = Math.max(anchor, cursor);
    const [first, selectedLast] = selectedLines(index, anchor, cursor);
    const lineEnd = line => line + 1 < index.count ? index.startOf(line + 1) : index.endOf(line);
    const whole = end > start && start === index.startOf(first) && end === lineEnd(selectedLast);
    const last = whole ? Math.min(selectedLast + 1, index.count - 1) : selectedLast;
    return [index.startOf(first), lineEnd(last)];
}

function plan(start, end, text, anchor, cursor) {
    return {
        "start": start,
        "end": end,
        "text": text,
        "anchor": anchor,
        "cursor": cursor
    };
}

function countWords(lines) {
    let words = 0;
    for (let i = 0; i < lines.length; i++) {
        const found = lines[i].match(/\S+/g);
        if (found)
            words += found.length;
    }
    return words;
}

// Markdown formatting. A marker of one repeated character is told apart by its run length, so italic "*" and
// bold "**" both match the "***" of bold italic.

function isWordChar(c) {
    return c !== undefined && (/[0-9_]/.test(c) || c.toLowerCase() !== c.toUpperCase());
}

function wordAt(index, offset) {
    const line = index.lineAt(offset);
    const lineStart = index.startOf(line);
    const text = index.lineText(line);
    let start = offset - lineStart;
    let end = start;
    while (start > 0 && isWordChar(text[start - 1]))
        start--;
    while (end < text.length && isWordChar(text[end]))
        end++;
    return end > start ? [lineStart + start, lineStart + end] : null;
}

function isRunMarker(marker) {
    return /^(.)\1*$/.test(marker);
}

function runLength(text, ch, fromEnd) {
    let n = 0;
    while (n < text.length && text[fromEnd ? text.length - 1 - n : n] === ch)
        n++;
    return n;
}

function runMatches(run, size) {
    return run === size || run === 3;
}

function endsWithMarker(text, marker) {
    return isRunMarker(marker) ? runMatches(runLength(text, marker[0], true), marker.length) : text.endsWith(marker);
}

function startsWithMarker(text, marker) {
    return isRunMarker(marker) ? runMatches(runLength(text, marker[0], false), marker.length) : text.startsWith(marker);
}

function closesEarly(inner, close) {
    if (!isRunMarker(close))
        return inner.includes(close);
    for (let i = 0; i < inner.length; i++) {
        if (inner[i] === "\\") {
            i++;
            continue;
        }
        if (inner[i] !== close[0])
            continue;
        const run = runLength(inner.substring(i), close[0], false);
        if (runMatches(run, close.length))
            return true;
        i += run - 1;
    }
    return false;
}

// Wraps the selection in open/close, or unwraps it when it is already wrapped.
function wrapPlan(index, read, anchor, cursor, open, close, placeholder) {
    let start = Math.min(anchor, cursor);
    let end = Math.max(anchor, cursor);
    const collapsed = start === end;
    if (collapsed) {
        const word = wordAt(index, cursor);
        if (word)
            [start, end] = word;
    } else {
        const selected = read(start, end);
        const lead = selected.length - selected.replace(/^\s+/, "").length;
        const trail = selected.length - selected.replace(/\s+$/, "").length;
        if (lead < selected.length) {
            start += lead;
            end -= trail;
        }
    }
    const text = read(start, end);
    const reach = Math.max(open.length, close.length, 4);
    const before = read(Math.max(0, start - reach), start);
    const after = read(end, Math.min(index.length, end + reach));
    const directed = (from, to, replacement, selectFrom, selectTo) => anchor > cursor ? plan(from, to, replacement, selectTo, selectFrom) : plan(from, to, replacement, selectFrom, selectTo);
    const unwrapped = text.slice(open.length, text.length - close.length);
    if (!collapsed && text.length > open.length + close.length && startsWithMarker(text, open) && endsWithMarker(text, close) && !closesEarly(unwrapped, close))
        return directed(start, end, unwrapped, start, start + unwrapped.length);
    if (endsWithMarker(before, open) && startsWithMarker(after, close)) {
        const from = start - open.length;
        if (collapsed)
            return plan(from, end + close.length, text, cursor - open.length, cursor - open.length);
        return directed(from, end + close.length, text, from, from + text.length);
    }
    if (collapsed && end > start)
        return plan(start, end, open + text + close, cursor + open.length, cursor + open.length);
    const inner = text || placeholder;
    return directed(start, end, open + inner + close, start + open.length, start + open.length + inner.length);
}

const FENCE_OPEN = /^[ \t]*(```|~~~)/;
const FENCE_CLOSE = /^[ \t]*(```|~~~)[ \t]*$/;

function fenceAfter(open, line) {
    if (open === "") {
        const found = FENCE_OPEN.exec(line);
        return found ? found[1] : "";
    }
    const found = FENCE_CLOSE.exec(line);
    return found && found[1] === open ? "" : open;
}

function isFencedBlock(index, first, lines) {
    let open = "";
    for (let i = 0; i < first; i++)
        open = fenceAfter(open, index.lineText(i));
    if (open !== "")
        return false;
    for (let i = 0; i < lines.length; i++) {
        open = fenceAfter(open, lines[i]);
        if ((open === "") !== (i === lines.length - 1))
            return false;
    }
    return true;
}

// Inline code on one line, a fenced block over several.
function codePlan(index, read, anchor, cursor, placeholder) {
    const [first, last] = selectedLines(index, anchor, cursor);
    if (first === last)
        return wrapPlan(index, read, anchor, cursor, "`", "`", placeholder);
    const lines = readLines(index, read, first, last);
    if (!lines)
        return null;
    const start = index.startOf(first);
    if (lines.length > 2 && FENCE_OPEN.test(lines[0]) && FENCE_CLOSE.test(lines[lines.length - 1]) && isFencedBlock(index, first, lines)) {
        const inner = lines.slice(1, -1).join("\n");
        return plan(start, index.endOf(last), inner, start, start + inner.length);
    }
    const body = lines.join("\n");
    const around = first > 0 && last < index.count - 1 ? [index.lineText(first - 1)].concat(lines, [index.lineText(last + 1)]) : null;
    if (around && FENCE_OPEN.test(around[0]) && FENCE_CLOSE.test(around[around.length - 1]) && isFencedBlock(index, first - 1, around)) {
        const from = index.startOf(first - 1);
        return plan(from, index.endOf(last + 1), body, from, from + body.length);
    }
    return plan(start, index.endOf(last), "```\n" + body + "\n```", start + 4, start + 4 + body.length);
}

const LIST_ITEM = /^([ \t]*)(?:[-*+]|\d+[.)])[ \t]+/;
const BULLET_ITEM = /^([ \t]*)[-*+][ \t]+/;
const NUMBERED_ITEM = /^([ \t]*)(\d+)[.)][ \t]+/;
const QUOTE_LINE = /^()>[ \t]?/;
const HEADING_LINE = /^()(#{1,6})(?:[ \t]+|$)/;

function prefixEdit(line, kind, number, headingLevel) {
    switch (kind) {
    case "heading":
        {
            const found = HEADING_LINE.exec(line);
            return {
                "at": 0,
                "removed": found ? found[0].length : 0,
                "added": headingLevel > 0 ? "#".repeat(headingLevel) + " " : ""
            };
        }
    case "quote":
        return {
            "at": 0,
            "removed": 0,
            "added": "> "
        };
    }
    const found = LIST_ITEM.exec(line);
    const at = found ? found[1].length : leadingWhitespace(line).length;
    return {
        "at": at,
        "removed": found ? found[0].length - at : 0,
        "added": kind === "bullet" ? "- " : number + ". "
    };
}

const CONTINUED_ITEM = /^([ \t]*)(?:([-*+])|(\d+)([.)]))([ \t]+)(\[[ xX]\][ \t]+)?/;
const CONTINUED_QUOTE = /^>[ \t]?/;

// The marker Enter starts the next line with after a list item or quote, or null for a plain newline.
// Empty items continue too, so a row of blank bullets can be filled in later.
function listContinuation(line, column) {
    const item = CONTINUED_ITEM.exec(line);
    const quote = item ? null : CONTINUED_QUOTE.exec(line);
    const marker = item ? item[0] : (quote ? quote[0] : "");
    if (marker === "" || column < marker.length)
        return null;
    if (quote)
        return "> ";
    const bullet = item[2] ?? (parseInt(item[3], 10) + 1) + item[4];
    return item[1] + bullet + item[5] + (item[6] ? "[ ] " : "");
}

function removalEdit(line, has) {
    const found = has.exec(line);
    return {
        "at": found[1].length,
        "removed": found[0].length - found[1].length,
        "added": ""
    };
}

// Toggles a line prefix on the selected lines; "heading" cycles # to ### and then off.
function linePrefixPlan(index, read, anchor, cursor, kind) {
    const [first, last] = selectedLines(index, anchor, cursor);
    const lines = readLines(index, read, first, last);
    if (!lines)
        return null;
    let targets = lines.map((line, i) => i).filter(i => lines[i].trim() !== "");
    if (targets.length === 0)
        targets = lines.map((line, i) => i);
    const has = {
        "bullet": BULLET_ITEM,
        "number": NUMBERED_ITEM,
        "quote": QUOTE_LINE
    }[kind];
    const off = has !== undefined && targets.every(i => has.test(lines[i]));
    const heading = HEADING_LINE.exec(lines[targets[0]]);
    const headingLevel = heading && heading[2].length >= 3 ? 0 : (heading ? heading[2].length : 0) + 1;
    const previous = first > 0 ? NUMBERED_ITEM.exec(index.lineText(first - 1)) : null;
    let number = previous ? parseInt(previous[2], 10) + 1 : 1;
    const edits = new Array(lines.length).fill(null);
    for (const i of targets) {
        edits[i] = off ? removalEdit(lines[i], has) : prefixEdit(lines[i], kind, number++, headingLevel);
    }
    const out = lines.map((line, i) => {
        const edit = edits[i];
        return edit ? line.slice(0, edit.at) + edit.added + line.slice(edit.at + edit.removed) : line;
    });
    const text = out.join("\n");
    const start = index.startOf(first);
    const end = index.endOf(last);
    if (text === lines.join("\n"))
        return null;
    const starts = [start];
    for (let i = 1; i < out.length; i++)
        starts.push(starts[i - 1] + out[i - 1].length + 1);
    // A selection start right at the prefix keeps it inside; a cursor there moves past it, ready to type.
    const place = (offset, stick) => {
        if (offset > end)
            return offset + text.length - (end - start);
        const i = index.lineAt(offset) - first;
        const column = offset - index.startOf(first + i);
        const edit = edits[i];
        if (!edit || column < edit.at || (stick && column === edit.at))
            return starts[i] + column;
        return starts[i] + Math.max(edit.at, column - edit.removed) + edit.added.length;
    };
    if (anchor === cursor) {
        const at = place(cursor, false);
        return plan(start, end, text, at, at);
    }
    return plan(start, end, text, place(anchor, anchor < cursor), place(cursor, cursor < anchor));
}

function unlinkPlan(index, anchor, cursor, start, end) {
    const line = index.lineAt(start);
    if (index.lineAt(end) !== line)
        return null;
    const lineStart = index.startOf(line);
    const links = /\[([^\]\n]*)\]\([^)\n]*\)/g;
    for (let found; (found = links.exec(index.lineText(line))) !== null;) {
        const from = lineStart + found.index;
        const to = from + found[0].length;
        if (start <= from || end >= to)
            continue;
        const place = offset => Math.max(from, Math.min(offset - 1, from + found[1].length));
        return plan(from, to, found[1], place(anchor), place(cursor));
    }
    return null;
}

// "[text](url)" around the selection, or takes apart the link it is in.
function linkPlan(index, read, anchor, cursor, placeholder, urlPlaceholder) {
    let start = Math.min(anchor, cursor);
    let end = Math.max(anchor, cursor);
    const unlink = unlinkPlan(index, anchor, cursor, start, end);
    if (unlink)
        return unlink;
    if (start === end) {
        const word = wordAt(index, cursor);
        if (word)
            [start, end] = word;
    }
    const text = read(start, end);
    const link = /^\[([^\]\n]*)\]\([^)\n]*\)$/.exec(text);
    if (link)
        return plan(start, end, link[1], start, start + link[1].length);
    if (/^(https?:\/\/|mailto:|www\.)\S+$/.test(text))
        return plan(start, end, "[" + placeholder + "](" + text + ")", start + 1, start + 1 + placeholder.length);
    const label = text.replace(/\s*\n\s*/g, " ") || placeholder;
    const at = start + label.length + 3;
    return plan(start, end, "[" + label + "](" + urlPlaceholder + ")", at, at + urlPlaceholder.length);
}

function imagePlan(index, read, anchor, cursor, alt, destination, urlPlaceholder) {
    const start = Math.min(anchor, cursor);
    const end = Math.max(anchor, cursor);
    const label = read(start, end).replace(/\s*\n\s*/g, " ") || alt;
    const target = destination ? markdownDestination(destination) : urlPlaceholder;
    const text = "![" + label + "](" + target + ")";
    if (destination)
        return plan(start, end, text, start + 2, start + 2 + label.length);
    const at = start + label.length + 4;
    return plan(start, end, text, at, at + target.length);
}

function markdownDestination(path) {
    if (!/[\s()<>]/.test(path))
        return path;
    return "<" + path.replace(/[<>\n]/g, c => encodeURIComponent(c)) + ">";
}

function relativePath(fromDir, target) {
    if (!fromDir || !target.startsWith("/"))
        return target;
    const from = fromDir.split("/").filter(part => part !== "");
    const to = target.split("/").filter(part => part !== "");
    let common = 0;
    while (common < from.length && common < to.length - 1 && from[common] === to[common])
        common++;
    if (common === 0)
        return target;
    return "../".repeat(from.length - common) + to.slice(common).join("/");
}
