import { spawnSync } from "node:child_process";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const whole = process.env.SCRAPKEEP_WHOLE_TESTS === "1";

function limit(applies, reason) {
  if (!applies) return false;
  if (whole)
    throw new Error(`SCRAPKEEP_WHOLE_TESTS=1 needs a box with no limits, and this one ${reason}`);
  return reason;
}

export const asRoot = limit(
  process.getuid?.() === 0,
  "runs as root, which ignores the directory permissions this test removes; run as an ordinary user",
);

export const shallowClone = limit(
  spawnSync("git", ["rev-parse", "--is-shallow-repository"], {
    cwd: root,
    encoding: "utf8",
  }).stdout?.trim() === "true",
  "is a shallow clone, which lacks the commits this test reads; run `git fetch --unshallow origin`",
);
