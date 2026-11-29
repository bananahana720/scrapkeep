import { execFileSync } from "node:child_process";
import path from "node:path";

const [base, head] = process.argv.slice(2);
if (!base || !head) {
  console.error("usage: node added-comments.mjs <base> <head> [<judge ref>]  (run inside the repository; the judge is scripts/lib/comment-lines.mjs at <judge ref>, by default <base>)");
  process.exit(2);
}
const git = (...args) => execFileSync("git", args, { encoding: "utf8", maxBuffer: 1 << 28 });
const judge = git("show", `${process.argv[4] ?? base}:scripts/lib/comment-lines.mjs`);
const { readComments, KINDS } = await import(`data:text/javascript;base64,${Buffer.from(judge).toString("base64")}`);

const from = git("merge-base", base, head).trim();
const added = new Map();
let file = null;
for (const line of git("diff", "-U0", "--no-color", from, head, "--", "*.gd", "*.gdshader", "*.mjs", "*.py", "*.sh").split("\n")) {
  if (line.startsWith("+++ ")) {
    file = line === "+++ /dev/null" ? null : line.slice(6);
    if (file && !added.has(file)) added.set(file, new Set());
  } else if (file && line.startsWith("@@")) {
    const m = /\+(\d+)(?:,(\d+))?/.exec(line);
    const start = Number(m[1]);
    const count = m[2] === undefined ? 1 : Number(m[2]);
    for (let n = start; n < start + count; n++) added.get(file).add(n);
  }
}

const rows = [];
const SHELL_KEEP = /^[ \t]*#[ \t]*(shellcheck|quirk:)/;
for (const [name, lines] of added) {
  if (lines.size === 0) continue;
  const text = git("show", `${head}:${name}`);
  const kind = path.extname(name);
  if (!KINDS.includes(kind)) {
    const all = text.split("\n");
    for (const n of lines) {
      const body = all[n - 1] ?? "";
      if (/^[ \t]*#/.test(body) && !(n === 1 && body.startsWith("#!")) && !SHELL_KEEP.test(body)) rows.push(`${name}:${n}: ${body.trim()}`);
    }
    continue;
  }
  const { comments, refused } = readComments(text, kind);
  if (refused) {
    rows.push(`${name}: the judge refused the file (${refused}); read its added lines by hand`);
    continue;
  }
  for (const c of comments) {
    if (c.class !== "other") continue;
    for (let n = c.line; n <= c.endLine; n++) {
      if (lines.has(n)) {
        rows.push(`${name}:${c.line}: (${c.place}) ${c.text.split("\n")[0].trim()}`);
        break;
      }
    }
  }
}
for (const row of rows) console.log(row);
console.log(`added comments: ${rows.length}`);
