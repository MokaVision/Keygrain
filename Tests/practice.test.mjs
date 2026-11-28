import assert from "node:assert/strict";
import test from "node:test";
import practice from "../Shared/Practice/round.js";

const { makePrompt, Round } = practice;

test("clock starts on typing and expiry freezes the score", () => {
    const round = new Round(15, () => "type ");
    assert.deepEqual(round.stats(9000), { seconds: 15, wpm: 0, accuracy: null });
    for (const letter of "type ") round.type(letter, 10000);
    assert.deepEqual(round.stats(25000), { seconds: 0, wpm: 4, accuracy: 100 });
    assert.equal(round.type("t", 25000), false);
    assert.equal(round.backspace(26000), false);
});

test("corrections affect credited characters but retain mistakes in accuracy", () => {
    const round = new Round(30, () => "type ");
    assert.equal(round.type("paste", 0), false);
    assert.equal(round.type("x", 0), true);
    assert.equal(round.backspace(10), true);
    assert.deepEqual(round.marks, []);
    round.type("t", 20);
    assert.deepEqual(round.stats(1000), { seconds: 29, wpm: 12, accuracy: 50 });
});

test("more words preserve the score and allow corrections across a row boundary", () => {
    const prompt = ["one ", "two "];
    const round = new Round(30, () => prompt.shift());
    assert.equal(round.extend(), "two ");
    for (const letter of "one ") round.type(letter, 0);
    assert.equal(round.prompt, "one two ");
    assert.equal(round.stats(2000).wpm, 24);
    round.backspace(2100);
    assert.equal(round.marks.length, 3);
    assert.equal(makePrompt(() => 0).trim().split(" ").length, 14);
});
