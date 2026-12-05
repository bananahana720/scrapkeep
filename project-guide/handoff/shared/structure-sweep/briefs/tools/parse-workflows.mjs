import { readdirSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const AsyncFunction = (async () => {}).constructor;
const dir = dirname(fileURLToPath(import.meta.url));
let bad = 0;
for (const name of readdirSync(dir).filter((n) => n.endsWith(".js")).sort()) {
  const body = readFileSync(join(dir, name), "utf8").replace(/^export const meta/m, "const meta");
  try {
    new AsyncFunction("args", "agent", "parallel", "pipeline", "phase", "log", "budget", "workflow", body);
  } catch (err) {
    bad += 1;
    console.log(`${name}: ${err.message}`);
  }
}
console.log(bad ? `parse-workflows: ${bad} script(s) do not parse` : "parse-workflows: every script parses");
process.exit(bad ? 1 : 0);
