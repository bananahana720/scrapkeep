extends RefCounted

# Switches for the handmade touches that are on trial: the ball that keeps its dents, the reel that counts a hook chain,
# and the tune a chain plays. Off, the game shows and plays what it did before them. A developer's game turns all three
# with F12, and starts without them with --no-handmade.

# Whatever keeps what it made joins this group and answers `handmade_changed`.
const FOLLOWERS := "handmade_followers"
const OFF_FLAG := "--no-handmade"

static var dents := true
static var reel := true
static var tune := true


static func all(on: bool) -> void:
	dents = on
	reel = on
	tune = on


# All of them on, unless they all are already.
static func turn() -> bool:
	all(not (dents and reel and tune))
	return tune


static func reset_for_tests() -> void:
	dents = true
	reel = true
	tune = true
