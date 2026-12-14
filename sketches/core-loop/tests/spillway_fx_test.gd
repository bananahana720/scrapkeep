# smoke: solo timeout=300s (enters the dam and the flume)
extends SceneTree

# The Spillway parks' anchored effects (spillway_fx.gd, Specs.places_for_park(); unit 14): on the dam the
# powerhouse steams and the dam's spray curtain stands at its gate leaves once the landmark is built;
# on the flume the weir gatehouse steams, the weir falls spray and the penstock tower vents. Every set
# names a real place in its park, the anchors go through WorldFx's ranking, and the run's seed reaches
# them: one bot seed gives the same look twice, another seed a different one.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const Grain := preload("res://src/presentation/world_fx/world_fx_grain.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")

# What each Spillway park stands, by set.
const WANT := {
	1: ["spill_powerhouse", "landmark_dam"],
	2: ["spill_powerhouse", "spill_falls", "landmark_penstock_tower"],
}
const LANDMARK_FRAMES := 600

var _t := T.new("spillway_fx_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_table()
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.ctx.run.run_seed_override = 31
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	var terrain = game.ctx.terrain
	var looks := {}
	var all_sets := Specs.all_sets()
	var dam_places := Specs.places_for_park("park_dam")
	var dam_offset := Vector3.ZERO
	for place in dam_places:
		if String(place.get("set", "")) == "landmark_dam":
			dam_offset = place["offset"]
			break
	for stage in WANT:
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		await physics_frame
		var stage_root: Node3D = terrain.geometry_root(stage)
		if stage == 1:
			_cross_pool(stage_root, terrain)
		var fx: Node3D = stage_root.get_node_or_null("SpillwayScenery/SpillwayFx")
		_t.check("stage %d hangs the Spillway's effects" % stage, fx != null)
		if fx == null:
			continue
		for k in LANDMARK_FRAMES:
			if not fx.is_processing():
				break
			await process_frame
		var sets: Array = fx.placed.map(func(a): return String(a.set_id))
		sets.sort()
		var want: Array = WANT[stage].duplicate()
		want.sort()
		_t.eq("stage %d stands its sets" % stage, sets, want)
		_t.eq("stage %d: the run's seed reaches the effects" % stage, Grain.run_seed, int(game.ctx.run.run_seed))
		for a: Node3D in fx.placed:
			_t.check("stage %d %s is in the tree and ranked by WorldFx" % [stage, a.name], a.is_inside_tree()
				and WorldFx.current != null and a.emitters.size() == all_sets[a.set_id].size())
			_t.check("stage %d %s stands inside the park" % [stage, a.name], terrain.map_for(stage).play_rect.grow(400.0).has_point(Vector2(a.global_position.x, a.global_position.z)),
				str(a.global_position))
			for p: GPUParticles3D in a.emitters:
				looks["%d/%s" % [stage, p.get_meta("world_fx")]] = p.seed
			if a.set_id == "landmark_dam":
				var lm: Node3D = a.get_parent()
				var gates: Array = ["gate_l", "gate_r"].map(func(n): return lm.get_node_or_null(n))
				if gates.all(func(n): return n != null):
					var mid: Vector3 = (gates[0].position + gates[1].position) * 0.5
					_t.check("the dam's curtain stands at its gate leaves", a.position.is_equal_approx(mid + dam_offset), "%s vs %s" % [a.position, mid])
		var steam: Array = fx.placed.filter(func(a): return a.set_id == "spill_powerhouse")
		if not steam.is_empty():
			var ground: float = terrain.height(steam[0].global_position.x, steam[0].global_position.z)
			_t.check("stage %d's steam stands on its roof, not under the ground" % stage, steam[0].global_position.y > ground,
				"steam %.1f, ground %.1f" % [steam[0].global_position.y, ground])
	_t.check("the parks' effects take their run's own particle seeds", looks.values().all(func(s): return s != 917))
	# A second run on the same bot seed looks the same; another seed looks different.
	var first := looks.duplicate()
	for seed in [32, 31]:
		game.ctx.run.run_seed_override = seed
		game.ctx.run.begin(game.ctx.run.class_def)
		game.flow.enter_stage(1, Vector3.ZERO, false)
		await physics_frame
		var fx: Node3D = terrain.geometry_root(1).get_node("SpillwayScenery/SpillwayFx")
		var same: bool = fx.placed.all(func(a): return a.emitters.all(func(p): return first.get("1/%s" % p.get_meta("world_fx")) == p.seed))
		if seed == 31:
			_t.check("the same seed gives the same look", same)
		else:
			_t.check("another seed gives another look", not same)
	game.queue_free()
	await physics_frame
	quit(_t.verdict())


func _cross_pool(stage_root: Node3D, terrain) -> void:
	var pool := stage_root.get_node_or_null("SurfaceWater")
	if not _t.check("the tailwater tracks the ball", pool != null):
		return
	var bar := stage_root.get_node("ParkRows/Park_tailwater_bar")
	var sheets := bar.find_children("*", "MeshInstance3D", true, false)
	if not _t.check("the water has draped shells", not sheets.is_empty()):
		return
	for hz: int in [60, 90, 120]:
		var label := "%d Hz " % hz
		var dt := 1.0 / hz
		pool.clear()
		var entry := Vector4.ZERO
		var last := Vector4.ZERO
		var ball := Vector3.ZERO
		for tick in hz:
			var z := 426.0 + 18.0 * tick * dt
			ball = Vector3(-20.0, terrain.height(-20.0, z) + 1.0, z)
			pool.track(ball, dt, false)
			last = sheets[0].get_instance_shader_parameter("splash_ring")
			if last.w > 0.0 and entry.w == 0.0:
				entry = last
		_t.check(label + "a single entry ring expands from the bank",
				entry.w > 0.0 and entry.y == last.y and last.z > entry.z + 3.0 and last.w < entry.w, str(last))
		_t.check(label + "all shells carry the travelling wake and keep their shadow off", sheets.all(func(sheet):
			var force: Vector4 = sheet.get_instance_shader_parameter("wake_force")
			var path: Vector4 = sheet.get_instance_shader_parameter("wake_path")
			return force.x > 8.0 and force.y > 0.8 and is_equal_approx(path.y, ball.z) and path.w > 0.99 \
					and sheet.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF))
		for tick in hz:
			pool.track(ball, dt, false)
		_t.check(label + "a stopped ball lets the ripples settle",
				sheets[0].get_instance_shader_parameter("wake_force").y == 0.0
				and sheets[0].get_instance_shader_parameter("splash_ring").w == 0.0)
		pool.track(ball + Vector3.BACK * 18.0 * dt, dt, true)
		var calm: Vector4 = sheets[0].get_instance_shader_parameter("wake_force")
		_t.check(label + "reduced motion damps the wake", calm.y > 0.0 and calm.y < 0.5)
		_t.check(label + "a hop clears the shallows", is_nan(pool.track(ball + Vector3.UP * 4.0, dt, false)))
		var deck := Vector3(-8.0, terrain.height(-8.0, 471.0) + 1.0, 471.0)
		_t.check(label + "the steel ramp above the wash stays dry", is_nan(pool.track(deck, dt, false)))
		_t.check(label + "warping leaves no stripe between the two points", sheets.all(func(sheet):
			return sheet.get_instance_shader_parameter("wake_force") == Vector4.ZERO))
		pool.track(ball, dt, false)
		for step in 160:
			ball.z -= 0.125
			ball.y = terrain.height(ball.x, ball.z) + 1.0
			if is_nan(pool.track(ball, dt, false)):
				break
		_t.check(label + "an eddy at the outward edge cannot retrigger the splash",
				ball.z > 425.0 and is_nan(pool.track(ball + Vector3.BACK * 0.25, dt, false)))
	pool.clear()
	var fx := WorldFx.current
	fx.steer_wake(Vector3(-20, -3, 444), -4.0, Vector3.BACK * 18.0, true)
	_t.check("the draped sheet supplies its own ring while spray rises off it",
			fx.wake.any(func(p): return p.emitting and p.get_meta("world_fx") == "spill_wake_spray")
			and not fx.wake.any(func(p): return p.emitting and p.get_meta("world_fx") == "spill_wake_foam")
			and not fx.has_node("Word_SPLOSH"))
	fx.steer_wake(Vector3(-20, -3, 444), NAN, Vector3.ZERO)


func _table() -> void:
	var all_sets := Specs.all_sets()
	for place in Specs.spill_places():
		_t.check("place row %s names an anchor set" % place["set"], all_sets.has(place["set"])
			and all_sets[place["set"]].all(func(id): return Specs.SPECS[id]["attach"] == "anchor"))
	for name in ["park_dam", "park_flume"]:
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % name))
		var ids := {}
		for row in park["park_rows"]:
			ids[row["id"]] = true
		var named := 0
		for place in Specs.places_for_park(name):
			for id in place.get("rows", []):
				named += int(ids.has(id))
		_t.check("%s carries at least one place row" % name, named >= 1, str(named))
