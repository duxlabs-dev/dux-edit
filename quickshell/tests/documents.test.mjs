import { test } from "node:test";
import assert from "node:assert/strict";
import { loadSingleton } from "./load.mjs";

function documents(overrides = {}) {
    const scope = {
        tabs: [],
        currentIndex: -1,
        nextTabId: 1,
        resumed: true,
        restored: true,
        pendingOpens: [],
        SessionData: {},
        AppPaths: { baseName: path => path.split("/").at(-1) },
        ...overrides,
    };
    const context = loadSingleton("../Services/Documents.qml", scope);
    context.pristineDraft = () => null;
    context.activate = index => { context.currentIndex = index; };
    context.addTab = properties => {
        const doc = { pendingLine: 0, pendingColumn: 0, recoveredDirty: false, ...properties };
        context.tabs.push(doc);
        return doc;
    };
    return context;
}

test("cycling wraps around both ends and needs two tabs", () => {
    const context = documents({ tabs: [{}, {}, {}], currentIndex: 2 });
    context.cycle(1);
    assert.equal(context.currentIndex, 0);
    context.cycle(-1);
    assert.equal(context.currentIndex, 2);
    context.cycle(-5);
    assert.equal(context.currentIndex, 0);
    const single = documents({ tabs: [{}], currentIndex: 0 });
    single.cycle(1);
    assert.equal(single.currentIndex, 0);
});

test("each requested file keeps its line and column until activation", () => {
    const context = documents();
    context.openPaths(["/a", "/b"], 3, 0, false, [{ line: 3 }, { line: 9, column: 2 }]);
    assert.equal(context.tabs[0].pendingLine, 3);
    assert.equal(context.tabs[1].pendingLine, 9);
    assert.equal(context.tabs[1].pendingColumn, 2);
    assert.equal(context.currentIndex, 0);
});

test("queued opens preserve per-file positions and legacy first-file fallback", () => {
    const context = documents({ resumed: false });
    context.openPaths(["/a", "/b"], 5, 4, true, [{}, { line: 9 }]);
    context.resumed = true;
    context.start();
    assert.equal(context.tabs[0].pendingLine, 5);
    assert.equal(context.tabs[0].pendingColumn, 4);
    assert.equal(context.tabs[1].pendingLine, 9);
    assert.equal(context.tabs[1].mustExist, true);
});

test("positions on already loaded files are applied to their own editors", () => {
    const moves = [];
    const context = documents({
        tabs: ["/a", "/b"].map(path => ({
            path, loaded: true, editor: { gotoLine: (line, column) => moves.push([path, line, column]) },
        })),
    });
    context.openPaths(["/a", "/b"], 3, 1, false, [{ line: 3, column: 1 }, { line: 9, column: 2 }]);
    assert.deepEqual(moves, [["/a", 3, 1], ["/b", 9, 2]]);
    assert.equal(context.tabs[1].pendingLine, 0);
});

test("restored dirty state comes from swap metadata without loading background tabs", () => {
    let reply;
    const context = documents({
        SessionData: {
            tabs: [
                { path: "/a", swapId: "changed", dirty: false },
                { path: "/b", swapId: "saved", dirty: true },
            ],
            currentIndex: 0,
            dmsImportOffered: true,
        },
        SettingsData: { restoreSession: true },
        Backend: { call: (method, params, callback) => {
            assert.equal(method, "recovery.list");
            reply = callback;
        } },
        ToastService: { show: () => assert.fail("known swaps are not orphan recovery") },
    });
    context.restoreSession();
    reply({ ok: true, items: [{ swapId: "changed", path: "/a" }] });
    assert.deepEqual(context.tabs.map(doc => doc.recoveredDirty), [true, false]);
    assert.ok(context.tabs.every(doc => !doc.loaded && !doc.loading));
    context.storeSession();
    assert.ok(context.SessionData.tabs.every(entry => !Object.hasOwn(entry, "dirty")));
});

test("recovery metadata never clears dirty state held by an active document", () => {
    let reply;
    const context = documents({
        tabs: [
            { swapId: "loaded", loaded: true, recoveredDirty: true },
            { swapId: "loading", loading: true, recoveredDirty: true },
            { swapId: "held", held: true, recoveredDirty: true },
            { swapId: "closing", closing: true, recoveredDirty: true },
        ],
        Backend: { call: (method, params, callback) => { reply = callback; } },
    });
    context.offerRecovery();
    context.tabs[0].loaded = false;
    reply({ ok: true, items: [] });
    assert.ok(context.tabs.every(doc => doc.recoveredDirty));
});

test("an authoritative open result retires pending crash metadata", () => {
    const context = loadSingleton("../Services/EditorDocument.qml", {
        recoveryPending: true,
        title: "",
        existed: false,
        textLoaded: () => {},
    });
    context.applyOpenResult({
        docId: "d1", swapId: "recovered", path: "/a", title: "a",
        encoding: "utf-8", bom: false, eol: "lf", mixedEol: false,
        writable: true, elevated: false, version: 0, dirty: true, text: "",
    });
    assert.equal(context.recoveryPending, false);
    assert.equal(context.recoveredDirty, true);
});

test("Markdown file links require an existing file", () => {
    const opened = [];
    const context = documents();
    context.openPaths = (...args) => opened.push(args);
    context.openMarkdownLink("missing.md", "/notes");
    context.openMarkdownLink("file:///notes/missing%20file.md#section", "/notes");
    context.openMarkdownLink("../other.md", "/notes/sub");
    assert.deepEqual(structuredClone(opened), [
        [["/notes/missing.md"], 0, 0, true],
        [["/notes/missing file.md"], 0, 0, true],
        [["/notes/other.md"], 0, 0, true],
    ]);
});

test("a missing Markdown link is discarded with the existing missing-file error", () => {
    const errors = [];
    const removedRecent = [];
    const closed = [];
    const context = documents({
        closedTabs: [],
        closedTabLimit: 20,
        autosaveDoc: null,
        tabModel: { remove: () => {} },
        SessionData: { removeRecent: path => removedRecent.push(path) },
        I18n: { tr: text => ({ arg: name => text.replace("%1", name) }) },
        ToastService: { showError: text => errors.push(text) },
    });
    context.loaded = () => {};
    context.newDraft = () => {};
    context.openMarkdownLink("missing.md", "/notes");
    const doc = context.tabs[0];
    Object.assign(doc, {
        loaded: true, dirty: false, cursorPosition: 0,
        close: discard => closed.push(discard), release: () => {},
    });
    context.handleOpen(doc, null, { ok: true, missing: true }, null);
    assert.equal(context.tabs.length, 0);
    assert.deepEqual(closed, [true]);
    assert.deepEqual(removedRecent, ["/notes/missing.md"]);
    assert.deepEqual(errors, ["missing.md no longer exists."]);
    assert.equal(context.closedTabs.length, 0);
});

test("even a clean tab keeps its text until the user resolves a disk change", () => {
    const doc = { loaded: true, dirty: false, conflict: "" };
    const context = documents({ autosaveDoc: null });
    context.reloadFromDisk = () => assert.fail("automatic reload drops the open copy");
    context.fileChanged(doc, "modified");
    assert.equal(doc.conflict, "modified");
});

test("clearing the last character in a draft still asks before closing it", () => {
    const doc = { loaded: true, dirty: true, isDraft: true, charCount: 0,
        close: () => assert.fail("discarded without asking") };
    let asked;
    const context = documents({ tabs: [doc], closeConfirmationNeeded: tab => { asked = tab; } });
    context.closeTab(0, false);
    assert.equal(asked, doc);
});

test("switching away checkpoints the last edit of an untitled draft even with autosave off", () => {
    const calls = [];
    const draft = { docId: "d1", loaded: true, dirty: true, isDraft: true, version: 7, recoverable: true };
    const context = loadSingleton("../Services/Documents.qml", {
        current: draft, currentIndex: 0, tabs: [draft, { loaded: true }], useCount: 0, resumed: false, autosaveDoc: null,
        Backend: { notify: (method, params) => calls.push([method, params]) },
    });
    context.activate(1);
    assert.deepEqual(structuredClone(calls), [["doc.flush", { docId: "d1", version: 7 }]]);
});

test("autosave retries the current text after repairing a desynced mirror", () => {
    let saves = 0;
    const doc = {
        loaded: true, dirty: true, writable: true, conflict: "", editor: {},
        save: (_, reply) => reply(++saves === 1 ? { code: "DESYNC" } : { ok: true }),
        resync: reply => reply?.({ ok: true }),
    };
    const context = documents({
        SettingsData: { autoSave: true }, autosaveTimer: { stop() {} }, autosaveDoc: doc,
    });
    context.autosaveNow(null);
    assert.equal(saves, 2);
    assert.equal(doc.autoSaved, true);
});

test("a change during an in-flight save gets a second autosave after the tab switch", () => {
    const requests = [];
    const context = documents({ SettingsData: { autoSave: true }, autosaveTimer: { stop() {} } });
    const doc = loadSingleton("../Services/EditorDocument.qml", {
        Documents: context, docId: "d1", loaded: true, dirty: true, saving: false, reloading: false, conflict: "",
        writable: true, version: 1, editor: null, saved() {},
        Backend: { call: (method, params, reply) => requests.push({ method, params, reply }) },
    });
    doc.save({}, null);
    doc.version = 2;
    context.autosaveDoc = doc;
    context.autosaveNow(null);
    assert.equal(requests.length, 1);
    requests[0].reply({ ok: true, path: "/note", version: 1 });
    assert.equal(requests.length, 2);
    assert.equal(requests[1].params.version, 2);
});

test("secondary windows leave the primary session and its unopened recoveries alone", () => {
    const context = documents({
        SettingsData: { restoreSession: true },
        SessionData: { ephemeral: true, tabs: [{ swapId: "primary", title: "Untitled" }] },
        Backend: { call: () => assert.fail("secondary window scanned the primary swaps") },
    });
    context.restoreSession();
    assert.equal(context.tabs.length, 0);
});

test("a draft brought back after a failed close can retry storage on the next quit", () => {
    const doc = loadSingleton("../Services/EditorDocument.qml", {
        docId: "d1", version: 3, held: true, loaded: false, swapFailed: true, textLoaded() {},
        Backend: { call: (method, params, reply) => reply({ ok: true, version: 3, text: "draft" }) },
    });
    doc.reattach(null, null, false);
    assert.equal(doc.loaded, true);
    assert.equal(doc.swapFailed, false);
});

test("closing a secondary window with unsaved tabs asks first", () => {
    const prompts = [];
    let closed = 0;
    const context = documents({
        tabs: [{ dirty: true, title: "notes.txt" }, { dirty: false }],
        SessionData: { ephemeral: true }, Backend: { lost: false },
        I18n: { tr: text => ({ arg: value => text.replace("%1", value) }) },
        promptRequested: request => prompts.push(request),
    });
    assert.equal(context.quitAsks(), true);
    context.confirmQuit(() => closed++);
    assert.equal(closed, 0);
    assert.equal(prompts.length, 1);
    prompts[0].actions[0].run();
    assert.equal(closed, 1);

    context.SessionData.ephemeral = false;
    context.confirmQuit(() => closed++);
    assert.equal(closed, 2, "the main window restores its tabs from the session");
});

test("a suspend during an in-flight save still autosaves the edits made after it", () => {
    const requests = [];
    const forget = { forget() {} };
    const doc = loadSingleton("../Services/EditorDocument.qml", {
        docId: "d1", loaded: true, dirty: true, saving: false, reloading: false, conflict: "", version: 1,
        editor: { getText: () => "v2" }, saved() {}, settle() {}, Highlight: forget, Spell: forget,
        Qt: { md5: text => "md5:" + text },
        Backend: { call: (method, params, reply) => requests.push({ method, params, reply }) },
    });
    doc.save({}, null);
    doc.version = 2;
    doc.stash(true, null);
    assert.deepEqual(requests.map(request => request.method), ["doc.save"]);
    requests[0].reply({ ok: true, path: "/note", version: 1 });
    assert.deepEqual(requests.map(request => request.method), ["doc.save", "doc.save"]);
    assert.equal(requests[1].params.version, 2);
    assert.equal(requests[1].params.md5, "md5:v2");
    doc.dirty = false;
    requests[1].reply({ ok: true, path: "/note", version: 2 });
    assert.deepEqual(requests.map(request => request.method), ["doc.save", "doc.save", "doc.close"]);

    requests.length = 0;
    Object.assign(doc, { docId: "d2", loaded: true, dirty: true, version: 1 });
    doc.save({}, null);
    doc.stash(true, null);
    doc.dirty = false;
    requests[0].reply({ ok: true, path: "/note", version: 1 });
    assert.deepEqual(requests.map(request => request.method), ["doc.save", "doc.close"], "nothing changed after the save left");
});


function liveDocument(context, requests, properties) {
    const forget = { forget() {} };
    return loadSingleton("../Services/EditorDocument.qml", {
        Documents: context, docId: "d1", tabId: 1, path: "/note", swapId: "s1", title: "note", loaded: true, dirty: true,
        saving: false, reloading: false, closing: false, conflict: "", writable: true, recoverable: true, version: 1,
        cursorPosition: 0, pendingEol: "", orphaned: false, loading: false, afterStash: null, queuedLoad: null,
        editor: { getText: () => "text" }, saved() {}, textLoaded() {},
        Highlight: forget, Spell: forget, Qt: { md5: text => "md5:" + text },
        Backend: { call: (method, params, reply) => requests.push({ method, params, reply }) },
        ...properties,
    });
}

function suspendable(overrides = {}) {
    const session = { flushed: [], addRecent() {}, flush() { this.flushed.push(this.tabs.map(tab => tab.path)); } };
    return documents({
        SessionData: session, SettingsData: { autoSave: true, flush() {} }, PluginService: {},
        autosaveTimer: { stop() {} }, autosaveDoc: null, ...overrides,
    });
}

test("closing the window autosaves an edit whose autosave waited behind a save", () => {
    const requests = [];
    const context = suspendable();
    const doc = liveDocument(context, requests);
    context.tabs.push(doc);
    doc.save({}, null);
    doc.version = 2;
    context.autosaveDoc = doc;
    context.autosaveNow(null);
    let failed;
    context.suspend(docs => { failed = docs; });
    requests[0].reply({ ok: true, path: "/note", version: 1 });
    assert.deepEqual(requests.map(request => request.method), ["doc.save", "doc.save"]);
    assert.equal(requests[1].params.version, 2);
    doc.dirty = false;
    requests[1].reply({ ok: true, path: "/note", version: 2 });
    assert.deepEqual(requests.map(request => request.method), ["doc.save", "doc.save", "doc.close"]);
    requests[2].reply({ ok: true });
    assert.equal(failed.length, 0);
});

test("quitting during a Save As leaves the session on the saved file", () => {
    const requests = [];
    const context = suspendable({ SettingsData: { autoSave: false, flush() {} } });
    const doc = liveDocument(context, requests, { path: "", isDraft: true });
    context.tabs.push(doc);
    context.saveWith(doc, { path: "/home/u/note.txt" }, null, false);
    let quit = false;
    context.suspend(() => { quit = true; });
    requests[0].reply({ ok: true, path: "/home/u/note.txt", title: "note.txt", version: 1 });
    requests[1].reply({ ok: true });
    assert.equal(quit, true);
    assert.deepEqual(context.SessionData.flushed, [[""], ["/home/u/note.txt"]]);
});

test("a save as administrator that ends during a stash is not followed by another one", () => {
    const requests = [];
    const doc = liveDocument(null, requests);
    doc.save({ path: "/etc/note", elevated: true }, null);
    doc.version = 2;
    doc.stash(true, null);
    requests[0].reply({ ok: true, path: "/etc/note", elevated: true, version: 1 });
    assert.deepEqual(requests.map(request => request.method), ["doc.save", "doc.close"]);
});

test("a reload that answers after the stash leaves the document unloaded", () => {
    const requests = [];
    const doc = liveDocument(null, requests, { dirty: false, editor: null });
    doc.reload({}, null);
    doc.stash(false, null);
    assert.deepEqual(requests.map(request => request.method), ["doc.reload", "doc.close"]);
    requests[0].reply({ ok: true, docId: "d1", swapId: "s1", path: "/note", title: "note", version: 1, text: "" });
    assert.equal(doc.loaded, false);
    requests[1].reply({ ok: true });
    assert.equal(doc.loaded, false);
});

test("approving one large draft does not approve the next", () => {
    const loads = [];
    const asked = [];
    const context = documents({ approvedLarge: {}, largeFileConfirmationNeeded: doc => asked.push(doc) });
    context.load = (doc, options) => loads.push([doc, options.force]);
    const [first, second] = [{ path: "", swapId: "a" }, { path: "", swapId: "b" }];
    context.tabs.push(first, second);
    context.confirmLargeFile(first);
    context.handleOpen(second, {}, { ok: false, code: "CONFIRM_LARGE", size: 1 }, null);
    assert.deepEqual(asked, [second]);
    context.handleOpen(first, {}, { ok: false, code: "CONFIRM_LARGE", size: 1 }, null);
    assert.deepEqual(loads, [[first, true], [first, true]]);
});

test("closing a secondary window asks about a clean tab whose file changed on disk", () => {
    const context = documents({
        tabs: [{ dirty: false, conflict: "modified", title: "notes.txt" }, { dirty: false, conflict: "" }],
        SessionData: { ephemeral: true }, Backend: { lost: false },
    });
    assert.deepEqual(context.unsavedInWindow().map(doc => doc.title), ["notes.txt"]);
});
