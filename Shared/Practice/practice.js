const input = document.querySelector("#typing");
const prompt = document.querySelector("#prompt");
const track = document.querySelector("#prompt-track");
const practice = document.querySelector("#practice");
const caret = document.querySelector("#caret");
const results = document.querySelector("#results");
const liveMetrics = document.querySelector("#live-metrics");
const restart = document.querySelector("#restart");
const instruction = document.querySelector("#instruction");
const spokenPrompt = document.querySelector("#spoken-prompt");
const time = document.querySelector("#seconds");
const wpm = document.querySelector("#wpm");
const accuracy = document.querySelector("#accuracy");
const durationButtons = [...document.querySelectorAll("[data-duration]")];
let marks = [];
let round;
let timer;

function appendWords(text) {
    for (const word of text.trimEnd().split(" ")) {
        const wrapper = document.createElement("span");
        wrapper.className = "word";
        for (const letter of word + " ") {
            const span = document.createElement("span");
            span.textContent = letter;
            marks.push(span);
            wrapper.append(span);
        }
        track.append(wrapper);
    }
}

function scrollWords() {
    if (!prompt.clientWidth) return;
    if (!marks[round.marks.length]) appendWords(round.extend());
    const currentWord = marks[round.marks.length].parentElement;
    const lineHeight = Number.parseFloat(getComputedStyle(prompt).lineHeight);
    const row = Math.round(currentWord.offsetTop / lineHeight);
    const top = Math.max(0, row - 1) * lineHeight;
    while (track.getBoundingClientRect().height + 0.5 < top + 4 * lineHeight) {
        appendWords(round.extend());
    }
    prompt.scrollTop = top;
    const letter = marks[round.marks.length].getBoundingClientRect();
    const panel = practice.getBoundingClientRect();
    caret.style.transform = `translate(${letter.left - panel.left - 2}px, ${letter.top - panel.top}px)`;

    const visibleWords = [];
    for (let word = currentWord; word && word.offsetTop < top + 3 * lineHeight - 0.5; word = word.nextElementSibling) {
        visibleWords.push(word.textContent.trimEnd());
    }
    const spoken = visibleWords.join(" ");
    if (spoken !== spokenPrompt.textContent) spokenPrompt.textContent = spoken;
}

function paintMarks() {
    scrollWords();
    marks.forEach((span, index) => {
        const mark = round.marks[index];
        span.className = index === round.marks.length ? "current" : mark === undefined ? "" : mark ? "hit" : "miss";
    });
}

function tick() {
    const stats = round.stats(performance.now());
    time.textContent = stats.seconds;
    wpm.textContent = stats.wpm;
    accuracy.textContent = stats.accuracy === null ? "—" : `${stats.accuracy}%`;
    if (stats.seconds === 0) {
        clearInterval(timer);
        if (!results.hidden) return;
        instruction.textContent = `Round complete. ${stats.wpm} words per minute, ${stats.accuracy}% accuracy.`;
        document.querySelector("#final-wpm").textContent = stats.wpm;
        document.querySelector("#final-accuracy").textContent = stats.accuracy + "%";
        document.querySelector("#final-duration").textContent = round.duration + " sec";
        liveMetrics.hidden = true;
        practice.hidden = true;
        results.hidden = false;
        restart.textContent = "Try again";
        document.querySelector("#results-heading").focus();
    }
}

function reset(duration, focus = true) {
    clearInterval(timer);
    round = new Round(duration);
    durationButtons.forEach(button => button.setAttribute("aria-pressed", Number(button.dataset.duration) === duration));
    instruction.textContent = "Click the words and start typing. The timer starts on your first keystroke.";
    liveMetrics.hidden = false;
    practice.hidden = false;
    results.hidden = true;
    restart.textContent = "Restart";
    track.replaceChildren();
    marks = [];
    appendWords(round.prompt);
    prompt.scrollTop = 0;
    paintMarks();
    tick();
    if (focus) input.focus();
}

input.addEventListener("beforeinput", event => {
    event.preventDefault();
    const now = performance.now();
    const first = round.started === null;
    const accepted = event.inputType === "insertText" && round.type(event.data ?? "", now);
    if (!accepted) return;
    if (first) {
        instruction.textContent = "Backspace corrects a mistake. Restart starts a fresh round.";
        timer = setInterval(tick, 125);
    }
    paintMarks();
    tick();
});
input.addEventListener("keydown", event => {
    if (event.key === "Backspace" && !event.isComposing) {
        event.preventDefault();
        if (round.backspace(performance.now())) {
            paintMarks();
            tick();
        }
    }
});
input.addEventListener("input", () => { input.value = ""; });
restart.addEventListener("click", () => reset(round.duration));
document.querySelector("#close-test").addEventListener("click", () => {
    reset(round.duration);
    if (window.webkit?.messageHandlers?.closeTypingTest) {
        window.webkit.messageHandlers.closeTypingTest.postMessage(null);
    } else {
        window.dispatchEvent(new Event("close-typing-test"));
    }
});
durationButtons.forEach(button => button.addEventListener("click", () => reset(Number(button.dataset.duration))));
reset(30);
new ResizeObserver(() => paintMarks()).observe(prompt);
