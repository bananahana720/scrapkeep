# Item economy simulator

    npm run sketch:balance -- --size=quick      # a look, about ten minutes on four cores
    npm run sketch:balance -- --size=nightly    # what the nightly run does
    npm run sketch:balance -- --size=full       # every pair as well

It needs no numbers of its own. It boots the real game on the parks' item list, gives the ball a loadout through the
same call a pickup uses, and lets the real combat, build and trigger code run, one tick in one physics frame.
Reports land in `artifacts/local/balance-sim/<size>-<seed>/`: `report.md` to read, `report.json` for everything,
`player_power.json` for whoever needs the strength of a player by park.

## The fight

The ball hangs still and claims 22 m/s. Four machines that never fall stand 5 m away, 2 m apart, without armour.
The gun fires all the time: a gun that is aimed by holding is let go while its window is open, a gun that can be charged is only tapped. A pilot whose gun stays silent fails the run. A build that takes 4 GB of memory or never comes back is stopped, named in the report and fails the run; the fights after it are still played. On a fixed beat the script adds a ram (each second), a bounce and a dash (2 s), a landing,
a smash and a knocked machine (3 s), a released hook (4 s), a full special (5 s), a vault (6 s), a pickup (0.5 s) and a
blow of 6 health taken (2 s). For each 60 health a machine has lost, the game is told of a kill.
These beats are chosen, not measured: they make sure that every kind of event happens.

- **one / crowd**: damage a second on the first machine, and on all four.
- **health**: how much damage it takes to end the pilot: armour takes half of every blow while scrap is left, the hull the rest. In the rows by park the ball weighs what it weighs in a run there, and that weight is armour, hull and hit strength.
- **ram**: what one ram is worth, before armour.
- Each is a multiple of the same pilot with no item.

## Endless chains

Items that do something are put together in groups in which every pair meets, at the most copies a run hands out.
One of every event happens at once, then nobody does anything for six seconds. Strikes that still land in the last
two, beyond what the same build does without the opening, are a chain that feeds itself. The group is then cut down
to the fewest items that still do it. The command fails if it finds one.

One chain is planted on purpose: a pair whose kills are told a tick late, outside the game's limits on chains. If the
hunt misses it, the command fails too.

## Against real play

    npm run sketch:balance -- --check

A bot rolls through the first park for a minute with each of a few loadouts, three times, against machines that keep
coming and never fall. Each drive is compared with the same drive without items, because one drive differs from the
next up to threefold. The report then carries the average error. The bot rams about once in six seconds, much
less often than the script here, so the script flatters items that need a ram. Items that need a kill are left out of this
check, because nothing falls in it.

## A player by park

`player_power.json` gives six parks and three amounts of luck: one, two or four parts a park.
The first comes from the park's gate, which shows two and remembers what it showed; either is taken by chance. The others
are finds, drawn the way a vault draws, without a pilot's own relics. The rows are read at the 10th, 50th and 90th
percentile. The weights are what whole test runs weighed on arrival: a run that goes straight ahead, one that does the side jobs, and the middle.

The nightly run uses the day as its seed, so each night draws other pairs and loadouts.

## What it cannot see

- Items that only move the ball: speed, reach of the hook, extra jumps. The report says so instead of calling them dead.
- Aim, missed shots, walls, armour, and the way a real crowd moves.
- A last-moment rescue, because the ball never gets that low.

The same seed gives the same numbers.
