extends RefCounted

# Whatever reads this or FlashGuard once and keeps what it made: it joins this group and answers
# `comfort_changed` when either is changed in mid-run (game.gd).
const FOLLOWERS := "comfort_followers"

static var reduced_motion := false


static func reset_for_tests() -> void:
	reduced_motion = false
