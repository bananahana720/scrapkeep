# Scrapkeep: you are on the old branch

This branch, `main`, is an old state of the game. The work is on **`t3/trunk`**, which is thousands of commits ahead. Unless the owner asked for a change to `main` itself, do not build, test, branch or open pull requests from here.

1. Get the trunk, one of two ways:
   - New clone, quickest: `git clone --filter=blob:none --single-branch --branch t3/trunk <origin URL> <folder>`, then `npm ci` in it.
   - Worktree of a full checkout: `git fetch origin t3/trunk:refs/remotes/origin/t3/trunk`, `git worktree add -b <name> <folder> origin/t3/trunk`, then `npm run worktree:deps` in it.
2. Read `AGENTS.md` **there**. It replaces this file and names the checks to run. If the two branches are ever merged, the trunk's version wins.

Three rules that hold everywhere:

- Never push to `main`, force a push, or switch a shared checkout to another branch.
- Never open, list or change the player's real `app_userdata/core-loop` folder. Every engine start gets its own absolute save folder under `artifacts/local/`.
- The repository is public. No story, plans or machine details in files, commits or pull requests.
