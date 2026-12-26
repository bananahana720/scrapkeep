import { existsSync, readFileSync, statSync } from "node:fs";
import { writeJsonAtomic } from "./cli.mjs";
import { sha256Hex, walkEntries } from "./fs-walk.mjs";

// quirk: the change time moves with every write, rename and changed right, and no tool sets it back.
export function filesPrint(folders, more = []) {
  const lines = [process.version, ...more];
  for (const folder of folders) {
    for (const { rel, full, dir } of walkEntries(folder, {
      skipDir: (_, name) => name === ".godot",
    })) {
      if (dir) {
        lines.push(rel);
        continue;
      }
      const { size, ctimeNs, mtimeNs, ino } = statSync(full, { bigint: true });
      lines.push(`${rel} ${size} ${ctimeNs} ${mtimeNs} ${ino}`);
    }
  }
  return sha256Hex(lines.join("\n"));
}

export function passBefore(file, print) {
  if (!existsSync(file)) return null;
  try {
    const kept = JSON.parse(readFileSync(file, "utf8"));
    return kept.print === print ? kept : null;
  } catch {
    return null;
  }
}

export function keepPass(file, print, lines, now = Date.now()) {
  writeJsonAtomic(file, { print, at: now, lines });
}
