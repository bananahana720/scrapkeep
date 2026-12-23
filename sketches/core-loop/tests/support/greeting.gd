extends RefCounted

# A park's greeting is for a pilot who has been out before, and comes once the park has been quiet
# for a while. A new pilot's first run opens with the pilot's own line instead.

const PilotStory := preload("res://src/core/pilot_story.gd")


# Before the run starts: every pilot has one run behind them.
static func returning(profile) -> void:
	var runs := {}
	for short in PilotStory.SHORT_TOKENS.values():
		runs[short] = 1
	profile.add_stat("deaths", 1)
	profile.set_memory({"runs": 1, "pilot_runs": runs})


# The park's quiet is over.
static func due(bubble) -> void:
	bubble._process(bubble.HELLO_AFTER_S)
