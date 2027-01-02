#!/usr/bin/env node

import { isMain } from "../lib/cli.mjs";

const isPull = (run) => run.event === "pull_request";
const isPush = (run) => run.event === "push";
// quirk: GitHub's own startsWith ignores case.
const isStagePromotion = (run) =>
  isPull(run) && run.baseRef === "main" && run.headRef.toLowerCase().startsWith("stage/");

// quirk: 5 of 6 minutes of a pull request go to these tests, so a draft waits for them until it is marked ready.
// quirk: not into main: its branch rule asks for this gate, and the green of a draft would still stand when it is marked ready.
const isDraft = (run, outputs) => isPull(run) && outputs.draft === "true" && run.baseRef !== "main";

const playsAffected = (run, outputs) =>
  isPull(run) && outputs.godot === "true" && !isStagePromotion(run) && !isDraft(run, outputs);

// quirk: this repeats the `if:` of every job in ci.yml on purpose, so an `if:` that goes wrong alone turns the gate red.
export const JOB_RULES = {
  lint: {},
  docs: { asks: "docs" },
  "node-tests": { asks: "node" },
  "model-check": { asks: "models" },
  "godot-ready": {
    asks: "ready",
    on: (run) => isPull(run) || (isPush(run) && run.ref === "refs/heads/t3/trunk"),
  },
  "long-tests": { on: playsAffected },
  "godot-affected": {
    asks: "godot",
    // quirk: on a pull request it starts only once these are green. A red one keeps the gate red by itself.
    after: ["lint", "long-tests"],
    on: (run, outputs) => isPush(run) || playsAffected(run, outputs),
  },
  "godot-owed": {
    after: ["lint", "long-tests"],
    on: playsAffected,
    // quirk: only the list itself may say that nothing is owed. No list is no pass.
    idle: (needs) => needs["long-tests"]?.outputs?.owed === "[]",
  },
  "godot-full": {
    on: (run) =>
      run.event === "merge_group" || (run.event === "workflow_dispatch" && run.fullSuite === true),
  },
};

export function jobWanted(name, run, outputs) {
  const { asks, on = () => true } = JOB_RULES[name];
  return on(run, outputs) && (!asks || outputs[asks] === "true");
}

const waitsFor = (name, run, needs) => {
  const { after = [] } = JOB_RULES[name];
  return isPull(run) ? after.find((other) => needs[other]?.result !== "success") : undefined;
};

export function judgeGate({ needs, run }) {
  const { result, outputs = {} } = needs.changes ?? {};
  if (result !== "success")
    return { problems: [`changes ended with ${result ?? "no result"}`], notes: [] };
  const problems = [];
  const notes = [];
  for (const name of Object.keys(needs)) {
    if (name !== "changes" && !JOB_RULES[name])
      problems.push(`${name} has no row in JOB_RULES (scripts/ci/gate.mjs)`);
  }
  for (const [name, { asks }] of Object.entries(JOB_RULES)) {
    const ended = needs[name]?.result;
    if (!ended) problems.push(`${name} is not in the gate's needs`);
    else if (asks && !["true", "false"].includes(outputs[asks]))
      problems.push(`${name} cannot be judged: changes gave no answer for "${asks}"`);
    else if (ended === "skipped" && jobWanted(name, run, outputs) && waitsFor(name, run, needs))
      notes.push(`${name} did not start: ${waitsFor(name, run, needs)} has to be green first`);
    else if (ended === "skipped" && JOB_RULES[name].idle?.(needs))
      notes.push(`${name} did not run: no long test is owed`);
    else if (ended === "skipped" && jobWanted(name, run, outputs))
      problems.push(`${name} was skipped, but this ${run.event} needed it: look at its if:`);
    else if (ended === "skipped") notes.push(`${name} did not run: not needed here`);
    else if (ended !== "success") problems.push(`${name} ended with ${ended}`);
  }
  return { problems, notes };
}

if (isMain(import.meta.url)) {
  const { NEEDS, EVENT_NAME, REF, BASE_REF, HEAD_REF, FULL_SUITE } = process.env;
  const needs = JSON.parse(NEEDS);
  const run = {
    event: EVENT_NAME,
    ref: REF,
    baseRef: BASE_REF ?? "",
    headRef: HEAD_REF ?? "",
    fullSuite: FULL_SUITE === "true",
  };
  const { problems, notes } = judgeGate({ needs, run });
  for (const line of notes) console.log(line);
  if (isDraft(run, needs.changes?.outputs ?? {}))
    console.log(
      "A draft does not run the affected Godot tests, nor prove its check in the game: the batch that joins it does. Hand it over as a draft. To play them on this pull request alone: gh pr ready <number>, or in the cloud gh api -X POST repos/<owner>/<repo>/pulls/<number>/ccr/ready_for_review",
    );
  for (const line of problems) console.error(`CI gate: ${line}`);
  if (problems.length) process.exitCode = 1;
  else console.log("CI gate: every job this run needed passed.");
}
