const rows = [
    [2, "Digit", "1234567890"],
    [16, "Key", "QWERTYUIOP"],
    [30, "Key", "ASDFGHJKL"],
    [44, "Key", "ZXCVBNM"],
];
const common = new Map(rows.flatMap(([start, prefix, row]) =>
    [...row].map((letter, index) => [start + index, prefix + letter])
));
for (const [code, name] of Object.entries({
    1: "Escape", 12: "Minus", 13: "Equal", 14: "Backspace", 15: "Tab", 26: "BracketLeft",
    27: "BracketRight", 28: "Enter", 29: "ControlLeft", 39: "Semicolon", 40: "Quote",
    41: "Backquote", 42: "ShiftLeft", 43: "Backslash", 51: "Comma", 52: "Period",
    53: "Slash", 54: "ShiftRight", 55: "NumpadMultiply", 56: "AltLeft", 57: "Space",
    58: "CapsLock", 69: "NumLock", 70: "ScrollLock", 71: "Numpad7", 72: "Numpad8",
    73: "Numpad9", 74: "NumpadSubtract", 75: "Numpad4", 76: "Numpad5", 77: "Numpad6",
    78: "NumpadAdd", 79: "Numpad1", 80: "Numpad2", 81: "Numpad3", 82: "Numpad0",
    83: "NumpadDecimal", 86: "IntlBackslash", 87: "F11", 88: "F12",
})) common.set(Number(code), name);
for (let key = 1; key <= 10; key++) common.set(58 + key, "F" + key);

const extended = [
    [96, 0x11c, "NumpadEnter"], [97, 0x11d, "ControlRight"], [98, 0x135, "NumpadDivide"],
    [99, 0x137, "PrintScreen"], [100, 0x138, "AltRight"], [102, 0x147, "Home"],
    [103, 0x148, "ArrowUp"], [104, 0x149, "PageUp"], [105, 0x14b, "ArrowLeft"],
    [106, 0x14d, "ArrowRight"], [107, 0x14f, "End"], [108, 0x150, "ArrowDown"],
    [109, 0x151, "PageDown"], [110, 0x152, "Insert"], [111, 0x153, "Delete"],
    [119, 0x245, "Pause"], [125, 0x15b, "MetaLeft"], [126, 0x15c, "MetaRight"],
    [127, 0x15d, "ContextMenu"],
];
const linux = new Map(extended.map(([code, , name]) => [code, name]));
const windows = new Map(extended.map(([, code, name]) => [code, name]));

function physicalKey(code, platform) {
    return common.get(code) ?? (platform === "win32" ? windows : linux).get(code);
}
module.exports = { physicalKey };
