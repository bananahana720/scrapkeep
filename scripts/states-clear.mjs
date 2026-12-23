#!/usr/bin/env node
import { existsSync, realpathSync, rmSync } from "node:fs";
import path from "node:path";

import { isMain, parseCliArgs } from "./lib/cli.mjs";
import { KEPT_MARK } from "./lib/run-state.mjs";
import { findStates, gigabytes, inUse, measureState, statesDir } from "./lib/state-folders.mjs";

const HELP = `npm run states:clear            lists the old private game folders of this checkout
npm run states:clear -- --yes   removes the listed folders

Listed: state folders under artifacts/local that nothing has written to for two hours and that no running
process uses. Folders kept with --keep-state are counted and left alone. A run that failed keeps its folder
for two hours and then shows up here, so read what you still need first.`;

export const OLD_MS = 2 * 60 * 60 * 1000;

export function surveyStates(root, { now = Date.now(), held } = {}) {
  const local = statesDir(root);
  const found = { old: [], young: [], used: [], kept: [] };
  if (!local) return found;
  const busy = held ?? inUse(local);
  for (const state of findStates(local)) {
    const row = { ...state, ...measureState(state.parts) };
    if (row.parts.some((part) => existsSync(path.join(part, KEPT_MARK)))) found.kept.push(row);
    else if (row.parts.some((part) => busy(part))) found.used.push(row);
    else if (now - row.newest < OLD_MS) found.young.push(row);
    else found.old.push(row);
  }
  return found;
}

const total = (rows) =>
  `${rows.length} (${gigabytes(rows.reduce((sum, row) => sum + row.bytes, 0))})`;

export function statesClear(root, { yes = false, now, held } = {}) {
  const { old, young, used, kept } = surveyStates(root, { now, held });
  const lines = old.map(
    (row) => `${gigabytes(row.bytes).padStart(9)}  ${path.relative(realpathSync(root), row.at)}`,
  );
  const parts = old.flatMap((row) => row.parts);
  if (yes) for (const part of parts) rmSync(part, { recursive: true, force: true });
  lines.push(
    `${yes ? "removed" : "old and unused"}: ${total(old)}`,
    `left alone: ${total(young)} under two hours old, ${total(used)} in use, ${total(kept)} kept on purpose`,
  );
  if (!yes && old.length) lines.push("remove them: npm run states:clear -- --yes");
  return lines.join("\n");
}

function main(argv) {
  const { values } = parseCliArgs(argv, { flags: ["yes", "help"] });
  if (values.help) return console.log(HELP);
  const root = realpathSync(path.resolve(import.meta.dirname, ".."));
  if (!`${realpathSync(process.cwd())}${path.sep}`.startsWith(root + path.sep))
    throw new Error(`Start this inside ${root}; it clears that checkout only`);
  console.log(statesClear(root, { yes: values.yes }));
}

if (isMain(import.meta.url)) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.error(`states:clear: ${error.message}`);
    process.exitCode = 1;
  }
}
