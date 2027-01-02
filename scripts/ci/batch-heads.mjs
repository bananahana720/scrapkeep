#!/usr/bin/env node

import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { isMain } from "../lib/cli.mjs";

const HELP = `Usage: npm run batch:heads -- <number of the batch's pull request>

Reads the lines "Carries #<number> at <full SHA>" in a batch's text. Each named commit must be inside the batch: 1 if one
is not, or if such a line cannot be read. Newer work on a carried branch is only named, so that it goes into a later batch.`;

const LINE = /^[\s*+>-]*(?:\[.\]\s*)?Carries\b.*#\d/i;
const READABLE = /^[\s*-]*Carries #(\d+) at `?([0-9a-f]{40})\b/i;
const AT_ONCE = 8;
const run = promisify(execFile);

export function namedHeads(body) {
  const lines = (body ?? "").split(/\r?\n/).filter((line) => LINE.test(line));
  const named = [];
  const unread = [];
  for (const line of lines) {
    const [, number, sha] = READABLE.exec(line) ?? [];
    if (sha) named.push({ number, sha: sha.toLowerCase() });
    else unread.push(line.trim());
  }
  return { named, unread };
}

export async function ask(path, jq, { absent = null } = {}) {
  let said = "";
  for (let go = 0; go < 3; go += 1) {
    try {
      const { stdout } = await run("gh", ["api", path, "--jq", jq], { timeout: 20_000 });
      if (stdout.trim()) return stdout.trim();
      said = "an empty answer";
    } catch (error) {
      said = (error.stderr || error.message).trim();
      if (absent !== null && /HTTP 404/.test(said)) return absent;
    }
  }
  throw new Error(`GitHub did not answer ${path}: ${said}`);
}

const safe = (text) => text.replace(/[^\w #:,.()/-]/g, "?").slice(0, 120);

async function main([number, ...rest]) {
  if (!/^\d+$/.test(number ?? "") || rest.length) {
    console.log(HELP);
    process.exitCode = ["--help", "-h"].includes(number) ? 0 : 2;
    return;
  }
  const repo = "repos/{owner}/{repo}";
  const { body, head } = JSON.parse(
    await ask(`${repo}/pulls/${number}`, "{body, head: .head.sha}"),
  );
  const { named, unread } = namedHeads(body);
  const isInside = async (sha) =>
    ["ahead", "identical"].includes(
      await ask(`${repo}/compare/${sha}...${head}?per_page=1`, ".status", { absent: "unknown" }),
    );
  const onGithub = process.env.GITHUB_ACTIONS === "true";
  const say = (kind, title, text) =>
    console.log(onGithub ? `::${kind} title=${title}::${text}` : `${title}: ${text}`);
  let missing = 0;
  let newer = 0;
  const judge = async ({ number: pull, sha }) => {
    if (!(await isInside(sha))) {
      missing += 1;
      say("error", "A named commit is missing", `#${pull} at ${sha} is not inside this batch`);
      return;
    }
    const now = await ask(`${repo}/pulls/${pull}`, ".head.sha");
    if (now === sha || (await isInside(now))) return;
    newer += 1;
    say(
      "notice",
      "Newer work is left out",
      `#${pull} is in at ${sha.slice(0, 10)}, and its branch is at ${now.slice(0, 10)} now`,
    );
  };
  for (let at = 0; at < named.length; at += AT_ONCE)
    await Promise.all(named.slice(at, at + AT_ONCE).map(judge));
  for (const line of unread)
    say("error", "A line cannot be read", `${safe(line)} (write: Carries #12 at the full SHA)`);
  console.log(
    named.length + unread.length
      ? `batch heads: ${named.length} named, ${missing} missing, ${unread.length} unread, ${newer} with newer work left out`
      : 'batch heads: the text names none, so nothing was compared. Write "Carries #<number> at <full SHA>", one a line.',
  );
  if (missing || unread.length) process.exitCode = 1;
}

if (isMain(import.meta.url))
  main(process.argv.slice(2)).catch((error) => {
    console.error(`batch heads: ${error.message}`);
    process.exitCode = 1;
  });
