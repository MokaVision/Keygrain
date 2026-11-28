const words = (
    "across after again air almost along amber angle apple around away back bank beach before begin between bird " +
    "blue board book bright bring brook build calm carry change clear coast cold color come corner could cover " +
    "day deep dream drift early earth easy even every field find first flow follow forest frame fresh friend from " +
    "glass glow grain grass great green grow hand have haven hear heart help here hill home house into keep kind " +
    "lake last late leaf learn leave letter life light line little local look make many meadow might moon morning " +
    "move music near never night north note ocean open other over page paper part path place plain plant play point " +
    "quiet rain reach read real rest river road round sand shade shape short shore side simple sky slow small soft " +
    "some sound south space spring start still stone stream sun sweet take tell than that then there thing three " +
    "through time touch trail tree turn under voice warm water wave west where wind with wood word work world write"
).split(" ");

function makePrompt(random = Math.random) {
    const selected = [];
    while (selected.length < 14) {
        const word = words[Math.floor(random() * words.length)];
        if (word !== selected.at(-1)) selected.push(word);
        else selected.push(words[(words.indexOf(word) + 1) % words.length]);
    }
    return selected.join(" ") + " ";
}

class Round {
    constructor(duration, prompt = makePrompt) {
        this.duration = duration;
        this.makePrompt = prompt;
        this.prompt = prompt();
        this.marks = [];
        this.started = null;
        this.correct = 0;
        this.attempts = 0;
        this.hits = 0;
    }

    elapsed(now) {
        return this.started === null ? 0 : Math.min(this.duration, (now - this.started) / 1000);
    }

    type(key, now) {
        if (!/^[a-zA-Z ]$/.test(key) || this.elapsed(now) >= this.duration) return false;
        this.started ??= now;
        const correct = key === this.prompt[this.marks.length];
        this.marks.push(correct);
        this.hits += Number(correct);
        this.correct += Number(correct);
        this.attempts++;
        return true;
    }

    extend() {
        const extra = this.makePrompt();
        this.prompt += extra;
        return extra;
    }

    backspace(now) {
        if (this.elapsed(now) >= this.duration || !this.marks.length) return false;
        this.correct -= Number(this.marks.pop());
        return true;
    }

    stats(now) {
        const elapsed = this.elapsed(now);
        return {
            seconds: Math.ceil(this.duration - elapsed),
            wpm: elapsed >= 1 ? Math.round(this.correct * 12 / elapsed) : 0,
            accuracy: this.attempts ? Math.round(this.hits * 100 / this.attempts) : null,
        };
    }
}

if (typeof module !== "undefined") module.exports = { makePrompt, Round };
