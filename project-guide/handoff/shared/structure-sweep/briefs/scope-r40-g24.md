# Scope of unit G24, round 40

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G24: the machine slot lock serves waiting callers first-come (LEAD-215)

**Why.** LEAD-215 says one sketch:fast call waited 1,910 of its 1,947 seconds while later calls ran. The code bears this out. In `scripts/lib/machine-lock.mjs`, `acquireSlot` lets each waiter poll on its own: every 2 s it tries `renameSync(claim, slot-<i>)` for i = 0..slots-1, so a freed slot goes to whichever waiter polls next, not to the one that has waited longest. There is no queue anywhere.

How a slot is taken today:
- **Folder.** The pool is `<SCRAPKEEP_LOCK_DIR or /tmp>/scrapkeep-sketch-smoke.slots`.
- **Slot count.** `machineSlotCount` reads `SMOKE_SLOTS` (default 2; it must be a positive integer). Other settings: shard.mjs uses 1 for a solo rerun with its own lock folder and 3 by default (`?? "3"`), and pc.mjs stepEnv uses SLOT_POOL (4 in its test). display-run keeps a separate one-slot pool at `/tmp/scrapkeep-drawn.slots`.
- **Joining.** A waiter makes `claim-<pid>-XXXXXX` with mkdtempSync and writes its pid into a file inside it named the same as the folder.
- **Each loop:** sweepStaleWaiters deletes other claim-* folders whose folder mtime is 90 s old or more (STALE_CLAIM_MS). Then the waiter touches its own claim folder and waits out any quiet hold (`/tmp/scrapkeep-quiet-hold`, held by frametime-check's holdQuietSync). Then it walks the slots.
- **Dead or stale holders.** slotOwner frees a slot whose claim pid is dead (processLive, which signals with kill 0), or whose claim file mtime is 90 s old or more. It throws on an invalid pid.
- **Taking a slot.** The waiter touches its pid file and calls `renameSync(claim, slot)`, which is atomic. EEXIST or ENOTEMPTY means the slot is taken, so it tries the next one.
- **Quiet hold after the rename.** If a quiet hold appeared just after the rename, the waiter gives the slot back and remakes the claim under the same name.
- **Holding and freeing.** The holder touches its claim file every 15 s (HEARTBEAT_MS). release() deletes the claim file and removes the folder. acquireMachine also releases on process exit. The finally block removes a waiter's claim folder.

The smallest fix fits inside the module that owns this state and changes no interface, no slot count, no command line and no dependency. About 8 lines change. The claim name becomes a ticket by putting the arrival time first. The existing waiter sweep then also reports whether an older live waiter still waits, and a waiter skips the slot walk while one does.

**Files it would change.**
- scripts/lib/machine-lock.mjs
- scripts/sketch-smoke.test.mjs

**Searches it ran.**
- `git grep -n -P 'machine-lock' 57138f3fb -- scripts sketches/core-loop/tools package.json sketches/core-loop/package.json` gives 7 hits. Importers: frametime-check.mjs:17, gate/display-run.mjs:8, sketch-fast.mjs:53, sketch-nightly.mjs:8, sketch-smoke.mjs:58 (it re-exports the API). Tests: sketch-nightly.test.mjs:7, and sketch-smoke.test.mjs:105 (a file-copy list for a fixture).
- `git grep -n -P 'acquireSlot|acquireMachine|holdQuietSync|machineSlotCount|HEARTBEAT_MS|STALE_CLAIM_MS|quietHolder|QUIET_HOLD|QUIET_MAX_MS|scrapkeep-sketch-smoke\.slots|SMOKE_SLOTS|SCRAPKEEP_LOCK_DIR' 57138f3fb -- . ':!*.tsv'` gives these callers in code that is not a test:
- acquireMachine: sketch-fast.mjs:1716 and sketch-smoke.mjs:519.
- acquireSlot: sketch-nightly.mjs:526 (acquireNightlySlot wraps sleep with a deadline), gate/display-run.mjs:71 (acquireDrawnSlot, one slot in /tmp/scrapkeep-drawn.slots, then the machine pool) and gate/display-run.mjs:214 (the default acquire in measureFrame).
- holdQuietSync: frametime-check.mjs:536.
- Tests: about 25 acquireSlot or holdQuietSync sites in sketch-smoke.test.mjs and 3 in sketch-nightly.test.mjs. SMOKE_SLOTS and SCRAPKEEP_LOCK_DIR are set in gate/shard.mjs:480,482,801, gate/pc.mjs:618-619 and their tests.
- The other hits are worktree-sandbox.mjs's acquireSlotLock, a different lock that is not affected.
- `git grep -n -P '"claim-|`claim-|claim-\$' 57138f3fb -- scripts` gives 16 hits. One creates a claim name: machine-lock.mjs:207 (`claim-${process.pid}-`). Two read the claim- prefix only: machine-lock.mjs:33 and :70. Thirteen are test fixture lines in sketch-smoke.test.mjs (claim-dead, claim-foreign, claim-planted, claim-1-stale, claim-2-fresh, and a startsWith find at :732). Nothing parses the pid out of a claim name.
- `git grep -n -P 'waiting for a machine slot|occupied\)' 57138f3fb -- .` shows the log text is pinned by substring in scripts/gate/display-run.test.mjs:160 and :180. The `waiting for a machine slot` substring must stay. The other hits are unrelated GDScript and Python.
- `git grep -n -P '\.slots\b|slot-\$\{|"slot-"' 57138f3fb -- scripts tools sketches/core-loop/tools` finds nothing outside machine-lock.mjs and sketch-smoke.test.mjs that reads the slot folder. display-run.mjs:66 only names its own pool folder. The other hits are unrelated: Blender material slots, pacing and redteam.
- `git grep -n -i -P 'machine slot|slot lock|first-come|waits its turn|scrapkeep-sketch-smoke\.slots' 57138f3fb -- '*.md'` finds no doc that describes the polling order and needs changing. STRUCTURE-SWEEP.md:88 already says a call 'waits its turn behind any other test run'. The other hits are the historical survey (shared/structure-sweep/scripts.md) and unit table rows.
- `git ls-tree -r --name-only 57138f3fb scripts/lib | grep test` shows there is no machine-lock.test.mjs. The lock tests live in scripts/sketch-smoke.test.mjs, around the test names 'two runs acquire two slots and a third waits' through 'independent runs share slots and reclaim a killed holder'.
- scripts/ci/node-tests.mjs: the DURATION_HINTS_MS entry for sketch-smoke.test.mjs (5_700) only balances shards. It is not a budget, so a few fast new tests break nothing. --shuffle reorders files, not tests within a file.

**Parts.**
- **Ticket name (machine-lock.mjs, acquireSlot line 207).** Change `mkdtempSync(path.join(directory, `claim-${process.pid}-`))` to `mkdtempSync(path.join(directory, `claim-${Date.now()}-${process.pid}-`))`.
- Names now sort by arrival, so a plain string compare (`name < owner`) is the queue order. Date.now() has 13 digits until the year 2286, so equal width holds.
- Two waiters in the same millisecond are broken by pid and the random mkdtemp suffix. That is a total order every process agrees on.
- The claim keeps its name across the quiet-hold give-back at line 238, so a waiter keeps its place in the queue.
- slotOwner and the slot folders need no change: they only look for the `claim-` prefix.
- **Sweep also reports an older live waiter (machine-lock.mjs, sweepStaleWaiters).** Keep the one loop over the claim-* folders and make it return a boolean. A stale folder (mtime 90 s old or more, STALE_CLAIM_MS) is released exactly as today. Otherwise, if `name < own` and `processLive(readFileSync(path.join(dir, name), "utf8")) === true`, an older live waiter exists.
- ENOENT is still ignored. It covers a folder renamed into a slot mid-scan and a pid file not yet written.
- A null result (empty or invalid pid) counts as not waiting. Unlike slotOwner, this must never throw, because a just-made waiter can be read before its pid is written.
- A waiter whose process crashed (pid dead, folder still fresh) does not block anyone, but is left for the age sweep. The existing test 'a stale waiter directory is swept and a fresh one is kept' asserts a fresh folder with a dead pid survives, and that test may not change.
- A waiter that is alive but hung stops touching its folder and is swept after 90 s. That is the same recovery as today.
- Rename the function to say what it now does, for example `olderWaiter(directory, own)`. It is private with one caller. Add no comment.
- **Skip the slot walk while an older live waiter waits (machine-lock.mjs, acquireSlot loop).** At line 225, `const behind = olderWaiter(directory, owner);`. Then guard the slot walk with `for (let index = 0; !behind && index < slots; index++)`.
- Everything else stays the same: the quiet-hold check, the 2 s polling, the heartbeat, release, the log line (keep `sketch:smoke waiting for a machine slot (${slots} occupied)`, since display-run.test.mjs pins its substring) and the waitMs return.
- The rule is strict: take a slot only when nobody older waits. It is simpler than counting free slots against waiters ahead. When two slots free at once, the cost is at most one extra poll (2 s) per queue position.
- Mutual exclusion is unchanged: the atomic rename still decides who holds a slot.
- The unit adds no new export and makes no change to sketch-smoke.mjs's re-export list, holdQuietSync, machineSlotCount or any caller.
- **Order test (sketch-smoke.test.mjs, new test after 'a stale waiter directory is swept and a fresh one is kept').** A deterministic test in one process with `{ timeout: 5_000 }`, using a temp folder from mkdtempSync that is removed in finally. Each waiter gets a parked sleep hook: a promise the test resolves, which reports when the waiter reached sleep.
- A = await acquireSlot({directory, slots: 1, log: () => {}}).
- Start B with a parked sleep and await its first park.
- Spin `const t = Date.now(); while (Date.now() <= t);` so C's ticket is strictly later, with no timing race. Start C parked and await its park.
- A.release(). Let C poll first (the case that jumps the queue today). Race C's next park against C resolving, and assert C parked again and `slotNames(directory)` is [].
- Let B go and assert B's lease.slot is slot-0. Let C go and assert it parks again, since B holds the slot. B.release(), let C go, and assert C gets slot-0.
- In finally, release any lease, make any still-parked sleep reject and await the pending acquire, then call rmSync.
- On today's code C takes slot-0 at the first race, so the test fails. It is meant to fail before the fix; that is the proof.
- **Recovery test (sketch-smoke.test.mjs, new test).** Plant two waiters that sort older than any real ticket, each a folder holding a pid file of the same name:
- `claim-1-dead`: the pid of a finished spawnSync(process.execPath, ['-e','']), with a fresh mtime.
- `claim-1-hung`: String(process.pid) (live), with the folder mtime set to STALE_CLAIM_MS + 60 s ago.
Then acquireSlot({directory, slots: 1, sleep: () => assert.fail('a crashed or hung waiter held the queue')}) must return slot-0 at once. Assert the hung folder was swept and the dead folder is still there (left for the age sweep, as today). Remove the temp folder in finally.
This proves a crashed waiter cannot block the queue forever.

**Left, with reasons.**
- The slot count, `SMOKE_SLOTS`, `SCRAPKEEP_LOCK_DIR`, `SCRAPKEEP_QUIET_DIR`, pollMs (2000), HEARTBEAT_MS, STALE_CLAIM_MS and every command line stay as they are.
- Leave holdQuietSync and quietHolder alone. The quiet hold only counts busy slots and never reads waiters; queued waiters keep their tickets while a hold stands and are served in order afterwards.
- Do not add a cross-process ticket counter file, such as a monotonic number under a lock. It needs its own lock and stale handling, and the arrival time in the name already gives a total order.
- Do not hand a slot to waiters by count (`older waiters < free slots`). It saves at most one poll per handoff and adds a count pass.
- Do not sweep a dead-pid fresh waiter at once. The existing test 'a stale waiter directory is swept and a fresh one is kept' pins that such a folder survives, and the queue already ignores it, so it costs nothing to keep.
- Keep the log line `sketch:smoke waiting for a machine slot (${slots} occupied)`. When a waiter is queued behind an older one while a slot is briefly free, the count is slightly off for at most one poll. scripts/gate/display-run.test.mjs:160,180 pins the substring.
- Do not change scripts/sketch-smoke.mjs, sketch-fast.mjs, sketch-nightly.mjs, gate/display-run.mjs or frametime-check.mjs. None of their calls change.
- Do not change any doc. STRUCTURE-SWEEP.md already describes a call that waits its turn, and the pool row and units.tsv are updated by the coordinator, not the writer.
- Touch no files under sketches/core-loop/src. That avoids G23 (comment lines in src, in flight at 6d0123ea4).

**Done looks like.** The unit is done when all of these hold:
- **Ticket name.** acquireSlot names each waiter `claim-<Date.now()>-<pid>-XXXXXX`.
- **Queue.** The one waiter loop sweeps stale waiters and reports whether an older waiter with a live pid and a fresh folder still waits. While one does, the waiter skips the slot walk.
- **Tests.** The two new tests in scripts/sketch-smoke.test.mjs pass. The order test fails on 57138f3fb, which shows it measures the change. Every existing lock test passes unchanged, including:
  - 'two runs acquire two slots and a third waits'
  - 'a stale waiter directory is swept and a fresh one is kept'
  - the quiet-hold tests
  - 'independent runs share slots and reclaim a killed holder'
  - scripts/sketch-nightly.test.mjs 'the nightly waits on the smoke runs' machine slot...'
  - scripts/gate/display-run.test.mjs 'two drawn runs wait for one lock...'
- **Checks pass:**
  - `node scripts/ci/node-tests.mjs --shuffle`
  - `npm test`
  - `npm run format:check`
  - `npm run lint:js`
  - `npm run sketch:lint`
  - one plain `npm run sketch:fast -- --base origin/entropy/gate`
- **Scope.** No other file changes, the code adds no comment, and package.json is untouched.

**Focused tests.**
- node --test scripts/sketch-smoke.test.mjs
- node --test scripts/sketch-nightly.test.mjs
- node --test scripts/gate/display-run.test.mjs
- node scripts/ci/node-tests.mjs --shuffle
- npm run sketch:fast -- --base origin/entropy/gate

**Risks.**
- **Mixed versions during rollout.** Worktrees on older bases run the old lock, which names waiters `claim-<pid>-` and never queues. Old callers can still jump the queue until every worktree is rebased. A new caller may also queue behind an old waiter whose pid happens to sort lower. There is no deadlock, because the old waiter takes a slot as soon as one frees. The full benefit arrives only once callers run the new code.
- **Clock steps.** If the system clock steps backwards (an NTP correction) between two arrivals, the later caller sorts first once. It is bounded and harmless: order is wrong for one handoff, and no slot is lost.
- **Pid reuse.** If a crashed waiter's pid is reused by an unrelated live process within 90 s, that folder blocks the queue until its mtime goes stale, at most STALE_CLAIM_MS (90 s). No folder is left blocking forever.
- **Stalled waiter.** A waiter whose event loop stalls for 90 s or more is swept while still running, and its later rename then throws ENOENT. That exists today and is not made worse, but a longer queue means more time spent waiting.
- **Wait is bounded, not shortened.** FIFO caps a waiter's wait at its queue position times the length of a run. It does not shorten total waiting while about five writers share 2 slots for runs of 10 to 20 minutes. The 1,910 s seen in LEAD-215 may partly be plain contention, not only lost races.
- **Test hang on the old code.** The order test must race C's park against C resolving and carry a timeout. Otherwise it hangs instead of failing on the unchanged code.

**Not settled.**
- **Overlap with this round's candidates.** I found none.
- G25 owns scripts/sketch-fast.mjs, which G24 does not touch. I did not check whether G25 also edits scripts/sketch-smoke.test.mjs. If it does, a textual merge is likely but the tests do not interact.
- T10 is scripts/gate/ release-gate tests; B8 is tools/bot_driver.gd; G26 is the comment lines in sketches/core-loop/tools; G23 is the comment lines in src. None of these touch the lock or its tests.
- **Waits before and after.** I did not measure them. A before-and-after reading needs several concurrent sketch:fast calls on the Mac Studio, which this read-only scope cannot run. The proof offered is the deterministic in-process order test, not a live timing.
- **The incident date.** The pool row's date (29 November 2026) is later than today's date (28 November), so I could not tie the 1,910 s wait to a receipt.

## The check of the scope

**Holds:** no.

**Callers or pins the scope missed.**
- scripts/gate/shard.mjs:801 joins the default /tmp pool (scrapkeep-sketch-smoke.slots) with SMOKE_SLOTS defaulting to "3". GATE.md:64 says the first run keeps the caller's SCRAPKEEP_LOCK_DIR. Writers' sketch:fast and sketch:smoke calls join the same folder with the default of 2 (machine-lock.mjs:22). So waiters with different slot counts share one queue. The scout lists both counts but never weighs this. Under its strict rule (skip the whole walk while any older live waiter waits), a 3-slot shard queued behind a 2-slot writer cannot take a free slot-2 that the writer can never use. slot-2 sits idle until slot-0 or slot-1 frees. Today the shard takes slot-2 at once. That is a behaviour change in throughput, not a test break. The old briefs that ran SMOKE_SLOTS=6 (W13-INTEGRATION-3.md:1074) are the same case.
- No other missed caller. Re-ran `git grep -n -P 'machine-lock' 57138f3fb -- . ':!*.tsv'`. It gives 7 code hits (frametime-check.mjs:17, gate/display-run.mjs:8, sketch-fast.mjs:53, sketch-nightly.mjs:8, sketch-nightly.test.mjs:7, sketch-smoke.mjs:58, sketch-smoke.test.mjs:105 fixture copy list) plus 4 survey lines in shared/structure-sweep/scripts.md. All match the scout.
- Ran `git grep -n -P 'claim-\\d|claim-\[|\^claim|claim-\(' 57138f3fb -- .`: 0 hits. Nothing parses a claim name or matches it with a pattern, so the new ticket format breaks no reader.
- Ran `git grep -n -P 'sketch-smoke\.slots|scrapkeep-quiet-hold' 57138f3fb -- . ':!*.tsv'`. Outside machine-lock.mjs it finds only sketch-smoke.test.mjs:802,859,867 (they count slot-* names and check the folder ends empty, so they are unaffected) and survey lines.
- Checked for a slot holder that waits for a second slot. The search was `git grep -n -P 'sketch-smoke\.mjs|sketch:smoke|frametime-check|display-run' 57138f3fb -- scripts/sketch-fast.mjs scripts/gate/shard.mjs scripts/sketch-nightly.mjs`. It gives only shard.mjs:487 (shard spawns smoke and holds no slot itself) and sketch-fast.mjs:16 (it imports spawnCollect only). No slot holder waits on the same pool, so first-come order adds no deadlock. display-run's acquireDrawnSlot holds the one-slot drawn pool and then queues for the machine pool. Machine holders never wait for the drawn pool, so there is no cycle.
- Test fixtures that run sketch-smoke.mjs as a child set their own SCRAPKEEP_LOCK_DIR (sketch-smoke.test.mjs:154-155, 839-840, 1840-1841, 1969-1970), so no test run queues behind real waiters in /tmp.

**Claims in the scope that are wrong.**
- 'No change to the number of slots' is true of the setting but not of the slots a caller can use. Under the strict rule, a caller with a higher SMOKE_SLOTS (shard.mjs default 3) loses the slots above an older lower-count waiter's range for as long as that waiter is queued. The plan's 'leave' list rejects any count-aware rule only as saving 'at most one poll per handoff'. That holds when every caller has the same count. With mixed counts it costs a whole run length of an idle slot.
- The 'done' list says the order test 'fails on 57138f3fb, which shows it measures the change'. That is right for a behaviour change, but it contradicts STRUCTURE-SWEEP.md 'Work order' step 3 ('add the test, see it pass on the unchanged code, then refactor'), hard limit 1 ('No change to ... timing'), and the hand-in line 'why nothing observable changed'. The scope never says this unit departs from those rules, so a reviewer could block it.
- Minor: 'pc.mjs stepEnv uses SLOT_POOL (4 in its test)'. SLOT_POOL is a constant 4 at pc.mjs:31, and each step gets its own lock folder (pc.mjs:611, locks/<id>), so the PC lane never shares the /tmp pool. This does not affect the plan.
- Everything else checks out against machine-lock.mjs at 57138f3fb. The 2 s poll and STALE_CLAIM_MS 90 s are right: sweep at line 73 and slotOwner at line 39 treat an age of 90 s or more as stale. HEARTBEAT_MS is 15 s. renameSync(claim, slot) at line 235 is the atomic publish. The quiet-hold give-back at lines 236-240 keeps the claim name. finally rmSync is at line 266. slotOwner throws on an invalid pid. processLive returns null for an invalid pid, true on EPERM and false on ESRCH (proc.mjs). Date.now() stays 13 digits until 2286.

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** Keep the scout's shape: everything in machine-lock.mjs, no new export, no new file, no change to any caller or command line. Make the queue aware of slot counts so mixed SMOKE_SLOTS callers lose nothing. It costs about 3 more lines than the strict rule.

1. **Ticket name.** Line 207 becomes `mkdtempSync(path.join(directory, `claim-${Date.now()}-${slots}-${process.pid}-`))`. The arrival time comes first, so names sort by arrival. The slot count is the field after it. The pid and the mkdtemp suffix break ties.

2. **Sweep returns the slots an older waiter could take.** Turn sweepStaleWaiters into one private function, for example `slotsAhead(directory, own)`, with the same single loop over claim-* folders. It returns a number:
   - A folder 90 s old or more is released, as today.
   - A folder with `name < own` whose pid file gives `processLive(...) === true` counts. Its own slot count adds to `ahead = Math.max(ahead, n)`, where n is `Number(name.split("-")[2])`.
   - A field that is not a positive integer gives n = `slots`, which blocks the whole walk. That covers old-format `claim-<pid>-XXXXXX` names from worktrees on older bases, and fixture names like claim-1-stale.
   - ENOENT is ignored. A null pid (empty or not yet written) does not count, and the function never throws on one.

3. **The walk starts above that range.** Line 225 becomes `const ahead = slotsAhead(directory, owner);` and line 228 becomes `for (let index = ahead; index < slots; index++)`. With no older waiter, ahead is 0 and the walk is exactly today's.
   - An older 2-slot waiter leaves slot-2 to a newer 3-slot caller.
   - An older 3-slot waiter blocks a newer 2-slot caller completely.
   - Dead-holder reclaim on the skipped slots is done by the older waiter's own walk.
   - Rename, mutual exclusion, quiet hold, heartbeat, release, waitMs and the log line `sketch:smoke waiting for a machine slot (${slots} occupied)` do not change. display-run.test.mjs:160,180 pins that line's substring.

4. **Tests, all in scripts/sketch-smoke.test.mjs.** Keep the scout's order test and recovery test. Add one mixed-count test:
   - Hold slot-0 and slot-1 with two in-process leases (slots 3).
   - Park an older waiter with slots 2.
   - Spin past the millisecond.
   - Acquire with slots 3 and a sleep that calls assert.fail. It must return slot-2 at once.
   - Release everything in finally and remove the temp folder.
   The order test and the mixed-count test fail on 57138f3fb, because the newer waiter takes the slot. The recovery test passes there, since the recovery is today's.

If the coordinator prefers the scout's strict rule, which is 3 lines shorter, the brief must record the cost and accept it: while a 2-slot waiter is queued, a shard on SMOKE_SLOTS=3 can leave slot-2 idle for up to one run. I recommend the count-aware variant: shard.mjs:801 really shares /tmp with writers on the Mac Studio, and the extra code is one field and one loop bound.

**What the brief must carry.**
- **Say the behaviour change is intended.** The unit changes the order in which the lock hands out slots, a tool behaviour and not a game one. Writer hard limit 1 ('timing') does not apply to it. Work order step 3 is replaced: the order test, and the mixed-count test if adopted, are meant to fail on the base 57138f3fb and pass after. The writer runs them on the base once and reports the failure. The pull request text describes what changed for callers (first-come order) in place of 'why nothing observable changed'.
- **Name the only files the writer may change.** They are scripts/lib/machine-lock.mjs and scripts/sketch-smoke.test.mjs. Do not touch sketch-smoke.mjs (its re-export list at lines 53-58 and 77-85 stays as it is), sketch-fast.mjs (G25 owns it), sketch-nightly.mjs, gate/display-run.mjs, gate/shard.mjs, frametime-check.mjs, any doc, or anything under sketches/core-loop (G23 owns the src comments; G26 owns the tools comments).
- **Handle mixed slot counts.** shard.mjs:801 joins the default /tmp pool with SMOKE_SLOTS 3 while writers use 2. The queue must not leave a slot idle that no older waiter can use. Either use the count-aware ticket (`claim-<Date.now()>-<slots>-<pid>-`, walk starting at the largest slot count among older live waiters) with a test that proves it, or record the idle-slot cost as an accepted assumption.
- **The sweep must never throw.** It counts only an older waiter that is alive (processLive === true) and whose folder is fresh. It ignores ENOENT and an empty or invalid pid file. It treats a slot-count field that is not a positive integer (old-format names from older worktrees, test fixture names) as blocking the whole walk. Its stale release stays exactly as today.
- **These existing tests must pass unchanged:**
- sketch-smoke.test.mjs: 'two runs acquire two slots and a third waits'. Its wouldWait call made inside the third waiter's sleep now queues behind that waiter and must still return true.
- 'a stale waiter directory is swept and a fresh one is kept'. A fresh folder with a dead pid must survive.
- 'a dead pid slot is reclaimed without waiting'.
- the two unkillable-pid tests.
- the bad-pid test: 'invalid slot pid' must still throw from slotOwner.
- 'a lease heartbeat refreshes its claim mtime'.
- 'a slot published after a long wait is never born stale'.
- 'acquireMachine claims a slot and records wait duration'.
- 'independent runs share slots and reclaim a killed holder'.
- every quiet-hold test.
- sketch-nightly.test.mjs 'the nightly waits on the smoke runs' machine slot and gives up at its wall budget'.
- display-run.test.mjs 'two drawn runs wait for one lock across worktrees...'. It pins the substring 'waiting for a machine slot'.
- **Make the new tests deterministic.**
- One process, a parked sleep hook per waiter, and a spin past one millisecond between tickets. Same-millisecond tickets from one process sort by the random mkdtemp suffix.
- Race the newer waiter's next park against its resolution, so the test fails on the old code and does not hang.
- Give the test `{ timeout: 5_000 }`.
- Use an mkdtempSync folder. In finally, release every lease, reject every parked sleep, await the pending acquires, then rmSync.
- Pass `node scripts/ci/node-tests.mjs --shuffle`.
- **Add no code comment.** Keep the log line text. Make no change to pollMs, HEARTBEAT_MS, STALE_CLAIM_MS, machineSlotCount, SMOKE_SLOTS, SCRAPKEEP_LOCK_DIR, SCRAPKEEP_QUIET_DIR, holdQuietSync or quietHolder. Add no new export or dependency, and make no package.json edit.
- **State the rollout limit in the pull request.** Worktrees on older bases keep the old polling lock. They can still jump the queue, and their `claim-<pid>-` waiters may sort ahead of new tickets. There is no deadlock, but the full benefit arrives only once callers run the new code.
- **Checks:**
- node --test scripts/sketch-smoke.test.mjs
- node --test scripts/sketch-nightly.test.mjs
- node --test scripts/gate/display-run.test.mjs
- node scripts/ci/node-tests.mjs --shuffle
- npm test
- npm run format:check
- npm run lint:js
- npm run sketch:lint
- one plain `npm run sketch:fast -- --base origin/entropy/gate`. That call itself waits in the lock, so run it with nohup and caffeinate -w per writer rule 8.

Keep the command-shape rules: no `$(...)`, no pipes on git push or gh, and run each one alone.
- **Unsettled.** I did not check G25's test files. If G25 also edits scripts/sketch-smoke.test.mjs, the coordinator should expect a textual merge in that file. The tests do not interact. No live before-and-after wait was measured. The LEAD-215 date (29 November) is after today (28 November), so the incident receipt cannot be tied to a run.
