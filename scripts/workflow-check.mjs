import { existsSync, readFileSync, readdirSync } from "node:fs";
import path from "node:path";

const NO_SECRET = "a workflow of this public repository gets no secret";
const RULES = [
  [
    /\bpull_request_target\b/,
    "pull_request_target runs a stranger's branch with our rights: use pull_request",
  ],
  [/\bsecrets\s*(?:\.(?!GITHUB_TOKEN\b)|\[)|\(\s*secrets\s*\)/, NO_SECRET],
  [/\bsecrets["']?\s*:\s*inherit\b/, NO_SECRET],
  [
    /runs-on.*\bself-hosted\b|^\s*-\s*["']?self-hosted\b/,
    "never run this public repository's jobs on a machine of ours",
  ],
];
const USES = /(?:^|[\s{,])["']?uses["']?\s*:\s*["']?([^\s"'#,}]+)/;
const PINNED = /@[0-9a-f]{40}$|^docker:\/\/.+@sha256:[0-9a-f]{64}$/;

export function workflowFindings(file, text) {
  const out = [];
  text.split("\n").forEach((raw, index) => {
    const code = raw.replace(/(^|\s)#.*$/, "");
    const say = (message) => out.push({ file, line: index + 1, message });
    for (const [pattern, message] of RULES) if (pattern.test(code)) say(message);
    const used = code.match(USES)?.[1];
    if (used && !used.startsWith("./") && !PINNED.test(used))
      say(`${used} can change under us: pin the action to a full commit`);
  });
  return out;
}

export function checkWorkflows(root) {
  const files = [];
  const walk = (dir) => {
    if (!existsSync(path.join(root, dir))) return;
    for (const item of readdirSync(path.join(root, dir), { withFileTypes: true })) {
      const rel = path.posix.join(dir, item.name);
      if (item.isDirectory()) walk(rel);
      else if (/\.ya?ml$/.test(item.name)) files.push(rel);
    }
  };
  walk(".github/workflows");
  walk(".github/actions");
  return files.flatMap((file) =>
    workflowFindings(file, readFileSync(path.join(root, file), "utf8")),
  );
}
