import { existsSync, readFileSync, realpathSync, statSync } from "node:fs";
import path from "node:path";

const read = (file) => readFileSync(file, "utf8").trim();

function linkedStore(root) {
  const link = path.join(root, ".git");
  if (!statSync(link).isFile()) return null;
  const match = /^gitdir:\s*(.+)$/.exec(read(link));
  if (!match) return null;
  const own = path.resolve(root, match[1]);
  const backLink = path.resolve(own, read(path.join(own, "gitdir")));
  if (realpathSync(backLink) !== realpathSync(link)) return null;
  return realpathSync(path.resolve(own, read(path.join(own, "commondir"))));
}

function nearestExisting(target) {
  let at = target;
  while (!existsSync(at)) at = path.dirname(at);
  return at;
}

const GIT_KEEPS_WORK = new Set([
  "add",
  "am",
  "apply",
  "cherry-pick",
  "commit",
  "merge",
  "mv",
  "pull",
  "revert",
]);
const GIT_DROPS_WORK = [
  "--abort",
  "--autostash",
  "--force",
  "--hard",
  "--quit",
  "--rebase",
  "--skip",
];
const REMOVE_CMDS = new Set(["rm", "rmdir", "mv"]);
const COPY_CMDS = new Set(["cp", "rsync", "install", "ln"]);

const shortFlag = (args, letters) =>
  args.some((arg) => /^-[a-zA-Z]+$/.test(arg) && [...letters].some((ch) => arg.includes(ch)));
const longFlag = (args, names) =>
  args.some((arg) => {
    const name = arg.split("=")[0];
    return name.length > 3 && names.some((full) => full.startsWith(name));
  });

export function describeWrite({ cmdName, args }, git) {
  if (git) {
    const drops =
      !GIT_KEEPS_WORK.has(git.subcommand) ||
      longFlag(git.args, GIT_DROPS_WORK) ||
      (git.subcommand === "apply" &&
        (longFlag(git.args, ["--reverse"]) || shortFlag(git.args, "R"))) ||
      shortFlag(git.args, git.subcommand === "pull" ? "fr" : "f");
    return { drops };
  }
  const copies = COPY_CMDS.has(cmdName);
  return {
    copies,
    drops:
      (cmdName === "rm" && (shortFlag(args, "rRd") || longFlag(args, ["--recursive", "--dir"]))) ||
      (cmdName === "rsync" &&
        args.some((arg) => arg.startsWith("--del") || arg.startsWith("--remove-s"))),
    removes: REMOVE_CMDS.has(cmdName),
    spreads: copies && (shortFlag(args, "rRa") || longFlag(args, ["--recursive", "--archive"])),
  };
}

// quirk: The folders that hold the safety checks of a checkout.
const GUARDS = new Set([".agents", ".claude"]);

const isFolder = (target) => existsSync(target) && statSync(target).isDirectory();

// quirk: true only inside a linked worktree of the same repository; the main folder, .git, links leading out and writes that can drop unsaved work stay false.
export function isSiblingCheckout(target, targetRoot, ownRoot, how = {}) {
  if (how.drops) return false;
  try {
    const store = linkedStore(targetRoot);
    if (!store) return false;
    const ownGit = path.join(ownRoot, ".git");
    const ownStore = statSync(ownGit).isDirectory() ? realpathSync(ownGit) : linkedStore(ownRoot);
    if (store !== ownStore) return false;
    const inside = path.relative(targetRoot, target).split("/");
    if (inside.includes(".git") || GUARDS.has(inside[0])) return false;
    // quirk: A link before ".." leads somewhere else than the shortened path says.
    if (/[^./][^/]*\/+\.\.(?:\/|$)/.test(how.written ?? "")) return false;
    if (how.removes && (/[*?[{$]/.test(target) || isFolder(target))) return false;
    if (how.copies && path.relative(targetRoot, target) === "") return false;
    if (how.spreads && isFolder(target)) return false;
    const real = path.relative(realpathSync(targetRoot), realpathSync(nearestExisting(target)));
    return !real.startsWith("..") && !path.isAbsolute(real);
  } catch {
    return false;
  }
}
