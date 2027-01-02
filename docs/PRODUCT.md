# Product principles

What Scrapkeep is, who it is for, and how to choose when two good things collide. How it looks and feels is in [DESIGN.md](DESIGN.md); what we protect is in [SECURITY.md](SECURITY.md).

## What it is

You are a wrecking ball with momentum, in a place that rewards curiosity. Scrapkeep is a single-player 3D wrecking-ball run-and-gun roguelite with role-playing growth: roll, bank, launch, grapple, shoot on the move and smash through open parks, build a pilot's kit, and beat the machines that run the place.

The target is a finished alpha of at least 90 minutes over several runs together, with 45 to 55 minutes for one won run. It must be good enough to impress somebody who makes games for a living. Its first player is the owner, who judges whether it is fun. We judge whether it is ready to be played.

Its taste: rule-breaking roguelite synergies, tactile mechanical gunplay, salvage and tinkering energy, high-risk greed, and crunchy retro-tech and analog feedback.

## The target

The owner wants a game that is hard by default, but polished and fair: the pressure of a difficult Left 4 Dead 2, mechanics like Dark Souls, and the depth, complexity and visual style of The Binding of Isaac: Rebirth. With it come hordes like World War Z, music at the core like Hi-Fi Rush, and parks that loop like a Stern pinball table, with run-and-gun and hack-and-slash as the fight. The fight should be as visceral as God of War, moving should thrill like Tony Hawk and Skate, and both should have the scale of Titanfall 2.

What we take from each is our reading, and the owner can correct it:

- **Left 4 Dead 2: a run has a pulse.** Calm, build-up, horde, special enemies, a breather and a finale follow how the player is doing, not only a clock. A horde announces itself. A breather keeps the ball rolling and is never a wait. Playing well is never quietly punished.
- **Dark Souls: you win by learning.** Every attack is announced and has an answer. A greedy extra hit costs something. The price is a worse line, a spent charge or a lost opening, never control of the ball. The next try goes better because the player knows more.
- **Isaac: Rebirth: every run is its own story.** Items combine into builds nobody planned, and the ball shows what it carries. Runs unlock variety, not raw strength. Depth comes from items that act on each other, not from a longer list. The style is bold and unmistakable in shape and silhouette, in our own weathered materials, without the pixels or the gore.
- **World War Z: the crowd is one creature.** It pours in, piles up and is mown down. The many hardly hurt; the few heavy ones among them do, each with its own warning. However thick the crowd, it never slows the ball.
- **Hi-Fi Rush: the world keeps the beat, the player may.** Machines may hold a blow for the beat. A hit on it earns more, a hit off it still works. The beat never moves the ball, bends time or shortens a warning, and with the sound off the fight stays fair.
- **Stern pinball: the park is a table.** Lit shots (marked lanes and targets that pay when hit), modes (short optional challenges) and a peak give a run through a park its shape. They are an offer: the way on never waits for them. Staying for more makes an optional fight harder; playing well alone never does.
- **God of War: every blow has weight and a face.** A heavy hit changes the machine that takes it: something bends, tears off or falls. A boss fight rises in clear steps, and the player's own hit ends each one. The ball and the aim are never taken away for a show.
- **Tony Hawk and Skate: a line is a sentence.** Different moves link into one line, repeats add nothing, and the landing is a skill. A poor landing ends the line, never the ball's roll. The line is spent on one thrown machine: it buys reach and choice, not a bigger number.
- **Titanfall 2: speed is carried through hard places.** A move is easy to start and hard to chain. Walls, hooks and drops keep or add speed, and the level teaches them. Things far bigger than the ball give the speed its scale.

## What every part must do

1. **Momentum is the game.** Speed is earned, kept and spent as a weapon. A feature that works best when the ball stands still is the wrong feature. Ramming and shooting on the move are two skills, each worth mastering, and the best play uses both.
2. **Places invite, they do not funnel.** At speed the player can spot something exciting, reach it on a line that feels good, and carry the speed back into the run.
3. **Smashing matters.** It opens a route, reveals a secret or changes a fight.
4. **Every choice changes how you play.** An upgrade changes how the player moves, aims, positions or takes risks, and it is felt within seconds. If only the damage number moved, it is not finished.
5. **Greed is a real question.** The price is visible before it is paid, and the player accepts it with the ball, at speed, without a menu.
6. **Hard but fair.** A correct player is never hurt and every blow can be avoided. A newcomer loses most first runs and wins about 1 in 4. After a death the next run starts at once.
7. **There is a why.** The place, machines, goals and signs belong to one world, and the player can work out what a place was without reading.
8. **A promise is kept.** Cards, signs and key hints say exactly what happens. If the words and the game differ, that is a bug.
9. **Growth shows.** Weight, kit and pilot change visibly. Wild and accidental synergies are welcome.
10. **Skill is rewarded.** Timing, reflexes, aim, a good line and a quick decision make the same build clearly stronger.
11. **Builds are a sandbox with rules.** Players combine parts in ways we did not plan. The rules underneath stay the same everywhere, so practice and intuition pay off.

## What we do not make

- Flat stat upgrades ("+10 % damage"), generic elemental damage over time, or enemies that are only a pile of health.
- A shop, or a second health bar, during a fight.
- Waiting, grinding, or tutorials made of text.
- Multiplayer, accounts, online services, ads, or anything to buy with real money. Not in the alpha and not later: do not suggest them or build towards them.

## When two principles collide

The higher line wins. Settle these conflicts yourself, without asking.

1. The ball keeps its momentum and the player keeps their aim.
2. The player can read the danger and avoid it.
3. The player's progress is safe.
4. The game holds its [frame time](DESIGN.md#speed).
5. It is exciting: spectacle, chaos, absurd builds.
6. It is realistic.

Example: a boulder that pushes the ball back would feel heavier, but line 1 beats line 6. So the boulder flies off and the ball keeps its speed.

A big effect gives way when it hides a danger or costs too much frame time.

## How we decide

- **Build it rough and play it.** A playable sketch beats a design page. Pitch several different ideas before building one or two.
- **Tweak rather than close.** Code is cheap. A mechanic that does not fit yet stays: remix or refine it until it works with the whole game.
- **Balance by asking more of the player.** When something is too strong, first tie its strength to timing, aim, position or a choice. Lower the number only if that fails.
- **Rebuild rather than polish.** If one version still looks or feels off after a few tweaks, throw that version out and build the idea another way.
- **Green tests are a floor.** They show that nothing known broke, not that it is good. Somebody who did not build it plays it and judges it.
- **Take the creative lead.** Bring the owner only these: the core movement fantasy, reversing a decision, cutting major content, money, accounts, `main`, and what stands under [stop and ask](SECURITY.md#stop-and-ask-the-owner). Come with a recommendation and keep other work moving.
- **Do not guess at taste after the fact.** If a repair would also change strength or feel, ship the repair alone and propose the rest with numbers.

## Settled, do not reopen

- The ball is a rigid body with real weight. Beating a Warden makes it heavy.
- Roll on: a light machine flies aside.
- Wall jumps and throws go where the player looks.
- The ball hops only after a real fall.
- Parks are open. Bosses have four phases.
- The curated systems stay on, and the item catalogue stays pruned.
- Weathered materials under grounded light, and the chosen music.
- The display shows ball and dash together, with no hit marks at the crosshair.

## Ready to play means

- A fresh save plays from launch to the end with no developer flags and no outside knowledge.
- No known crash, dead end, visible placeholder or major fault in the experience.
- Every space was judged from play, by somebody who did not build it.
- The full checks pass on that exact commit, in the parks a player really gets.
