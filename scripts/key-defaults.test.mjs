import assert from "node:assert/strict";
import { test } from "node:test";
import { defaultKeys, lintKeyDefaults } from "./key-defaults.mjs";

const CODE = '"actions": {"cl_jump": {"keys": [KEY_SPACE], "pad": JOY_BUTTON_A}}},\n';
const RECORD = { cl_jump: [{ keys: "keys: [SPACE], pad: A", why: "first record" }] };

test("the recorded default passes", () => {
  assert.deepEqual(defaultKeys(CODE), { cl_jump: "keys: [SPACE], pad: A" });
  assert.deepEqual(lintKeyDefaults(CODE, RECORD), []);
});

test("a moved, removed, new or unexplained default is named", () => {
  assert.match(lintKeyDefaults(CODE.replace("SPACE", "J"), RECORD)[0].message, /keys: \[J\]/);
  assert.match(lintKeyDefaults("", RECORD)[0].message, /bound to "nothing"/);
  assert.equal(lintKeyDefaults(CODE, {}).length, 1);
  assert.equal(lintKeyDefaults(CODE, { cl_jump: [{ ...RECORD.cl_jump[0], why: "" }] }).length, 1);
});
