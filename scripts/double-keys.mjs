#!/usr/bin/env node
import { readFileSync, statSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain } from "./lib/cli.mjs";
import { walkFiles } from "./lib/fs-walk.mjs";

const TOKEN =
  /"""[\s\S]*?"""|'''[\s\S]*?'''|"(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*'|#[^\n]*|[{}[\](),:]|\n|[^\s"'#{}[\](),:]+/g;
const MARK = /^(?:<{7} |={7}$|>{7} )/;

export function doubleKeys(source) {
  const found = [];
  const stack = [];
  let line = 1;
  const addToEveryOpenKey = (token) => stack.forEach((open) => open.key?.push(token));
  for (const [token] of source.matchAll(TOKEN)) {
    const top = stack.at(-1);
    if (token === "\n") line += 1;
    else if (token[0] === "#") continue;
    else if (top?.dictionary && token === "," && !top.key) {
      addToEveryOpenKey(token);
      top.key = [];
    } else if (top?.dictionary && token === ":" && top.key) {
      const key = top.key.join("");
      const first = top.lines.get(key);
      if (first) found.push({ key, line, first });
      else top.lines.set(key, line);
      top.key = null;
      addToEveryOpenKey(token);
    } else {
      if ("}])".includes(token)) stack.pop();
      addToEveryOpenKey(token);
      if ("{[(".includes(token)) {
        const dictionary = token === "{";
        stack.push({ dictionary, lines: new Map(), key: dictionary ? [] : null });
      }
      line += token.split("\n").length - 1;
    }
  }
  return found;
}

export function conflictMarks(source) {
  return source.split("\n").flatMap((text, index) => (MARK.test(text) ? [index + 1] : []));
}

export function checkFiles(files) {
  return files.flatMap((file) => {
    const source = readFileSync(file, "utf8");
    const name = path.relative(REPO_ROOT, file);
    return [
      ...conflictMarks(source).map((line) => `${name}:${line} a conflict mark was left in`),
      ...doubleKeys(source).map(
        ({ key, line, first }) =>
          `${name}:${line} ${key} stands in this dictionary already, at line ${first}`,
      ),
    ];
  });
}

function scripts(place) {
  const from = path.resolve(place);
  if (statSync(from).isFile()) return [from];
  return walkFiles(from, { extensions: new Set([".gd"]) }).map((entry) =>
    path.join(from, entry.rel),
  );
}

if (isMain(import.meta.url)) {
  const places = process.argv.slice(2);
  const roots =
    places.length > 0
      ? places
      : ["src", "tests", "tools"].map((folder) =>
          path.join(REPO_ROOT, "sketches/core-loop", folder),
        );
  const files = roots.flatMap(scripts);
  const findings = checkFiles(files);
  for (const finding of findings) console.log(finding);
  console.log(
    `double keys: ${findings.length === 0 ? "none" : findings.length} in ${files.length} scripts`,
  );
  if (findings.length > 0)
    console.log(
      "A join can keep the same row from both branches without a conflict: keep one of the two.",
    );
  process.exitCode = findings.length === 0 && files.length > 0 ? 0 : 1;
}
