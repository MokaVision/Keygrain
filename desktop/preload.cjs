const { contextBridge, ipcRenderer } = require("electron");

contextBridge.exposeInMainWorld("keygrain", {
    catalog: () => ipcRenderer.invoke("catalog"),
    audio: id => ipcRenderer.invoke("audio", id),
    globalInput: enabled => ipcRenderer.invoke("global-input", enabled),
    setEnabled: enabled => ipcRenderer.send("set-enabled", enabled),
    practiceLayout: fixed => ipcRenderer.send("practice-layout", fixed),
    onStroke: handler => ipcRenderer.on("stroke", (_, code, release) => handler(code, release)),
    onEnabled: handler => ipcRenderer.on("enabled", (_, enabled) => handler(enabled)),
    onPanel: handler => ipcRenderer.on("panel", (_, panel) => handler(panel)),
    onInputStopped: handler => ipcRenderer.on("input-stopped", () => handler()),
});
