extends Node
# One JSON line for every hit on the ball, and one for every death, to check
# that the damage rule and the marks are fair. Off unless a source run starts
# with `-- --hit-log=<file>`; `node scripts/hit-log-summary.mjs <file>` sums it
# per fight. Health and armour are shares of full health.

const SafeStore := preload("res://src/core/safe_store.gd")

var events
var run
var player
var _path := ""
var _arena := false


func setup(events_ref, run_ref, player_ref, path: String) -> void:
	name = "HitLog"
	events = events_ref
	run = run_ref
	player = player_ref
	_path = path
	events.stage_entered.connect(func(_stage: int, _retry: bool): _arena = false)
	events.stage_content_cleared.connect(func(reason: String):
		if reason == "arena" or reason == "arena_retry":
			_arena = true)
	events.player_hit.connect(func(amount: float, source: String): _write(amount, source, false))
	events.player_died.connect(func(): _write(0.0, "", true))


func _write(amount: float, source: String, died: bool) -> void:
	var line := JSON.stringify({
		"time": snappedf(run.run_time, 0.01),
		"place": "stage%d%s" % [run.stage, "-boss" if _arena else ""],
		"source": source,
		"attempt": run.retries + 1,
		"share": snappedf(amount / run.max_hp, 0.001),
		"health": snappedf(run.hp / run.max_hp, 0.001),
		"armour": snappedf(run.mass / run.scrap_per_hp / run.max_hp, 0.001),
		"speed": snappedf(player.planar_velocity().length(), 0.1),
		"died": died,
	})
	var err := SafeStore.append_line(_path, line)
	if err != OK:
		push_warning("hit log: cannot write %s (%s)" % [_path, error_string(err)])
