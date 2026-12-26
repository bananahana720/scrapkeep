# smoke: solo (checks fresh-process script cache before lazy load)
extends SceneTree

# Verifies Question D: ending_sequence.gd, its staged pictures, victory_lap.gd, and World 2/3 sceneries + quiet_gun
# stay out of the main.tscn static preload graph and boot cache, and load cleanly on demand when
# the ending sequence or victory lap runs.

const T := preload("res://tests/support/t.gd")

const ENDING_PATH := "res://src/ui/ending_sequence.gd"
const AHEAD_PATH := "res://src/ui/ending_ahead.gd"
const VICTORY_LAP_PATH := "res://src/world/victory_lap.gd"
const STAGE_PATH := "res://src/presentation/ending_stage.gd"
const DIG_SCENERY_PATH := "res://src/presentation/dig_scenery.gd"
const HIGHDRAFT_SCENERY_PATH := "res://src/presentation/highdraft_scenery.gd"
const SPILLWAY_SCENERY_PATH := "res://src/presentation/spillway_scenery.gd"
const QUIET_GUN_PATH := "res://src/presentation/quiet_gun.gd"
const FAR_FILES := ["res://src/presentation/far_land.gd", "res://assets/far/park_dam.tres", "res://assets/far/plateau/wide_0.glb", "res://assets/far/park_dam/own_0.webp", "res://assets/far/sky/dawn_light.hdr"]

var _t := T.new("boot_ending_lazy_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 1. Source guard: no static preload() of ending_sequence, victory_lap, or off-world sceneries.
	var flow_src := FileAccess.get_file_as_string("res://src/core/flow.gd")
	var screens_src := FileAccess.get_file_as_string("res://src/ui/screens.gd")
	var lap_src := FileAccess.get_file_as_string(VICTORY_LAP_PATH)
	var end_src := FileAccess.get_file_as_string(ENDING_PATH)
	_t.check("flow.gd does not statically preload victory_lap.gd",
		not flow_src.contains('preload("%s")' % VICTORY_LAP_PATH))
	_t.check("screens.gd does not statically preload ending_sequence.gd",
		not screens_src.contains('preload("%s")' % ENDING_PATH))
	_t.check("victory_lap.gd does not statically preload ending_sequence.gd",
		not lap_src.contains('preload("%s")' % ENDING_PATH))
	for path in [SPILLWAY_SCENERY_PATH, DIG_SCENERY_PATH, HIGHDRAFT_SCENERY_PATH, QUIET_GUN_PATH]:
		_t.check("ending_sequence.gd does not statically preload %s" % path.get_file(),
			not end_src.contains('preload("%s")' % path))

	# 2. Fresh-process cache guard after loading main.tscn and booting World 1.
	var scene := load("res://main.tscn") as PackedScene
	_t.check("main.tscn loads", scene != null)
	_t.check("ending_sequence.gd is not cached after loading main.tscn", not ResourceLoader.has_cached(ENDING_PATH))
	_t.check("victory_lap.gd is not cached after loading main.tscn", not ResourceLoader.has_cached(VICTORY_LAP_PATH))
	_t.check("ending_stage.gd is not cached after loading main.tscn", not ResourceLoader.has_cached(STAGE_PATH))
	_t.check("dig_scenery.gd is not cached after loading main.tscn", not ResourceLoader.has_cached(DIG_SCENERY_PATH))
	_t.check("highdraft_scenery.gd is not cached after loading main.tscn", not ResourceLoader.has_cached(HIGHDRAFT_SCENERY_PATH))
	_t.check("quiet_gun.gd is not cached after loading main.tscn", not ResourceLoader.has_cached(QUIET_GUN_PATH))

	var game := scene.instantiate()
	game.test_mode = true
	game.table = "default"
	game.ground_behind_menu = false
	root.add_child(game)
	await process_frame
	await process_frame

	_t.check("ending_sequence.gd stays uncached at title", not ResourceLoader.has_cached(ENDING_PATH))
	_t.check("ending_ahead.gd stays uncached at title", not ResourceLoader.has_cached(AHEAD_PATH))
	_t.check("victory_lap.gd stays uncached at title", not ResourceLoader.has_cached(VICTORY_LAP_PATH))
	_t.check("ending_stage.gd stays uncached at title", not ResourceLoader.has_cached(STAGE_PATH))
	_t.check("dig_scenery.gd stays uncached at World 1 title", not ResourceLoader.has_cached(DIG_SCENERY_PATH))
	_t.check("highdraft_scenery.gd stays uncached at World 1 title", not ResourceLoader.has_cached(HIGHDRAFT_SCENERY_PATH))
	_t.check("quiet_gun.gd stays uncached at World 1 title", not ResourceLoader.has_cached(QUIET_GUN_PATH))
	for path: String in FAR_FILES:
		_t.check("%s exists and stays unloaded at the title" % path.get_file(), ResourceLoader.exists(path) and not ResourceLoader.has_cached(path))

	# 3. Runtime lazy-load path: trigger ending prelude (all 3 pictures + quiet_gun) and the hole.
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(1)
	await process_frame
	game.screens.start_ending_prelude()
	var seq = game.screens.ending_sequence
	_t.check("start_ending_prelude lazily loads and activates EndingSequence",
		is_instance_valid(seq) and bool(seq.active))
	if is_instance_valid(seq):
		_t.check("ending prelude loads ending_sequence.gd", ResourceLoader.has_cached(ENDING_PATH))
		_t.check("ending prelude builds 3 pictures", seq.worlds.size() == 3, str(seq.worlds.size()))
		_t.check("ending prelude lazily loads ending_stage.gd", ResourceLoader.has_cached(STAGE_PATH))
		_t.check("ending prelude lazily loads quiet_gun.gd", ResourceLoader.has_cached(QUIET_GUN_PATH))
		_t.check("ending prelude creates quiet_gun for non-Cannon pilot", is_instance_valid(seq.quiet_gun))
		seq.advance(float(seq.WORLD_SECONDS) * 2.0 + 0.5)
		_t.eq("ending prelude reaches the World 3 picture", int(seq.world_index), 2)
		seq.cancel()
		seq.free()
		game.screens.ending_sequence = null

	# Trigger VictoryLap lazy load via flow's helper path.
	var lap_script: Script = load(VICTORY_LAP_PATH) as Script
	_t.check("victory_lap.gd exists and loads", lap_script != null)
	if lap_script != null:
		var lap: Node3D = lap_script.new()
		game.add_child(lap)
		var built: bool = lap.build(game.ctx)
		_t.check("VictoryLap.build() lazily builds the hole", built and lap.crater != null)
		lap.free()

	if ResourceLoader.has_cached(HIGHDRAFT_SCENERY_PATH):
		(load(HIGHDRAFT_SCENERY_PATH) as Script).call("reset_for_tests")
	game.free()
	await process_frame
	quit(_t.verdict())
