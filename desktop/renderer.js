const api = window.keygrain;
const profile = document.querySelector("#profile");
const preview = document.querySelector("#preview");
const volume = document.querySelector("#volume");
const sounds = document.querySelector("#sounds");
const releases = document.querySelector("#releases");
const stereo = document.querySelector("#stereo");
const globalInput = document.querySelector("#global");
const status = document.querySelector("#status");
const frame = document.querySelector("#practice-frame");
const mixButton = document.querySelector("#open-mixer");
const practiceButton = document.querySelector("#open-practice");
const context = new AudioContext();
const positions = new Map();
for (const row of ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]) {
    [...row].forEach((letter, index) => positions.set("Key" + letter, (index / (row.length - 1) * 2 - 1) * 0.62));
}

let profiles = [];
let active;
let voices = [];
let globalActive = false;
let globalFailed = false;
let loadRequest = 0;
let preferences = {};
try { preferences = JSON.parse(localStorage.getItem("settings") ?? "{}") ?? {}; } catch {}

function save() {
    localStorage.setItem("settings", JSON.stringify({
        profile: profile.value, volume: volume.value, sounds: sounds.checked, releases: releases.checked,
        stereo: stereo.checked, global: globalInput.checked,
    }));
}

function updateStatus() {
    status.textContent = !sounds.checked ? "Typing sounds paused."
        : globalFailed ? "Global playback unavailable. Sounds still work inside Keygrain."
        : globalActive ? "Typing sounds enabled in other apps."
        : "Typing sounds play inside Keygrain.";
}

function bufferFor(code, release) {
    if (!active) return;
    const phase = release ? "release" : "press";
    const { index } = active.item;
    const mapping = index.strikes[code] ?? index.strikes[index.fallback];
    const clip = mapping?.[phase];
    if (!clip) return;
    const id = `${clip.offset}:${clip.length}`;
    if (!active.buffers.has(id)) {
        const { offset, length } = clip;
        const buffer = context.createBuffer(1, length, 48000);
        const channel = buffer.getChannelData(0);
        for (let i = 0; i < length; i++) channel[i] = active.samples[offset + i] / 32768;
        active.buffers.set(id, buffer);
    }
    return active.buffers.get(id);
}

function play(code, release = false, audition = false) {
    if ((!sounds.checked && !audition) || (release && !releases.checked) || volume.value === "0") return;
    const buffer = bufferFor(code, release);
    if (!buffer) return;
    const source = context.createBufferSource();
    const gain = context.createGain();
    const pan = context.createStereoPanner();
    source.buffer = buffer;
    pan.pan.value = stereo.checked ? positions.get(code) ?? 0 : 0;
    gain.gain.value = Number(volume.value) / 100;
    source.connect(pan).connect(gain).connect(context.destination);
    if (voices.length >= 12) voices.shift().stop();
    voices.push(source);
    source.onended = () => { voices = voices.filter(voice => voice !== source); };
    source.start();
}

async function loadProfile() {
    const item = profiles.find(option => option.id === profile.value);
    const request = ++loadRequest;
    active = undefined;
    preview.disabled = true;
    document.querySelector("#profile-detail").textContent = item.detail;
    try {
        const samples = new Int16Array(Uint8Array.from(await api.audio(`${item.id}/samples.pcm`)).buffer);
        const buffers = new Map();
        if (request !== loadRequest) return;
        active = { item, samples, buffers };
        preview.disabled = false;
        updateStatus();
    } catch {
        if (request === loadRequest) status.textContent = "Couldn’t load this sound profile.";
    }
}

let monitoringRequest = 0;
async function updateMonitoring() {
    const request = ++monitoringRequest;
    const requested = globalInput.checked && sounds.checked;
    const result = await api.globalInput(requested);
    if (request !== monitoringRequest) return;
    globalActive = result;
    globalFailed = requested && !globalActive;
    updateStatus();
}

function setPanel(panel) {
    const practice = panel === "practice";
    api.practiceLayout(practice);
    document.querySelector("#mixer").hidden = practice;
    mixButton.setAttribute("aria-pressed", !practice);
    practiceButton.setAttribute("aria-pressed", practice);
    frame.hidden = !practice;
    document.body.classList.toggle("practice", practice);
    if (practice && !frame.hasAttribute("src")) frame.src = "../Shared/Practice/index.html";
    else if (practice) frame.contentDocument.querySelector("#typing")?.focus();
}

function connectTyping(targetWindow) {
    targetWindow.addEventListener("keydown", event => {
        if (!event.repeat) {
            void context.resume();
            if (!globalActive) play(event.code);
        }
    });
    targetWindow.addEventListener("keyup", event => {
        if (!globalActive) play(event.code, true);
    });
    targetWindow.addEventListener("pointerdown", () => { void context.resume(); });
}

connectTyping(window);
frame.addEventListener("load", () => {
    if (!frame.hasAttribute("src")) return;
    connectTyping(frame.contentWindow);
    frame.contentWindow.addEventListener("close-typing-test", () => {
        setPanel("mixer");
        practiceButton.focus();
    });
    frame.contentDocument.querySelector("#typing")?.focus();
});
mixButton.addEventListener("click", () => setPanel("mixer"));
practiceButton.addEventListener("click", () => setPanel("practice"));
preview.addEventListener("click", async () => {
    await context.resume();
    play("Space", false, true);
    setTimeout(() => play("Space", true, true), 85);
});
api.onStroke((code, release) => {
    if (globalActive) play(code, release);
});
api.onInputStopped(() => {
    globalActive = false;
    globalFailed = globalInput.checked && sounds.checked;
    updateStatus();
});
api.onEnabled(enabled => {
    sounds.checked = enabled;
    save();
    void updateMonitoring();
});
api.onPanel(setPanel);

async function initialize() {
    const catalog = await api.catalog();
    profiles = catalog.profiles;
    for (const item of profiles) profile.add(new Option(item.title, item.id));
    const savedProfile = preferences.profile === "creamy-by-davxno" ? "ink-black" : preferences.profile;
    if (profiles.some(item => item.id === savedProfile)) profile.value = savedProfile;
    volume.value = preferences.volume ?? 65;
    sounds.checked = preferences.sounds ?? true;
    releases.checked = preferences.releases ?? true;
    stereo.checked = preferences.stereo ?? true;
    globalInput.checked = catalog.globalAvailable && preferences.global === true;
    document.querySelector("#global-option").hidden = !catalog.globalAvailable;
    const level = document.querySelector("#volume-value");
    level.textContent = volume.value + "%";
    for (const input of [profile, sounds, releases, stereo, globalInput]) input.addEventListener("change", save);
    volume.addEventListener("input", () => { level.textContent = volume.value + "%"; save(); });
    sounds.addEventListener("change", () => {
        api.setEnabled(sounds.checked);
        void updateMonitoring();
    });
    globalInput.addEventListener("change", updateMonitoring);
    profile.addEventListener("change", loadProfile);
    api.setEnabled(sounds.checked);
    await loadProfile();
    await updateMonitoring();
}

initialize().catch(() => { status.textContent = "Couldn’t open the sound library."; });
