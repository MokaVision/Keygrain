const { spawnSync } = require("node:child_process");

const source = "desktop/key-events.c";
const command = process.platform === "win32"
    ? ["cl", "/nologo", "/O2", "/Fodesktop\\key-events.obj", "/Fedesktop\\key-events.exe", source, "user32.lib"]
    : process.platform === "linux"
        ? ["cc", "-O2", "-Wall", "-Wextra", source, "-o", "desktop/key-events", "-lXtst", "-lX11"]
        : null;

if (!command) {
    console.error("Use ./build.sh for the native macOS release.");
    process.exit(1);
}
const [compiler, ...args] = command;
const result = spawnSync(compiler, args, { stdio: "inherit" });
if (result.error) console.error(result.error.message);
process.exit(result.status ?? 1);
