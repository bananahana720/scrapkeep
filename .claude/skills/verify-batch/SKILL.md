---
name: verify-batch
description: Film the same moments of every park, Warden and arena on the old trunk and on a new version of Scrapkeep, and let a fresh agent say what looks worse. Use before a batch of joined work is pushed to the trunk, and when asked whether a change broke the look somewhere else.
---

# See what a batch made worse

Tests do not see a black floor, a crate that hides the ball or paint of the wrong colour. This does, in three steps.

## 1. Film both versions

`node scripts/batch-look.mjs <old full SHA> <new full SHA>`

It makes two checkouts in the out folder, imports them, films both without a window or sound, and removes the checkouts. The new game takes every place from the old one, so both show the same spot. One line for each moment:

- `same`: the picture did not change. Nobody has to look.
- `look`: it changed. `pairs/NNNa.jpg` and the letters after it show both versions beside each other, and nobody is told which one is new.
- `apart`: the two do not show the same moment, for example because the machine did not break on one side. The call ends with 1; with 3 when a film failed or nothing was filmed. Find out why before you go on.

`--only stages=3,4` films a part, `--moments ram,warden` only some moments. Without a graphics card add `--sparse`: small, simple pictures, 4 to 15 minutes for each park and version. It shows shapes, places and strong colours; brightness and glow need a PC or a Mac.

## 2. A fresh agent judges

Start a new agent that built nothing in the batch. Give it this and nothing else: "Read <out>/pairs/ASK.md and do what it says." Do not tell it which commits are in the batch, what you expect, or that a side is new. Above 40 pairs, use one agent for each 40 and add one sentence: "Only the numbers 001 to 040, and write to answers-1.txt." Then put the files together: `cat answers-*.txt > answers.txt`.

## 3. Open the answers

`node scripts/batch-look.mjs --verdict <out> --answers <out>/answers.txt`

It turns left and right back into old and new: one line for each moment, `yes`, `NO` or `ask`, with the pair. `ask` means that something clearly differs and the judge could not say which side is wrong: if nobody in the batch wanted that change, it is a fault. It ends with 1 when something got worse, when an answer is missing and when a moment was apart. Open every pair with a `NO` yourself. A change somebody wanted is no fault: say which pull request wanted it.

## Is the judge awake?

`--fault <file.patch>` puts a known fault on the new version first. Do that with one fault now and then, among pairs without one. A judge that misses it, or that finds faults in clean pairs, is not worth asking.

What it cannot see: anything that only shows in motion, a place no moment goes to, and sound. For sound there is `tools/sound_roll_call.gd`.
