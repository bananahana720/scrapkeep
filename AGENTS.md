# Scrapkeep: you are on the wrong branch

This branch, `main`, is an old state of the game. The work is on **`t3/trunk`**, which is thousands of commits ahead. Do not build, test, branch or open pull requests from here.

1. Get the trunk:
   - New folder, quickest: `git clone --filter=blob:none --single-branch --branch t3/trunk <origin URL> <folder>`
   - Or a worktree: `git fetch origin t3/trunk`, then `git worktree add -b <name> <folder> origin/t3/trunk`
2. Run `npm run worktree:deps` there.
3. Read `AGENTS.md` **there**. It replaces this file and names the checks to run.

Three rules that hold everywhere:

- Never push to `main`, force a push, or switch a shared checkout to another branch.
- Never open, list or change an `app_userdata/core-loop` folder: those are the player's saves. Every engine start gets its own absolute save folder under `artifacts/local/`.
- The repository is public. No story, plans, names or machine details in files, commits or pull requests.
