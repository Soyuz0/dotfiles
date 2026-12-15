ObjC.import("AppKit");

function run(argv) {
    const shell = Application.currentApplication();
    shell.includeStandardAdditions = true;
    const system = Application("System Events");
    const statePath = argv[0];
    const probe = argv[1] !== "event";
    const quote = value => "'" + String(value).replace(/'/g, "'\\''") + "'";
    const aerospace = args => shell.doShellScript(
        "/opt/homebrew/bin/aerospace " + args.map(quote).join(" ")
    );
    const list = args => JSON.parse(aerospace([
        "list-windows", ...args, "--json", "--format",
        "%{window-id} %{app-pid} %{workspace} %{window-title} %{window-is-fullscreen}"
    ]));
    let managed = {};
    try {
        managed = JSON.parse(ObjC.unwrap(
            $.NSString.stringWithContentsOfFileEncodingError(
                statePath, $.NSUTF8StringEncoding, null
            )
        ));
    } catch (_) {}
    function save() {
        $(JSON.stringify(managed)).writeToFileAtomicallyEncodingError(
            statePath, true, $.NSUTF8StringEncoding, null
        );
    }
    function restore(window) {
        const id = window["window-id"];
        if (managed[id] === window["app-pid"]) {
            aerospace(["layout", "--window-id", id, "tiling"]);
            delete managed[id];
        }
    }

    // AeroSpace fires its callback before applying the new workspace's layout.
    delay(0.25);
    const focused = list(["--focused"])[0];
    if (!focused) return;
    const windows = list(["--workspace", focused.workspace]);
    const alive = list(["--all"]);
    for (const id of Object.keys(managed)) {
        if (!alive.some(w => String(w["window-id"]) === id &&
            w["app-pid"] === managed[id])) delete managed[id];
    }
    // Do not float a window out of a multi-window tiling layout.
    if (focused["window-is-fullscreen"]) {
        save();
        return;
    }
    if (windows.length !== 1) {
        windows.forEach(restore);
        save();
        return;
    }

    const process = system.applicationProcesses.whose({
        unixId: focused["app-pid"]
    })[0];
    const matches = process.windows.whose({name: focused["window-title"]})();
    if (matches.length !== 1) return;
    const window = matches[0];
    const initialPosition = window.position();
    const initialSize = window.size();
    const screens = $.NSScreen.screens;
    const primaryHeight = screens.objectAtIndex(0).frame.size.height;
    let screen;
    for (let i = 0; i < screens.count; i++) {
        const candidate = screens.objectAtIndex(i);
        const f = candidate.frame;
        const x = initialPosition[0] + initialSize[0] / 2;
        const y = initialPosition[1] + initialSize[1] / 2;
        const top = primaryHeight - f.origin.y - f.size.height;
        if (x >= f.origin.x && x < f.origin.x + f.size.width &&
            y >= top && y < top + f.size.height) screen = candidate;
    }
    if (!screen) return;
    if (screen.frame.size.width / screen.frame.size.height < 2) {
        restore(focused);
        save();
        return;
    }
    // Re-test previously centered windows so wider content can fill the screen.
    if (probe && managed[focused["window-id"]] === focused["app-pid"]) {
        restore(focused);
        delay(0.15);
    }
    const size = window.size();
    const position = window.position();
    const visible = screen.visibleFrame;
    const width = visible.size.width - 16; // Existing 8px outer side gaps.
    const height = visible.size.height - 44 - 8 - 1;
    // A tiled window at full height that refuses the available width.
    // Leave ordinary full-width windows and small floating dialogs untouched.
    const alreadyManaged = managed[focused["window-id"]] === focused["app-pid"];
    if (size[0] >= width - 80) {
        restore(focused);
        save();
        return;
    }
    if (!alreadyManaged && Math.abs(size[1] - height) > 12) {
        save();
        return;
    }
    // Do not change a window if the user switched workspaces while we measured.
    if (list(["--focused"])[0]?.["window-id"] !== focused["window-id"]) {
        save();
        return;
    }
    if (!alreadyManaged) {
        aerospace(["layout", "--window-id", focused["window-id"], "floating"]);
        window.size = size; // Floating otherwise restores the app's original size.
    }
    const centered = [
        Math.round(visible.origin.x + (visible.size.width - size[0]) / 2),
        position[1]
    ];
    if (Math.abs(position[0] - centered[0]) > 1) window.position = centered;
    managed[focused["window-id"]] = focused["app-pid"];
    save();
}
