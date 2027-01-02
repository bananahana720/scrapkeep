extends RefCounted

# Which starts may play on the player's own save: only those whose every flag is listed here. A flag nobody has listed,
# a new one too, plays in DIR instead. List a flag only if a run played with it is a run the player would have had without it.

const DIR := "user://dev"
# Says on purpose: play on the player's own save, whatever the other flags are.
const REAL := "--real-save"

const HARMLESS := [
	# The menu entry of an older installed AppImage says these. Without them the rules are the same, and a core is carried no more.
	"--heat=on", "--overtime=on", "--marked-hull=on", "--carry-core=on",
	"--no-intro", "--no-stills", "--boot-card", "--boot-profile", "--boot-sync",
	"--telemetry", "--no-telemetry", "--sitting-notes",
]
const HARMLESS_VALUES := [
	# Picture and sound.
	"--fullscreen=", "--preset=", "--models=", "--ball-look=", "--telegraph=", "--discovery=",
	"--music=", "--breath=", "--drop-room=", "--fight-mix=", "--set-director=", "--deck=", "--voice=",
	# Records beside the save.
	"--telemetry-dir=", "--telemetry-build=", "--sitting-notes-hitch=", "--hit-log=",
	"--frame-log=", "--frame-log-warmup=", "--frame-log-seconds=",
	# The Finder on older Macs adds this one by itself.
	"-psn_",
]


# The first flag that keeps a start off the player's save, or "" when it may play there.
static func odd_flag(args: PackedStringArray) -> String:
	if REAL in args:
		return ""
	for arg in args:
		if arg.begins_with("-") and not arg in HARMLESS and not HARMLESS_VALUES.any(func(known: String) -> bool: return arg.begins_with(known)):
			return arg
	return ""
