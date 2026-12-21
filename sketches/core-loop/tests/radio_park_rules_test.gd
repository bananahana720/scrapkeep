extends SceneTree

const RadioTakes := preload("res://src/core/radio_takes.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const PhaseMusic := preload("res://src/presentation/phase_music.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("radio_park_rules_test")


func _initialize() -> void:
	var launch: Dictionary = RadioTakes.take("take-highdraft-hands-up").found
	_t.eq("one Islands gate launch earns the take", RadioTakes.needed(launch), 1)
	_t.check("the launch counts on Islands", RadioTakes.counts(launch, {}, 5))
	_t.check("the launch does not count on Crown", not RadioTakes.counts(launch, {}, 6))
	var flood: Dictionary = RadioTakes.take("take-flood-gates-submerged").found
	for event in ["plunge_pool_flood", "west_wash_flash_flood", "wasteway_flash_flood", "sump_flood", "meander_flash_flood"]:
		var args := {"event_id": event, "outcome": "passed"}
		_t.check("surviving %s counts" % event, RadioTakes.counts(flood, args, 1))
		_t.eq("other listeners still see the park event", args.event_id, event)
		args.outcome = "lost"
		_t.check("losing %s does not count" % event, not RadioTakes.counts(flood, args, 1))
	var stampede := {"where": {"device_id": "scrap_stampede", "won": true}}
	var bounty := {"device_id": "hauler_bounty", "won": true}
	_t.check("winning a bounty counts as a stampede", RadioTakes.counts(stampede, bounty, 3))
	bounty.won = false
	_t.check("losing a bounty does not count", not RadioTakes.counts(stampede, bounty, 3))
	for id in ["take-champion-club-mix", "take-waking-sleepwalk", "take-mind-overclock"]:
		var tune: String = RadioTakes.take(id).found.tune
		_t.check("%s listens for a packaged anthem" % id, tune in PhaseMusic.TRACKS and MusicRows.take_manifest(tune) != "")
	quit(_t.verdict())
