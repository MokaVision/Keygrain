const { app, BrowserWindow, Menu, Tray, ipcMain, nativeImage, net, protocol, session } = require("electron");
const { access, readFile, readdir } = require("node:fs/promises");
const { spawn } = require("node:child_process");
const { createInterface } = require("node:readline");
const path = require("node:path");
const { pathToFileURL } = require("node:url");
const { physicalKey } = require("./keys.cjs");

const assets = app.isPackaged ? process.resourcesPath : path.join(__dirname, "..", "Support");
const packsDir = path.join(assets, "SoundPacks");
const origin = "keygrain://app";
const inputHelper = path.join(app.isPackaged ? process.resourcesPath : __dirname,
    process.platform === "win32" ? "key-events.exe" : "key-events");
const pages = new Set([
    "/desktop/index.html", "/desktop/desktop.css", "/desktop/renderer.js",
    "/Shared/Practice/index.html", "/Shared/Practice/practice.css",
    "/Shared/Practice/round.js", "/Shared/Practice/practice.js",
]);
protocol.registerSchemesAsPrivileged([{ scheme: "keygrain", privileges: { standard: true, secure: true } }]);
const profiles = [];

let window;
let tray;
let hook;
let enabled = true;
let quitting = false;
let mixerBounds;

function hookContextAvailable() {
    return process.platform === "win32" || (
        process.platform === "linux" && Boolean(process.env.DISPLAY) &&
        !process.env.WAYLAND_DISPLAY && process.env.XDG_SESSION_TYPE !== "wayland"
    );
}

async function monitorGlobalInput(requested) {
    if (hook) {
        if (requested) return hook.ready;
        hook.process.kill();
        hook = undefined;
    }
    if (!requested || !hookContextAvailable()) return false;
    const child = spawn(inputHelper, [String(process.pid)], { stdio: ["ignore", "pipe", "ignore"], windowsHide: true });
    const current = { process: child };
    hook = current;
    current.ready = new Promise(resolve => {
        const timeout = setTimeout(() => { child.kill(); resolve(false); }, 2000);
        const end = () => {
            clearTimeout(timeout);
            resolve(false);
            if (hook === current) {
                hook = undefined;
                if (window && !window.isDestroyed()) window.webContents.send("input-stopped");
            }
        };
        child.once("error", end);
        child.once("exit", end);
        const lines = createInterface({ input: child.stdout });
        const held = new Set();
        lines.on("line", line => {
            if (line === "ready") { clearTimeout(timeout); resolve(true); return; }
            const match = /^(\d{1,3}) ([01])$/.exec(line);
            if (!match || hook !== current || !enabled || window.isDestroyed()) return;
            const code = Number(match[1]);
            const release = match[2] === "1";
            if (release ? !held.delete(code) : held.has(code)) return;
            if (!release) held.add(code);
            window.webContents.send("stroke", physicalKey(code, process.platform) ?? "", release);
        });
    });
    return current.ready;
}

const files = new Map();
async function loadCatalog() {
    const directories = await readdir(packsDir, { withFileTypes: true });
    for (const entry of directories) {
        if (!entry.isDirectory()) continue;
        const root = path.join(packsDir, entry.name);
        const index = JSON.parse(await readFile(path.join(root, "index.json"), "utf8"));
        await access(path.join(root, "samples.pcm"));
        files.set(`${entry.name}/samples.pcm`, path.join(root, "samples.pcm"));
        profiles.push({ id: entry.name, title: index.title, detail: index.author, index });
    }
    profiles.sort((a, b) => a.title.localeCompare(b.title));
}

function updateTray() {
    tray.setContextMenu(Menu.buildFromTemplate([
        { label: "Open mixer", click: () => { window.show(); window.webContents.send("panel", "mixer"); } },
        { label: "Typing Test", click: () => { window.show(); window.webContents.send("panel", "practice"); } },
        { label: "Typing sounds", type: "checkbox", checked: enabled, click: item => {
            enabled = item.checked;
            window.webContents.send("enabled", enabled);
        } },
        { type: "separator" },
        { label: "Quit Keygrain", click: () => app.quit() },
    ]));
}

if (!app.requestSingleInstanceLock()) app.quit();
else {
    app.on("second-instance", () => window?.show());
    app.on("before-quit", () => { quitting = true; monitorGlobalInput(false); });
    app.whenReady().then(async () => {
        await loadCatalog();
        session.defaultSession.setPermissionRequestHandler((_, __, callback) => callback(false));
        protocol.handle("keygrain", request => {
            const url = new URL(request.url);
            if (url.hostname !== "app" || !pages.has(url.pathname)) return new Response(null, { status: 404 });
            return net.fetch(pathToFileURL(path.join(app.getAppPath(), url.pathname)).href);
        });
        window = new BrowserWindow({
            width: 800,
            height: 650,
            minWidth: 520,
            minHeight: 470,
            backgroundColor: "#131517",
            title: "Keygrain",
            autoHideMenuBar: true,
            webPreferences: {
                preload: path.join(__dirname, "preload.cjs"),
                contextIsolation: true,
                sandbox: true,
                backgroundThrottling: false,
                autoplayPolicy: "no-user-gesture-required",
            },
        });
        if (process.platform !== "darwin") Menu.setApplicationMenu(null);
        window.webContents.setWindowOpenHandler(() => ({ action: "deny" }));
        window.webContents.on("will-frame-navigate", event => {
            if (event.url !== origin + "/Shared/Practice/index.html") event.preventDefault();
        });

        const globalAvailable = hookContextAvailable() && await access(inputHelper).then(() => true, () => false);
        ipcMain.handle("catalog", () => ({ profiles, globalAvailable }));
        ipcMain.handle("audio", (_, id) => {
            const file = files.get(id);
            if (!file) throw new Error("Unknown recording");
            return readFile(file);
        });
        ipcMain.handle("global-input", (_, requested) => monitorGlobalInput(requested === true));
        ipcMain.on("set-enabled", (_, value) => { enabled = value === true; updateTray(); });
        ipcMain.on("practice-layout", (_, fixed) => {
            if (fixed === true && !mixerBounds) {
                mixerBounds = window.getNormalBounds();
                if (window.isMaximized()) window.unmaximize();
                window.setSize(800, 600);
                window.setResizable(false);
                window.setMaximizable(false);
            } else if (fixed === false && mixerBounds) {
                window.setResizable(true);
                window.setMaximizable(true);
                window.setBounds(mixerBounds);
                mixerBounds = undefined;
            }
        });

        tray = new Tray(nativeImage.createFromPath(path.join(__dirname, "icon.png")).resize({ width: 20, height: 20 }));
        tray.setToolTip("Keygrain");
        tray.on("click", () => window.show());
        updateTray();
        window.on("close", event => {
            if (!quitting && hook) { event.preventDefault(); window.hide(); }
            else if (!quitting) app.quit();
        });
        await window.loadURL(origin + "/desktop/index.html");
    }).catch(error => {
        console.error(error.message);
        app.exit(1);
    });
}
