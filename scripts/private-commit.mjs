#!/usr/bin/env node
import { readFileSync } from "node:fs";
import { REPO_ROOT, isMain } from "./lib/cli.mjs";
import { loadPrivateWords, scanStaged, wordHits } from "./lib/private-words.mjs";

export function commitLeaks(root, argv, env = process.env) {
  const { words } = loadPrivateWords(root, env);
  if (argv[0] === "--staged") return scanStaged(root, { words });
  if (argv[0] !== "--message" || !argv[1]) throw new Error("pass --staged or --message FILE");
  // quirk: `git commit -v` shows the diff below this line and cuts it off itself.
  const [message] = readFileSync(argv[1], "utf8").split(/^# -+ >8 -+$/m);
  return [...new Set(wordHits(message, words))].map((word) => ({
    where: "the message",
    why: `holds "${word}"`,
  }));
}

if (isMain(import.meta.url)) {
  try {
    const leaks = commitLeaks(REPO_ROOT, process.argv.slice(2));
    if (leaks.length) {
      console.error("commit[private]: the repository is public and this commit would publish:");
      for (const { where, why } of leaks.slice(0, 20)) console.error(`  ${where} ${why}`);
      if (leaks.length > 20) console.error(`  and ${leaks.length - 20} more`);
      console.error("Nothing was committed. Take it out and commit again.");
      process.exitCode = 1;
    }
  } catch (error) {
    console.error(`commit[private]: ${error.message}`);
    process.exitCode = 2;
  }
}
