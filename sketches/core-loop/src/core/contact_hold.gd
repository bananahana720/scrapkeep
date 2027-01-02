extends RefCounted

# How long a struck machine stands still, and its picture with it. The one place that decides it: juice.gd says what
# the blow is worth and what the budget and the player's hit-stop slider leave of that, game.gd holds the body that
# long, and enemy_clips.gd and machine_body.gd hold the picture by the same slider.

# At full the body stands this much longer than the blow's own worth, and never outside these seconds.
const GAIN := 1.45
const LEAST_S := 0.054
const MOST_S := 0.08

## The player's hit-stop slider, 0 to 1.
static var comfort := 1.0


static func reset_for_tests() -> void:
	comfort = 1.0


## `asked_s` is the whole blow's stop, `sent_s` what slider and budget left of it. The hold shrinks by the same share.
static func seconds(asked_s: float, sent_s: float) -> float:
	if asked_s <= 0.0 or sent_s <= 0.0:
		return 0.0
	return clampf(asked_s * GAIN, LEAST_S, MOST_S) * minf(sent_s / asked_s, 1.0)


## How long the picture of a struck machine waits at the place it was struck.
static func picture(seconds_at_full: float) -> float:
	return seconds_at_full * comfort
