extends RefCounted

const AppShell := preload("res://src/core/app_shell.gd")
const SimClock := preload("res://src/core/sim_clock.gd")


# Time is counted in steps from here on, not by the clock of the machine. A drawn game keeps the real clock. It stands
# outside the robot's driver, which may not read a clock that the music shares (scripts/challenge/gates-lib.mjs).
static func count_steps() -> void:
	if AppShell.headless():
		SimClock.ticks = true
