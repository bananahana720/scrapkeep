# Hunting faults in one area

You are a fresh reader. Your job names an area under `sketches/core-loop/src`. Most of it was written in the last days by many hands at once. Find what a player would run into, and prove it.

## What counts

A fault that shows in a normal run: a ball that is stopped, thrown or lost without cause; an enemy, machine or boss that freezes, floats, hits through walls or cannot be beaten; a goal, gate or reward that can stay closed for good; something left over from the last run, park or pilot; a different result at 60, 90 and 120 Hz; a crash, an error line, memory or nodes that keep growing; a save that loads wrong; a sign that says something untrue.
Not style, naming, missing comments, or what "could" happen without a way to get there.

## How

1. List the files by what changed most: `git diff --stat origin/main...origin/t3/trunk -- <area>`. Read whole files, with their callers. Look hardest where two systems hand over: start, end, death, retry, change of park, pause, two things in the same tick.
2. Write each suspicion down in one line, then try to refute it from the code. Keep only what survives.
3. Prove each survivor with a small test on the real scene or the real wrapper, not on a stand-in. It must fail for the reason you claim. No proof after an honest try: list it under "suspected".
4. Repair it when the cause is clear, the change is under about 40 lines, and it changes no feel, number or look somebody chose. One commit per fault, test and repair together, the message says what the player saw. Otherwise commit nothing but describe it. A test that stays red is never committed.
5. Momentum is sacred: no repair may stop, steer or slow a rolling ball or turn the player's camera.

Go on until two passes over your area bring nothing new.

## Report

As in CLOUD-WORKER.md, but one line per fault: what the player sees, where (file:line), proof (test and its line before and after), repaired or open, commit. Worst first. Then "suspected", then the files you did not read. Say plainly when an area is clean.
