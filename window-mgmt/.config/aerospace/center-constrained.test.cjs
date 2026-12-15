// Run with: node --test center-constrained.test.cjs
const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const path = require("node:path");
const source = fs.readFileSync(path.join(__dirname, "center-constrained.js"), "utf8");

function simulate(options = {}) {
    const record = {
        "window-id": 1, "app-pid": 100, workspace: "I",
        "window-title": "Video", "window-is-fullscreen": false,
        ...options.record,
    };
    let size = options.size || [2409, 1387];
    let position = options.position || [8, 44];
    let saved = options.managed || {};
    const actions = [];
    const window = {};
    Object.defineProperties(window, {
        size: { get: () => () => size, set: value => { size = value; } },
        position: { get: () => () => position, set: value => { position = value; } },
    });
    const windows = options.windows || [record];
    let focusedQueries = 0;
    const shell = {
        doShellScript(command) {
            const args = [...command.matchAll(/'([^']*)'/g)].map(m => m[1]);
            if (args[0] === "list-windows") {
                if (args.includes("--focused")) {
                    focusedQueries++;
                    return JSON.stringify(options.switchFocus && focusedQueries > 1
                        ? [{ ...record, "window-id": 2 }] : [record]);
                }
                return JSON.stringify(windows);
            }
            actions.push(args);
            if (args.at(-1) === "tiling") size = options.tileSize || size;
            if (args.at(-1) === "floating") size = [900, 500];
            return "";
        },
    };
    const system = { applicationProcesses: { whose: () => [{
        windows: { whose: () => () => [window] },
    }] } };
    const application = () => system;
    application.currentApplication = () => shell;
    const dollar = value => ({
        writeToFileAtomicallyEncodingError() { saved = JSON.parse(value); },
    });
    const frame = {
        origin: { x: 0, y: 0 },
        size: { width: options.screenWidth || 3440, height: 1440 },
    };
    dollar.NSScreen = { screens: {
        count: 1, objectAtIndex: () => ({ frame, visibleFrame: frame }),
    } };
    dollar.NSString = {
        stringWithContentsOfFileEncodingError: () => JSON.stringify(saved),
    };
    const context = vm.createContext({
        Application: application, $: dollar,
        ObjC: { import() {}, unwrap: value => value }, delay() {},
    });
    vm.runInContext(source, context);
    context.run(["/unused/state.json", options.mode || "focus"]);
    return { size, position, actions, managed: saved };
}

test("full-width windows keep the ultrawide aspect ratio", () => {
    const result = simulate({ size: [3424, 1387] });
    assert.deepEqual(result.size, [3424, 1387]);
    assert.deepEqual(result.actions, []);
});

test("a constrained video keeps its size and gets equal side margins", () => {
    const result = simulate();
    assert.equal(result.size[0], 2409);
    assert.equal(result.size[1], 1387);
    assert.equal(result.position[0], 516);
    assert.equal(result.position[1], 44);
    assert.deepEqual(result.managed, { 1: 100 });
});

test("small floating dialogs are left alone", () => {
    assert.deepEqual(simulate({ size: [900, 500] }).actions, []);
});

test("adding a second window restores normal tiling", () => {
    const windows = [
        { "window-id": 1, "app-pid": 100 },
        { "window-id": 2, "app-pid": 200 },
    ];
    const result = simulate({ windows, managed: { 1: 100 } });
    assert.deepEqual(result.actions, [["layout", "--window-id", "1", "tiling"]]);
    assert.deepEqual(result.managed, {});
});

test("moving a centered window to a regular display restores tiling", () => {
    const result = simulate({ screenWidth: 2560, managed: { 1: 100 } });
    assert.deepEqual(result.actions, [["layout", "--window-id", "1", "tiling"]]);
});

test("a centered window that now supports ultrawide is no longer constrained", () => {
    const result = simulate({ managed: { 1: 100 }, tileSize: [3424, 1387] });
    assert.deepEqual(result.actions, [["layout", "--window-id", "1", "tiling"]]);
    assert.deepEqual(result.managed, {});
});

test("fullscreen windows are not changed", () => {
    const result = simulate({
        managed: { 1: 100 }, record: { "window-is-fullscreen": true },
    });
    assert.deepEqual(result.actions, []);
});

test("a focus switch during measurement cancels centering", () => {
    assert.deepEqual(simulate({ switchFocus: true }).actions, []);
});

test("resize events recenter without repeatedly switching tiling modes", () => {
    const result = simulate({
        mode: "event", managed: { 1: 100 }, size: [2199, 1269],
    });
    assert.deepEqual(result.actions, []);
    assert.equal(result.position[0], 621);
    assert.equal(result.size[0], 2199);
});

test("an already-centered window stays unchanged on observer notifications", () => {
    const result = simulate({
        mode: "event", managed: { 1: 100 }, position: [516, 44],
    });
    assert.deepEqual(result.actions, []);
    assert.deepEqual(result.position, [516, 44]);
});

test("a resize to full ultrawide width restores normal tiling", () => {
    const result = simulate({
        mode: "event", managed: { 1: 100 }, size: [3424, 1387],
    });
    assert.deepEqual(result.actions, [["layout", "--window-id", "1", "tiling"]]);
    assert.deepEqual(result.managed, {});
});
