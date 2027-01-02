import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { namedHeads } from "./batch-heads.mjs";

const SCRIPT = fileURLToPath(new URL("./batch-heads.mjs", import.meta.url));
const [A, B, C, BATCH] = ["a", "b", "c", "d"].map((letter) => letter.repeat(40));

test("a batch names its commits one a line, and a line it cannot read is not dropped", () => {
  const body = `Batch (#1).\n- Carries #12 at ${A}: a ball (#3)\r\ncarries #13 at \`${B}\`\nCarries the load.\nLeft out: #14 at ${C}\n`;
  const named = [
    { number: "12", sha: A },
    { number: "13", sha: B },
  ];
  assert.deepEqual(namedHeads(body), { named, unread: [] });
  for (const line of [
    `Carries #15 at ${C.slice(1)}`,
    `Carries: #15 at ${C}`,
    `Carries #15 and #16 at ${C}`,
    `* [x] Carries #15, ${C}`,
  ])
    assert.deepEqual(namedHeads(`${body}${line}`), { named, unread: [line] });
  assert.deepEqual(namedHeads(null), { named: [], unread: [] });
});

test("it is red for a commit that is not inside and for silence, and only tells of newer work", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "batch-heads-"));
  try {
    const gh = path.join(dir, "gh");
    writeFileSync(
      gh,
      `#!${process.execPath}\nconst found = JSON.parse(process.env.ANSWERS)[process.argv[3]];\nif (found === undefined) { console.error("HTTP 404"); process.exit(1); }\nconsole.log(found);\n`,
    );
    chmodSync(gh, 0o755);
    const run = (text, { status = "ahead", head = A, later = "diverged", ...more } = {}) => {
      const repo = "repos/{owner}/{repo}";
      const answers = {
        [`${repo}/pulls/1`]: JSON.stringify({ body: text, head: BATCH }),
        [`${repo}/pulls/12`]: head,
        [`${repo}/compare/${A}...${BATCH}?per_page=1`]: status,
        [`${repo}/compare/${B}...${BATCH}?per_page=1`]: later,
        ...more,
      };
      const ran = spawnSync(process.execPath, [SCRIPT, "1"], {
        encoding: "utf8",
        env: {
          ...process.env,
          GITHUB_ACTIONS: "true",
          PATH: `${dir}${path.delimiter}${process.env.PATH}`,
          ANSWERS: JSON.stringify(answers),
        },
      });
      return [ran.status, ran.stdout];
    };
    const line = `Carries #12 at ${A}`;
    assert.match(run(line).join(), /^0,batch heads: 1 named, 0 missing, 0 unread, 0 with/);
    assert.equal(run(line, { status: "identical" })[0], 0);
    for (const status of ["behind", "diverged", ""])
      assert.equal(run(line, { status })[0], 1, status);
    const unknown = { [`repos/{owner}/{repo}/compare/${A}...${BATCH}?per_page=1`]: undefined };
    assert.match(run(line, unknown).join(), /^1,::error title=A named commit is missing::/);
    assert.match(run(line, { head: B }).join(), /^0,::notice title=Newer work is left out::#12 /);
    assert.doesNotMatch(run(line, { head: B, later: "ahead" })[1], /notice/);
    assert.equal(run(`${line}\nCarries #13 at abc`)[0], 1);
    assert.match(run("Nothing named").join(), /^0,.*names none/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("GitHub asks it for every batch in the first job, and its red counts", () => {
  const workflow = readFileSync(new URL("../../.github/workflows/ci.yml", import.meta.url), "utf8");
  const step = workflow
    .split("\n  changes:\n")[1]
    .split("\n  lint:\n")[0]
    .split("- name: Every commit a batch names is inside it\n")[1];
  assert.match(step, /^ +if: github\.event_name == 'pull_request'\n/);
  assert.match(
    step,
    /\^claude\/\(join-\)\?batch- \]\]; then\n +node scripts\/ci\/batch-heads\.mjs "\$PR_NUMBER"\n +fi\n/,
  );
  assert.doesNotMatch(step, /continue-on-error|\|\|/);
});

test("the local run tells of newer work on a carried branch and is not red for it", () => {
  const runner = readFileSync(new URL("../sketch-fast.mjs", import.meta.url), "utf8");
  assert.match(runner, /stage\("carried branches", true, \{\n\s+note: newer\.length\n/);
});
