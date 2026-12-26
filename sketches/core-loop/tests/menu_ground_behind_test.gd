extends SceneTree

# MENU-READY (measured 2026-10-18 on main f9f58944, exported build, cloud headless): the main menu
# showed about 6 s after launch, 2 s of it stage 1's park ground and 0.5 s its set dressing, both
# built synchronously in setup. A played game now builds that ground on worker threads behind the
# menu, parks the title ball once it is built, and dresses the stage from a worker's plan.
#
# Checked with ground_behind_menu on: the menu shows before stage 1's ground is built; once built,
# the ball sits on its spawn point and the dressing came from a worker and equals a fresh plan.
# A run started before the ground is built enters stage 1 on it, its ball where it would start
# on ground built in setup.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const EventFamilies := preload("res://src/world/events/families.gd")
const Intent := preload("res://src/movement/intent.gd")
const LitterKits := preload("res://src/presentation/litter_kits.gd")

const WAIT_TICKS_MAX := 1200

var _t := T.new("menu_ground_behind_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = _game()
	var terrain = game.ctx.terrain
	_t.check("the menu shows before stage 1's ground is built", game.flow.state_name() == "title" and not terrain.is_ready(1), game.flow.state_name())
	var dressing = game.presentation.set_dressing
	var waited := 0
	# The dressing goes up a batch or two a frame, so it is compared once the last one stands.
	while not (terrain.is_ready(1) and dressing.is_built() and dressing.get_child_count() > 0) and waited < WAIT_TICKS_MAX:
		await process_frame
		waited += 1
	_t.check("stage 1's ground and dressing are built behind the menu", terrain.is_ready(1) and dressing.is_built() and dressing.get_child_count() > 0, "%d frames" % waited)
	_t.check("the title ball sits on stage 1's spawn point", game.player.body().global_position.is_equal_approx(terrain.spawn_point(1)), str(game.player.body().global_position))
	_check_dressing(game)
	game.flow.press_start()
	var park: Node = terrain.geometry_root(1)
	while waited < WAIT_TICKS_MAX and (not game.world.contraptions.has(1) or park.has_node("SpillwayScenery/ParkBuild")):
		await process_frame
		waited += 1
	_t.check("the pilot menu can finish preparing the Spillway machinery", game.world.contraptions.has(1) and not game.world.contraptions[1].unbuilt(), str(waited))
	_t.check("Spillway scenery is already standing before the first pilot launches", park.has_node("SpillwayScenery") and not park.has_node("SpillwayScenery/ParkBuild"))
	EventFamilies.Natural.settle_plans()
	var prep := EventFamilies.prepare(terrain, 1)
	_t.check("the park has a plan for its hazards", prep.get("status", "") == "ready" and prep.get("key", 0) == park.get_instance_id(), str(prep))
	_t.check("construction leaves the pilot decision in place", game.flow.state_name() == "class_select" and game.world.events == null)
	game.free()

	# The same start with stage 1 built in setup, for where its ball should start.
	var want := await _start(false)
	var got := await _start(true)
	_t.check("a run started before the ground is built enters stage 1 on it, rows placed", got.stage == 1 and got.ready and got.rows, str(got))
	_t.check("its ball starts where a run on ground built in setup starts", got.ball.is_equal_approx(want.ball), "%s, want %s" % [got.ball, want.ball])
	await physics_frame
	quit(_t.verdict())


func _start(behind: bool) -> Dictionary:
	var game = _game(behind)
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	var rows = game.ctx.terrain.park_rows(1)
	var out := {"stage": game.flow.stage(), "ready": game.ctx.terrain.is_ready(1), "rows": rows != null and rows.is_ready(), "ball": game.player.body().global_position}
	game.free()
	return out


func _game(behind := true):
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = behind
	root.add_child(game)
	return game


func _check_dressing(game) -> void:
	var dressing = game.presentation.set_dressing
	_t.check("the dressing was built from a worker's plan", dressing.built_from_worker == true)
	var terrain = game.ctx.terrain
	var map = terrain.map_for(1)
	var stage: Dictionary = game.ctx.stages.of(1)
	# A park is dressed with its world's litter.
	var world_id: int = int(stage.get("world", 1)) if map.get("park") is Dictionary else 0
	var fresh: Dictionary = dressing.plan(dressing.map_rows(map), dressing.keepouts(map, 1), terrain.ground_callable(1),
		String(stage.map).hash(), dressing._flags(String(stage.map)), [], world_id)
	var want := _wanted(fresh)
	var built := {}
	var mismatches := PackedStringArray()
	for batch in dressing.batches:
		var label := String(batch.name)
		built[label] = true
		if want.get(label) == null or batch.get_meta("instance_buffer") != want[label]:
			mismatches.append(label)
	_t.check("the dressing's instance buffers equal a fresh plan", not dressing.batches.is_empty() and mismatches.is_empty(), ", ".join(mismatches))
	# A batch built a second time gets a name of its own from the scene tree, and shows in the count.
	var missing: Array = want.keys().filter(func(label: String) -> bool: return not built.has(label))
	_t.check("every planned batch is built, and only once", missing.is_empty() and dressing.batches.size() == want.size(),
		"%d built, %d planned, missing %s" % [dressing.batches.size(), want.size(), missing.slice(0, 5)])
	_t.check("the plan holds litter batches", want.keys().any(func(label: String) -> bool: return label.begins_with("Litter_")), str(want.size()))


# The batches a plan asks for, by node name: {name: instance buffer}. Litter stands once per level of detail.
func _wanted(plan: Dictionary) -> Dictionary:
	var want := {}
	# Loose rocks lie only where a park has no litter of its own.
	if plan.has("rock") and not plan.has("world_litter"):
		want["BrokenRock"] = plan["rock"]
	for row in [["DustMotes", "dust"], ["SandStreaks", "streaks"]]:
		if plan.has(row[1]):
			want[row[0]] = plan[row[1]]
	for kit in plan.get("clutter", {}):
		want["Clutter_" + kit] = plan.clutter[kit]
	for cell: String in plan.get("world_litter", {}):
		var entry: Dictionary = plan.world_litter[cell]
		for lod in (3 if LitterKits.has_lods(String(entry["id"])) else 1):
			if not entry["buf"].is_empty():
				# A cell key holds an "@", which no node name can.
				want[("Litter_" + cell + LitterKits.lod_suffix(lod)).validate_node_name()] = entry["buf"]
	return want
