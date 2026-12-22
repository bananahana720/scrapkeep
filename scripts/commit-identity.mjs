#!/usr/bin/env node
import { isMain } from "./lib/cli.mjs";
import { gitLines, gitOptional } from "./lib/git.mjs";

const FIX = '  git config user.email "$(git log -1 --format=%ae ebbf93515d)"';

export const namesThisComputer = (address) =>
  !/@[^@]*[^@.]\.[^@.]+\.?$/.test(address) || /\.local\.?$/i.test(address);

export function localIdentities({ cwd = process.cwd() } = {}) {
  return ["AUTHOR", "COMMITTER"].filter((role) => {
    const ident = gitOptional(["var", `GIT_${role}_IDENT`], { cwd }) ?? "";
    return namesThisComputer(/<([^>]*)>/.exec(ident)?.[1] ?? "");
  });
}

export function refuseCommit(roles) {
  return [
    `This commit was not made: the ${roles.join(" and ").toLowerCase()} address names this computer (it ends in`,
    ".local or has no dot after the @), and the public repository would show it forever.",
    "Set the address for this repository, then commit again:",
    FIX,
  ].join("\n");
}

export function localCommits(revisions, { cwd } = {}) {
  if (!revisions.length) return [];
  const unpushed = revisions.includes("--remotes")
    ? revisions
    : [...revisions, "--not", "--remotes"];
  return gitLines(["log", "--format=%h%x09%ae%x09%ce", ...unpushed], { cwd })
    .map((line) => line.split("\t"))
    .filter(([, author = "", committer = ""]) => [author, committer].some(namesThisComputer))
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
    `names this computer, which the public repository would show forever: ${shas.slice(0, 5).join(" ")}${more}`,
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
