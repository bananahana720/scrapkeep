extends SceneTree

# W46-07 (transitions-audit T6, rulings cv and ct): Brindle's furnace smoke stands on the flume's east horizon where the
# launch aims, so the next stage is in view before you leave. In the game: enter the flume and read the column the
# Spillway park pass built (src/presentation/smoke_column.gd, placed by spillway_scenery.gd).
#   (a) it stands at the park file's approach.smoke, its foot on the ground nearest it, and the flume's exit gate
#       faces it (within AIM_DEG);
#   (b) it is one code-built surface (no primitive mesh, prim_census), casts no shadow, and is drawn about the eye
#       inside the chase camera's far plane: from the drop-in and from the starting deck its farthest point lands
#       inside the far plane, on the same ray from the eye as the real column;
#   (c) seen from the starting deck: on a GRID_M grid over the weir_deck row, an eye EYE_M above the ground sees
#       the column when it is drawn and a ray from the eye to the column's middle (sight_point) clears the ground,
#       sampled every SAMPLE_M; the share of eyes that see it is at least SIGHT_SHARE.
# Planted: the column hidden, the same measure falls under SIGHT_SHARE, so the measure can fail.
# Evidence limit: the ground the ray reads is the stage's height(); past the 1.6 km square that is the square's edge.

# PLANT --plant-sleep -> [the Warden starts asleep]
# PLANT --plant-wake -> [engagement thickens and speeds up the column]
# PLANT --plant-clear -> [the sky clears in six seconds]
# PLANT --plant-retry -> [retry restores a fresh sleeping column]
# PLANT --plant-palette -> [every park draws its world colours]

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkSites := preload("res://src/presentation/park_sites.gd")

const PARK := "res://src/world/park/park_flume.json"
const OVERLOOK := "weir_deck"
const SIGHT_SHARE := 0.85
const GRID_M := 2.5
const EYE_M := 2.0
const SAMPLE_M := 2.0
const AIM_DEG := 5.0
const FAR := 700.0

var t := T.new("smoke_column_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var smoke := Vector2(float(park["approach"]["smoke"][0]), float(park["approach"]["smoke"][1]))
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	var stage := -1
	for i in game.ctx.terrain.maps.size():
		var m = game.ctx.terrain.maps[i]
		if "park" in m and String(m.park.get("map", "")) == "park_flume":
			stage = i + 1
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	await process_frame
	await physics_frame
	var stage_root: Node3D = game.ctx.terrain.geometry_root(stage)
	var column = stage_root.get_node_or_null("SpillwayScenery/SmokeColumn")
	if not t.check("the flume's park pass builds the smoke column", column != null):
		quit(t.verdict())
		return
	var terrain = game.ctx.terrain
	var height := func(x: float, z: float) -> float: return terrain.height(x, z)

	# (a) where it stands and what aims at it.
	var home: Vector3 = column.home
	t.check("it stands at approach.smoke", Vector2(home.x, home.z).distance_to(smoke) < 0.01, str(home))
	var map := ParkMap.new(PARK)
	var exit: Dictionary = map.handover()["exit"]
	var aim := ParkMap.facing(float(exit["heading_deg"]))
	var gate: Vector2 = exit["at"]
	var to_smoke := Vector3(smoke.x - gate.x, 0.0, smoke.y - gate.y).normalized()
	var off_deg := rad_to_deg(aim.angle_to(to_smoke))
	t.check("the exit gate faces the smoke (launch aims at it)", off_deg <= AIM_DEG, "%.2f degrees off" % off_deg)

	# (b) what it is and how it is drawn.
	var view: MeshInstance3D = column.view
	t.check("one code-built surface, no primitive mesh", view.mesh is ArrayMesh and not view.mesh is PrimitiveMesh and view.mesh.get_surface_count() == 1)
	t.check("it casts no shadow", view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var drop_in := Vector3(map.spawn.x, height.call(map.spawn.x, map.spawn.y) + EYE_M, map.spawn.y)
	var row := _row(park, OVERLOOK)
	if row.is_empty():
		t.check("the Flume has a starting deck", false, OVERLOOK)
		quit(t.verdict())
		return
	var lookout := Vector3(float(row["at"][0]), 0.0, float(row["at"][1]))
	lookout.y = height.call(lookout.x, lookout.z) + EYE_M
	for eye: Vector3 in [drop_in, lookout]:
		var at: Transform3D = column.show_for(eye, FAR)
		var k: float = at.basis.get_scale().x
		var far_point: float = eye.distance_to(at.origin) + column.radius * k
		var on_ray: Vector3 = (at * (column.sight_point() - home)) - eye
		var true_ray: Vector3 = column.sight_point() - eye
		t.check("drawn inside the far plane from %s" % ("the drop-in" if eye == drop_in else OVERLOOK), k < 1.0 and far_point <= FAR + 0.01,
			"scale %.3f, farthest %.1f m, %.0f m away" % [k, far_point, eye.distance_to(home)])
		t.check("the drawn column keeps the real one's ray from %s" % ("the drop-in" if eye == drop_in else OVERLOOK),
			on_ray.normalized().dot(true_ray.normalized()) > 0.99999)

	# (c) the sight share from the overlook, then the planted hidden column.
	var eyes := _eyes(row, height)
	var seen := _share(column, eyes, height)
	print("[smoke] %s: %d eyes, share %.3f (base glow %.3f), threshold %.2f" % [OVERLOOK, eyes.size(), seen["share"], seen["glow"], SIGHT_SHARE])
	t.check("seen from %s with share >= %.2f" % [OVERLOOK, SIGHT_SHARE], seen["share"] >= SIGHT_SHARE, "%.3f" % seen["share"])
	column.hide()
	var hidden := _share(column, eyes, height)
	t.check("planted: the column hidden falls under the share", hidden["share"] < SIGHT_SHARE, "%.3f" % hidden["share"])
	column.show()
	t.eq("expected check count", t.checks + 1, 12)
	_fight(game, stage_root, stage)
	_parks(game)
	game.queue_free()
	await process_frame
	quit(t.verdict())


func _fight(game, stage_root: Node3D, stage: int) -> void:
	var column = stage_root.get_node_or_null("WardenSmoke")
	if not t.check("the tower has its own smoke", column != null):
		return
	var mat: ShaderMaterial = column.view.material_override
	var start: float = mat.get_shader_parameter("travel")
	game.events.warden_engaged.emit(stage if T.plant_active("--plant-sleep") else stage + 1)
	column.advance(1.0)
	var idle_speed: float = mat.get_shader_parameter("travel") - start
	t.check("the Warden starts asleep", column.view.visible and idle_speed > 0.0 and mat.get_shader_parameter("pressure") == 0.0)
	if not T.plant_active("--plant-wake"):
		game.events.warden_engaged.emit(stage)
	column.advance(1.5)
	var awake: float = mat.get_shader_parameter("travel")
	column.advance(1.0)
	t.check("engagement thickens and speeds up the column", mat.get_shader_parameter("pressure") > 0.9
		and mat.get_shader_parameter("travel") - awake > 2.0 * idle_speed)
	var fast: float = mat.get_shader_parameter("travel")
	var previous := MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = true
	column.advance(1.0)
	MotionPrefs.reduced_motion = previous
	t.check("reduced motion holds the plume nearly still", mat.get_shader_parameter("travel") - fast < idle_speed * 0.1)
	game.events.beacon_unsealed.emit(stage)
	column.advance(3.0)
	t.check("steam lifts away before it vanishes", column.view.visible and is_equal_approx(mat.get_shader_parameter("release"), 0.5))
	column.advance(3.0)
	if T.plant_active("--plant-clear"):
		column.view.show()
	t.check("the sky clears in six seconds", not column.view.visible)
	if not T.plant_active("--plant-retry"):
		game.flow.enter_stage(stage, Vector3.ZERO, true)
	column = game.ctx.terrain.geometry_root(stage).get_node("WardenSmoke")
	mat = column.view.material_override
	t.check("retry restores a fresh sleeping column", column.view.visible and mat.get_shader_parameter("pressure") == 0.0
		and mat.get_shader_parameter("travel") == 0.0 and mat.get_shader_parameter("release") == 0.0)


func _parks(game) -> void:
	var feet := ["ff891d", "ff891d", "ff651b", "ff651b", "739ebb", "739ebb"]
	var seen := []
	for stage in range(1, feet.size() + 1):
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		var column = game.ctx.terrain.geometry_root(stage).get_node_or_null("WardenSmoke")
		if column == null:
			continue
		var mat: ShaderMaterial = column.view.material_override
		if T.plant_active("--plant-palette") and stage == 3:
			mat.set_shader_parameter("foot", Color.BLACK)
		var foot: Color = mat.get_shader_parameter("foot")
		seen.append(foot.to_html(false))
		var top: Array = game.ctx.terrain.map_for(stage).park.landmark.sight_top
		t.check("park %d marks the Warden's landmark" % stage, Vector2(column.home.x, column.home.z) == Vector2(top[0], top[2])
			and column.view.visible and mat.get_shader_parameter("pressure") == 0.0)
	t.eq("every park draws its world colours", seen, feet)
	var column = game.ctx.terrain.geometry_root(6).get_node("WardenSmoke")
	var mat: ShaderMaterial = column.view.material_override
	var saved := FlashGuard.on
	FlashGuard.on = false
	column.advance(0.10 / 0.017)
	var peak: float = mat.get_shader_parameter("lightning")
	FlashGuard.on = true
	column.advance(0.0)
	FlashGuard.on = saved
	t.check("storm light respects reduced flashes", peak > 0.0 and mat.get_shader_parameter("lightning") < peak)
	for hz in [60, 90, 120]:
		game.flow.enter_stage(6, Vector3.ZERO, true)
		column = game.ctx.terrain.geometry_root(6).get_node("WardenSmoke")
		game.events.beacon_unsealed.emit(6)
		for frame in 6 * hz - 1:
			column.advance(1.0 / hz)
		var lifting: bool = column.view.visible
		column.advance(1.0 / hz)
		t.check("six-second release at %d Hz" % hz, lifting and not column.view.visible)


func _row(park: Dictionary, id: String) -> Dictionary:
	for r in park["park_rows"]:
		if r["id"] == id:
			return r
	return {}


# Eyes EYE_M over the ground on a GRID_M grid across the row's footprint (its length along its yaw, its width across).
func _eyes(row: Dictionary, height: Callable) -> Array:
	var f := ParkSites.frame(row)
	var out := []
	var half_l: float = f["half_length"]
	var half_w: float = f["half_width"]
	var run: Vector2 = f["run"]
	var side := Vector2(run.y, -run.x)
	var u := -half_l
	while u <= half_l + 0.01:
		var v := -half_w
		while v <= half_w + 0.01:
			var p: Vector2 = f["at"] + run * u + side * v
			out.append(Vector3(p.x, float(height.call(p.x, p.y)) + EYE_M, p.y))
			v += GRID_M
		u += GRID_M
	return out


# {share, glow}: the eyes that see the drawn column's middle over the ground, and (information) its glowing foot.
func _share(column, eyes: Array, height: Callable) -> Dictionary:
	var seen := 0
	var glow := 0
	for eye: Vector3 in eyes:
		if not column.is_visible_in_tree() or not column.view.is_visible_in_tree():
			continue
		var at: Transform3D = column.show_for(eye, FAR)
		if eye.distance_to(at.origin) + column.radius * at.basis.get_scale().x > FAR + 0.01:
			continue
		if _clear(eye, column.sight_point(), height):
			seen += 1
		if _clear(eye, column.home + Vector3.UP * 30.0, height):
			glow += 1
	return {"share": float(seen) / maxf(1.0, eyes.size()), "glow": float(glow) / maxf(1.0, eyes.size())}


func _clear(from: Vector3, to: Vector3, height: Callable) -> bool:
	var planar := Vector2(to.x - from.x, to.z - from.z).length()
	var d := SAMPLE_M
	while d < planar:
		var p := from.lerp(to, d / planar)
		if float(height.call(p.x, p.z)) > p.y:
			return false
		d += SAMPLE_M
	return true
