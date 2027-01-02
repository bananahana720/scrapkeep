#!/usr/bin/env node

import { isMain } from "../lib/cli.mjs";
import { ask, namedHeads } from "./batch-heads.mjs";

const HELP = `Usage: node scripts/ci/line.mjs place | inside

place   which places in the line the jobs of this run take, and which open batch carries its commit already
inside  which open pull requests are inside the batch PR_NUMBER as they stand now`;

const BATCH = /^claude\/(join-)?batch-/;
const REPO = "repos/{owner}/{repo}";
// quirk: GitHub gives this account 20 machines. A batch takes 13 at once, and the rest go to short checks.
export const PLACES_BESIDE_A_BATCH = 6;
export const PLACES_ALONE = 14;
const GAMES = 8;
const NODE = 2;

const isBatch = (ref) => BATCH.test(ref ?? "");

export function goesFirst({ event, baseRef, headRef, ours, marked }) {
  return event !== "pull_request" || baseRef === "main" || (ours && isBatch(headRef)) || marked;
}

export function placesFor({ first, number, runId, batchRuns }) {
  const count = batchRuns ? PLACES_BESIDE_A_BATCH : PLACES_ALONE;
  let next = Number(number);
  const take = () => {
    const at = next++;
    return first ? `run-${runId}-${at}` : `single-${at % count}`;
  };
  const many = (length) => Array.from({ length }, take);
  return { games: many(GAMES), ready: take(), node: many(NODE), models: take() };
}

const isInside = async (sha, head) =>
  ["ahead", "identical"].includes(
    await ask(`${REPO}/compare/${sha}...${head}?per_page=1`, ".status", { absent: "unknown" }),
  );

const PULL =
  "{number, draft, state, ref: .head.ref, sha: .head.sha, body, ours: (.head.repo.full_name == .base.repo.full_name)}";
const pullOf = async (number) => JSON.parse(await ask(`${REPO}/pulls/${number}`, PULL));
// quirk: the repository is public, so a stranger can name the branch of a copy like a batch of ours.
const isOpenBatch = (pull) =>
  pull.ours && isBatch(pull.ref) && !pull.draft && pull.state === "open";

// quirk: a batch is young, so the 100 newest pull requests hold every open one.
async function carriedBy(number) {
  const newest = `${REPO}/pulls?state=open&sort=created&direction=desc&per_page=100`;
  const batches = JSON.parse(await ask(newest, `[.[] | ${PULL}]`)).filter(isOpenBatch);
  for (const batch of batches) {
    const named = namedHeads(batch.body).named.some((row) => Number(row.number) === number);
    if (named && (await isInside((await pullOf(number)).sha, batch.sha)))
      return String(batch.number);
  }
  return "";
}

const openRuns = async () => {
  const found = await Promise.all(
    ["queued", "in_progress", "pending"].map((status) =>
      ask(
        `${REPO}/actions/workflows/ci.yml/runs?status=${status}&per_page=100`,
        "[.workflow_runs[] | {id, ref: .head_branch, event}]",
      ),
    ),
  );
  return found.flatMap((text) => JSON.parse(text));
};

async function place(env) {
  const number = Number(env.PR_NUMBER || 0);
  const first = goesFirst({
    event: env.EVENT_NAME,
    baseRef: env.BASE_REF,
    headRef: env.HEAD_REF,
    ours: env.HEAD_REPO === env.GITHUB_REPOSITORY,
    marked: env.GOES_FIRST === "true",
  });
  const carried = first ? "" : await carriedBy(number);
  const batchRuns =
    !first &&
    !carried &&
    (await openRuns()).some((run) => isBatch(run.ref) && run.event === "pull_request");
  console.log(`carried=${carried}`);
  const places = placesFor({ first, number, runId: env.GITHUB_RUN_ID, batchRuns });
  console.log(`places=${JSON.stringify(places)}`);
}

async function inside(env) {
  const batch = await pullOf(env.PR_NUMBER);
  const named = isOpenBatch(batch) ? namedHeads(batch.body).named : [];
  const carried = [];
  for (const number of new Set(named.map((row) => Number(row.number)))) {
    const pull = await pullOf(number);
    if (number !== batch.number && pull.state === "open" && (await isInside(pull.sha, batch.sha)))
      carried.push(number);
  }
  console.log(`carried=${JSON.stringify(carried)}`);
}

async function main([what, ...rest]) {
  const does = { place, inside }[what];
  if (!does || rest.length) {
    console.log(HELP);
    process.exitCode = what === "--help" ? 0 : 2;
    return;
  }
  await does(process.env);
}

if (isMain(import.meta.url))
  main(process.argv.slice(2)).catch((error) => {
    console.error(`line: ${error.message}`);
    process.exitCode = 1;
  });
