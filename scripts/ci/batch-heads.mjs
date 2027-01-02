#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { isMain } from "../lib/cli.mjs";

const HELP = `Usage: npm run batch:heads -- <number of the batch's pull request>

Reads the lines "Carries #<number> at <full SHA>" in a batch's text. Each named commit must be inside the batch: 1 if one
is not. Newer work on a carried branch is only named, so that it goes into a later batch.`;

export function namedHeads(body) {
  return [...(body ?? "").matchAll(/^[\s*-]*Carries #(\d+) at `?([0-9a-f]{40})\b/gim)].map(
    ([, number, sha]) => ({ number, sha: sha.toLowerCase() }),
  );
}

export function judgeHeads(named, { isInside, headOf }) {
  const missing = named.filter(({ sha }) => !isInside(sha));
  const newer = named
    .filter((row) => !missing.includes(row))
    .map((row) => ({ ...row, head: headOf(row.number) }))
    .filter(({ sha, head }) => head !== sha && !isInside(head));
  return { missing, newer };
}

function ask(path, jq, { absent = null } = {}) {
  let ran;
  for (let go = 0; go < 3; go += 1) {
    ran = spawnSync("gh", ["api", path, "--jq", jq], { encoding: "utf8", timeout: 20_000 });
    if (ran.status === 0) return ran.stdout.trimEnd();
    if (absent !== null && /HTTP 404/.test(ran.stderr ?? "")) return absent;
  }
  throw new Error(
    `GitHub did not answer ${path}: ${(ran.stderr || ran.error?.message || "").trim()}`,
  );
}

function main([number, ...rest]) {
  if (!/^\d+$/.test(number ?? "") || rest.length) {
    console.log(HELP);
    process.exitCode = ["--help", "-h"].includes(number) ? 0 : 2;
    return;
  }
  const repo = "repos/{owner}/{repo}";
  const { body, head } = JSON.parse(ask(`${repo}/pulls/${number}`, "{body, head: .head.sha}"));
  const named = namedHeads(body);
  const seen = new Map();
  const isInside = (sha) => {
    if (!seen.has(sha))
      seen.set(
        sha,
        ask(`${repo}/compare/${sha}...${head}?per_page=1`, ".status", { absent: "unknown" }),
      );
    return ["ahead", "identical"].includes(seen.get(sha));
  };
  const headOf = (pull) => ask(`${repo}/pulls/${pull}`, ".head.sha");
  const { missing, newer } = judgeHeads(named, { isInside, headOf });
  const onGithub = process.env.GITHUB_ACTIONS === "true";
  for (const { number: pull, sha, head: now } of newer) {
    const text = `#${pull} is in at ${sha.slice(0, 10)}, and its branch is at ${now.slice(0, 10)} now: newer work is left out`;
    console.log(onGithub ? `::notice title=Newer work is left out::${text}` : text);
  }
  for (const { number: pull, sha } of missing) {
    const text = `#${pull} at ${sha} is named in the batch's text and is not inside it`;
    console.log(onGithub ? `::error title=A named commit is missing::${text}` : text);
  }
  console.log(
    named.length
      ? `batch heads: ${named.length} named, ${missing.length} missing, ${newer.length} with newer work left out`
      : 'batch heads: the text names none, so nothing was compared. Write "Carries #<number> at <full SHA>", one a line.',
  );
  if (missing.length) process.exitCode = 1;
}

if (isMain(import.meta.url)) main(process.argv.slice(2));
