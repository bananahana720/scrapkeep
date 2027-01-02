#!/usr/bin/env node
import { isMain } from "./lib/cli.mjs";
import { gitLines, gitOptional } from "./lib/git.mjs";

// quirk: the owner's public address at GitHub, which every commit here carries; a shallow clone may hold none to read it from.
const FIX = "  git config user.email 215390099+bananahana720@users.noreply.github.com";
// quirk: older commits with another address may still wait on a machine; what was made before this moment goes through.
const ASKED_SINCE_S = Date.parse("2027-01-02T06:00:00Z") / 1000;

export const namesThisComputer = (address) =>
  !/@[^@]*[^@.]\.[^@.]+\.?$/.test(address) || /\.local\.?$/i.test(address);

export const isNobodysMailbox = (address) =>
  /^[^@]+@users\.noreply\.github\.com$|^noreply@(?:github|anthropic)\.com$/i.test(address);

// quirk: a picked or amended commit keeps its first author and date, so each address is judged by its own date.
const isWrong = (address = "", madeAt = "") =>
  Number(madeAt) < ASKED_SINCE_S ? namesThisComputer(address) : !isNobodysMailbox(address);

export function localIdentities({ cwd = process.cwd() } = {}) {
  return ["AUTHOR", "COMMITTER"].filter((role) => {
    const ident = gitOptional(["var", `GIT_${role}_IDENT`], { cwd }) ?? "";
    const [, address, madeAt = Infinity] = /<([^>]*)>(?: (\d+))?/.exec(ident) ?? [];
    return isWrong(address, madeAt);
  });
}

export function refuseCommit(roles) {
  return [
    `This commit was not made: the ${roles.join(" and ").toLowerCase()} address is not a no-reply one,`,
    "and the public repository would show it forever.",
    "Set the address for this repository, then commit again:",
    FIX,
  ].join("\n");
}

export function localCommits(revisions, { cwd } = {}) {
  if (!revisions.length) return [];
  const unpushed = revisions.includes("--remotes")
    ? revisions
    : [...revisions, "--not", "--remotes"];
  return gitLines(["log", "--format=%h%x09%ae%x09%at%x09%ce%x09%ct", ...unpushed], { cwd })
    .map((line) => line.split("\t"))
    .filter(([, author, writtenAt, committer, madeAt]) =>
      [isWrong(author, writtenAt), isWrong(committer, madeAt)].includes(true),
    )
    .map(([sha]) => sha);
}

export function lastPushed(tip, { cwd } = {}) {
  const unpushed = new Set(gitLines(["rev-list", tip, "--not", "--remotes"], { cwd }));
  return gitLines(["rev-list", "--first-parent", tip], { cwd }).find((sha) => !unpushed.has(sha));
}

export function refusePush(shas, from) {
  const more = shas.length > 5 ? ` and ${shas.length - 5} more` : "";
  return [
    `pre-push[identity]: nothing was sent. ${shas.length} commit(s) that no remote has carry an address that`,
    `is not a no-reply one, which the public repository would show forever: ${shas.slice(0, 5).join(" ")}${more}`,
    "Set the address for this repository:",
    FIX,
    "Then put the same work into one new commit, rewriting nothing:",
    `  git switch -c <new-branch> ${from?.slice(0, 10) ?? "<last pushed commit>"}`,
    "  git merge --squash <old-branch>",
    "  git commit",
    "and push the new branch.",
  ].join("\n");
}

if (isMain(import.meta.url)) {
  const roles = localIdentities();
  if (roles.length) {
    console.error(refuseCommit(roles));
    process.exit(1);
  }
}
