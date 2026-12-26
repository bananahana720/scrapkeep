import { existsSync, readFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";

// quirk: the file holds the time (epoch seconds) until which this computer is measuring, and nothing may start an engine.
export function quietFile(env = process.env, home = os.userInfo().homedir) {
  return env.SCRAPKEEP_QUIET_FILE || path.join(home, ".cache", "scrapkeep-engine", "quiet-until");
}

export function quietUntil(file, now = Date.now()) {
  if (!existsSync(file)) return null;
  const until = Number(readFileSync(file, "utf8").trim()) * 1000;
  return until > now ? new Date(until) : null;
}
