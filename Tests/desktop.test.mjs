import assert from "node:assert/strict";
import test from "node:test";
import desktop from "../desktop/keys.cjs";

test("native scan codes resolve to existing sound-pack physical key names", () => {
    for (const platform of ["win32", "linux"]) {
        assert.equal(desktop.physicalKey(30, platform), "KeyA");
        assert.equal(desktop.physicalKey(57, platform), "Space");
        assert.equal(desktop.physicalKey(2, platform), "Digit1");
        assert.equal(desktop.physicalKey(600, platform), undefined);
    }
    assert.equal(desktop.physicalKey(0x11c, "win32"), "NumpadEnter");
    assert.equal(desktop.physicalKey(96, "linux"), "NumpadEnter");
    assert.equal(desktop.physicalKey(0x11d, "win32"), "ControlRight");
    assert.equal(desktop.physicalKey(97, "linux"), "ControlRight");
});
