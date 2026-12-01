import { REPO_ROOT } from "../lib/cli.mjs";
import { gitExec, gitRun } from "../lib/git.mjs";

export const root = REPO_ROOT;

export function cleanHead(cwd = root) {
  const tracked = gitRun(["status", "--porcelain", "--untracked-files=no"], { cwd });
  if (tracked.status !== 0) throw new Error(`git status failed: ${tracked.stderr}`);
  if (tracked.stdout.trim())
    throw new Error(
      `refusing: uncommitted changes to tracked files, the check would judge no commit:\n${tracked.stdout}`,
    );
  const loose = gitRun(
    [
      "status",
      "--porcelain",
      "--untracked-files=all",
      "--",
      "sketches/core-loop/src",
      "sketches/core-loop/assets",
    ],
    { cwd },
  );
  if (loose.status !== 0) throw new Error(`git status failed: ${loose.stderr}`);
  if (loose.stdout.trim())
    throw new Error(
      `refusing: untracked files under the game's src or assets, the check would judge no commit:\n${loose.stdout}`,
    );
  return gitExec(["rev-parse", "HEAD"], { cwd });
}
