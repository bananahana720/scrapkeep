# Product principles

What Scrapkeep is, who it is for, and how to choose when two good things collide. How it looks and feels is in [DESIGN.md](DESIGN.md); what we protect is in [SECURITY.md](SECURITY.md).

**Open question** marks a proposal the owner has not confirmed. Work with the proposal until they answer.

## What it is

You are a wrecking ball with momentum, in a place that rewards curiosity. Scrapkeep is a single-player 3D role-playing roguelite: roll, bank, launch, grapple and smash through open parks, build a pilot's kit, and beat the machines that run the place.

The target is a finished alpha of about 90 minutes (never under 75, measured), good enough to impress somebody who makes games for a living. Its first player is the owner, who judges whether it is fun. We judge whether it is ready to be played.

## What every part must do

1. **Momentum is the game.** Speed is earned, kept and spent as a weapon. A feature that works best when the ball stands still is the wrong feature.
2. **Places invite, they do not funnel.** At speed the player can spot something exciting, reach it on a line that feels good, and carry the speed back into the run.
3. **Smashing matters.** It opens a route, reveals a secret or changes a fight.
4. **Every choice changes how you play.** An upgrade changes how the player moves, aims, positions or takes risks, and it is felt within seconds. If only the damage number moved, it is not finished.
5. **Greed is a real question.** The price is visible before it is paid, and the player accepts it with the ball, at speed, without a menu.
6. **Hard but fair.** A correct player is never hurt and every blow can be avoided. After a death the next run starts at once.
7. **There is a why.** The place, machines, goals and signs belong to one world, and the player can work out what a place was without reading.
8. **A promise is kept.** Cards, signs and key hints say exactly what happens. If the words and the game differ, that is a bug.
9. **Growth shows.** Weight, kit and pilot change visibly. Wild and accidental synergies are welcome.

## What we do not make

- Flat stat upgrades ("+10 % damage"), generic elemental damage over time, or enemies that are only a pile of health.
- A shop, or a second health bar, during a fight.
- Waiting, grinding, or tutorials made of text.
- **Open question.** Proposal: no multiplayer, no accounts, no online service, no ads and nothing to buy with real money, in this alpha or later.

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
- **Rebuild rather than polish.** If it still looks or feels off after a few tweaks, throw it out.
- **Green tests are a floor.** They show that nothing known broke, not that it is good. Somebody who did not build it plays it and judges it.
- **Take the creative lead.** Bring the owner only these: the core movement fantasy, reversing a decision, cutting major content, money, accounts, or `main`. Come with a recommendation and keep other work moving.
- **Do not guess at taste after the fact.** If a repair would also change strength or feel, ship the repair alone and propose the rest with numbers.

## Settled, do not reopen

Rigid-body rolling, open parks, weathered materials with grounded light, four-phase bosses, the chosen music, ball and dash shown together on the display, and no hit marks at the crosshair.

## Ready to play means

- A fresh save plays from launch to the end with no developer flags and no outside knowledge.
- No known crash, dead end, visible placeholder or major fault in the experience.
- Every space was judged from play, by somebody who did not build it.
- The full checks pass on that exact commit, in the parks a player really gets.
