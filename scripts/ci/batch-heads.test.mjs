import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { judgeHeads, namedHeads } from "./batch-heads.mjs";

const A = "a".repeat(40);
const B = "b".repeat(40);
const C = "c".repeat(40);

test("a batch names its commits one a line, and other numbers in its text are not read", () => {
  const body = `Batch (#1).\n- Carries #12 at ${A}: a ball (#3)\r\ncarries #13 at \`${B}\`\nLeft out: #14 at ${C}\nCarries #15 at ${C.slice(1)}\n`;
  assert.deepEqual(namedHeads(body), [
    { number: "12", sha: A },
    { number: "13", sha: B },
  ]);
  assert.deepEqual(namedHeads(null), []);
});

test("a named commit that is not inside is missing, and newer work on a carried branch is only told", () => {
  const judge = (inside, heads) =>
    judgeHeads([{ number: "12", sha: A }], {
      isInside: (sha) => inside.includes(sha),
      headOf: (number) => heads[number],
    });
  assert.deepEqual(judge([A], { 12: A }), { missing: [], newer: [] });
  assert.deepEqual(judge([A, B], { 12: B }), { missing: [], newer: [] });
  assert.deepEqual(judge([A], { 12: B }), {
    missing: [],
    newer: [{ number: "12", sha: A, head: B }],
  });
  assert.deepEqual(judge([B], { 12: B }), { missing: [{ number: "12", sha: A }], newer: [] });
});

test("GitHub asks it for every batch before the other jobs start", () => {
  const workflow = readFileSync(new URL("../../.github/workflows/ci.yml", import.meta.url), "utf8");
  const job = workflow.split("\n  changes:\n")[1].split("\n  lint:\n")[0];
  assert.match(
    job,
    /\^claude\/\(join-\)\?batch-[\s\S]*node scripts\/ci\/batch-heads\.mjs "\$PR_NUMBER"/,
  );
});
