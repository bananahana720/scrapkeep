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

function wipesFolder(target, root) {
  const rel = path.relative(root, target);
  return rel === "" || (!rel.includes("/") && /[*?[{$]/.test(rel));
}

// quirk: true only inside a linked worktree of the same repository; the main folder, .git, links leading out and wiping the whole folder stay false.
export function isSiblingCheckout(target, targetRoot, ownRoot, { removes = false } = {}) {
  try {
    const store = linkedStore(targetRoot);
    if (!store) return false;
    const ownGit = path.join(ownRoot, ".git");
    const ownStore = statSync(ownGit).isDirectory() ? realpathSync(ownGit) : linkedStore(ownRoot);
    if (store !== ownStore) return false;
    if (path.relative(targetRoot, target).split("/").includes(".git")) return false;
    if (removes && wipesFolder(target, targetRoot)) return false;
    const real = path.relative(realpathSync(targetRoot), realpathSync(nearestExisting(target)));
    return !real.startsWith("..") && !path.isAbsolute(real);
  } catch {
    return false;
  }
}
