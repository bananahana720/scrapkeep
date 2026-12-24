extends SceneTree

# Follow the road from each drop until the landmark top is visible along a whole stretch.
# Check the actual Warden smoke from there, independently of the Flume's next-park marker.
# Height rays sample ground, not the cave roofs. The drawn smoke meter checks sky occlusion.

# PLANT --plant-sleep -> [the Warden starts asleep]
# PLANT --plant-wake -> [engagement thickens and speeds up the column]
# PLANT --plant-clear -> [the sky clears in six seconds]
# PLANT --plant-retry -> [retry restores a fresh sleeping column]
# PLANT --plant-palette -> [every open park draws its world colours]
# PLANT --plant-flare -> [the Dam's flare pipe stands on its landmark]
# PLANT --plant-stands -> [60 Hz: the pipe is out of the river a second before the water can take a ball]
# PLANT --plant-roof -> [park_sinkhole lies under a roof and has no Warden smoke]

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const CaveVault := preload("res://src/presentation/cave_vault.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkSites := preload("res://src/presentation/park_sites.gd")
const Column := preload("res://src/presentation/smoke_column.gd")
const ShiftVariants := preload("res://src/core/shift_variants.gd")
const DamRide := preload("res://src/world/park/dam_ride.gd")

const PARK := "res://src/world/park/park_flume.json"
const ROAD_M := 20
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
	var row := _first_deck(park)
	if row.is_empty():
		t.check("the Flume has a starting deck", false, park.map)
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
		t.check("drawn inside the far plane from %s" % ("the drop-in" if eye == drop_in else row.id), k < 1.0 and far_point <= FAR + 0.01,
			"scale %.3f, farthest %.1f m, %.0f m away" % [k, far_point, eye.distance_to(home)])
		t.check("the drawn column keeps the real one's ray from %s" % ("the drop-in" if eye == drop_in else row.id),
			on_ray.normalized().dot(true_ray.normalized()) > 0.99999)

	# (c) the sight share from the overlook, then the planted hidden column.
	var eyes := _eyes(row, height)
	var seen := _share(column, eyes, height)
	print("[smoke] %s: %d eyes, share %.3f (base glow %.3f), threshold %.2f" % [row.id, eyes.size(), seen["share"], seen["glow"], SIGHT_SHARE])
	t.check("seen from %s with share >= %.2f" % [row.id, SIGHT_SHARE], seen["share"] >= SIGHT_SHARE, "%.3f" % seen["share"])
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
	# The Pit smokes from its boiler house, so nothing burns on the headframe.
	# The Sinkhole lies under a roof and has none.
	# The Dam's burns only in the flare's own flame.
	var feet := ["1c1614", "ff891d", "6d6a6b", "739ebb", "739ebb"]
	var seen := []
	var necks := []
	var roofed := 0
	for stage in range(1, game.ctx.terrain.maps.size() + 1):
		var map = game.ctx.terrain.map_for(stage)
		if not "park" in map or not map.park.get("landmark", {}).has("warden"):
			continue
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		var column = game.ctx.terrain.geometry_root(stage).get_node_or_null("WardenSmoke")
		if CaveVault.PARKS.has(map.park.map):
			roofed += 1
			if T.plant_active("--plant-roof"):
				column = game
			t.check("%s lies under a roof and has no Warden smoke" % map.park.map, column == null)
			continue
		if not t.check("%s has Warden smoke" % map.park.map, column != null):
			continue
		var mat: ShaderMaterial = column.view.material_override
		if T.plant_active("--plant-palette") and stage == 3:
			mat.set_shader_parameter("foot", Color.BLACK)
		var foot: Color = mat.get_shader_parameter("foot")
		seen.append(foot.to_html(false))
		necks.append(mat.get_shader_parameter("neck"))
		var top: Array = map.park.landmark.sight_top
		if map.park.landmark.has("smoke"):
			_from_chimney(map, column)
			continue
		_road_view(map, column, game.ctx.terrain.height)
		t.check("park %d marks the Warden's landmark" % stage, Vector2(column.home.x, column.home.z) == Vector2(top[0], top[2])
			and column.view.visible and mat.get_shader_parameter("pressure") == 0.0)
	t.eq("every open park draws its world colours", seen, feet)
	t.eq("only the Dam's flare and the thin spire narrow the foot", necks, [1.6, 14.0, 14.0, 14.0, 3.5])
	t.eq("one park lies under a roof", roofed, 1)
	var column = game.ctx.terrain.geometry_root(6).get_node("WardenSmoke")
	var mat: ShaderMaterial = column.view.material_override
	_on_the_tip(game, column, mat)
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
	_flare(game)


# A flame needs something that burns: a pipe that stands on the Dam, with the smoke coming off the flame.
func _flare(game) -> void:
	game.flow.enter_stage(1, Vector3.ZERO, true)
	var column = game.ctx.terrain.geometry_root(1).get_node("WardenSmoke")
	var flare = column.flare
	if not t.check("the Dam's smoke has a flare", flare != null):
		return
	if T.plant_active("--plant-flare"):
		flare.position.y += 4.0
	var foot: Vector3 = flare.global_position
	var top := -INF
	for part: MeshInstance3D in game.ctx.terrain.park_rows(1).landmark.find_children("landmark_dam*", "MeshInstance3D", true, false):
		for v: Vector3 in part.mesh.get_faces():
			var at := part.global_transform * v
			if Vector2(at.x - foot.x, at.z - foot.z).length() < 3.5:
				top = maxf(top, at.y)
	t.check("the Dam's flare pipe stands on its landmark", foot.y <= top and foot.y > top - 2.0, "foot %.1f, iron up to %.1f" % [foot.y, top])
	var mat: ShaderMaterial = column.view.material_override
	var smoke: Vector3 = column.home + mat.get_shader_parameter("tip") - foot
	t.check("its smoke comes off the flame", smoke.y > flare.tall and smoke.y < flare.tall + flare.FLAME_M
		and Vector2(smoke.x, smoke.z).length() < flare.FLAME_M * 0.3, str(smoke))
	var fire: ShaderMaterial = flare.flame.material_override
	column.advance(1.0)
	var climbed: float = fire.get_shader_parameter("burn")
	var previous := MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = true
	column.advance(1.0)
	MotionPrefs.reduced_motion = previous
	t.check("the flame climbs, and stands still in reduced motion", climbed > 0.0 and fire.get_shader_parameter("burn") == climbed)
	var asleep: float = fire.get_shader_parameter("tall")
	game.events.warden_engaged.emit(1)
	column.advance(1.5)
	t.check("the flame grows when the Warden wakes", fire.get_shader_parameter("tall") > asleep * 1.25)
	game.events.beacon_unsealed.emit(1)
	column.advance(1.5)
	t.check("the flame is out before the smoke has gone", not flare.flame.visible and column.view.visible and flare.visible)
	game.flow.enter_stage(1, Vector3.ZERO, true)
	t.check("a retry lights it again", flare.flame.visible and fire.get_shader_parameter("tall") == asleep and flare.mast.rotation == Vector3.ZERO)
	_way_out(game, column, flare)


# The river out of the Dam leads right over the flare pipe. The pipe has to be down a second before the water moves at all,
# so also a ball that waits up on the crest finds the way free.
func _way_out(game, column, flare) -> void:
	var exit: Dictionary = game.ctx.terrain.map_for(1).park.exit
	var ride := DamRide.new(exit, game.ctx.tuning.f("cruise"), null, game.ctx.terrain.entry_heading(2))
	var foot: Vector3 = flare.global_position
	var lowest := _river_floor(game, ride, foot.z - ride.foot.z) + ride.foot.y
	t.check("standing, the pipe is in the river's way", flare.span().y > lowest and absf(foot.x - ride.foot.x) < ride.width * 0.5,
		"pipe up to %.1f, river from %.1f" % [flare.span().y, lowest])
	var said := []
	flare.tips.connect(func(at: Vector3): said.append(["tips", at.y > foot.y]))
	flare.rests.connect(func(at: Vector3): said.append(["rests", at.y < foot.y - 10.0]))
	for hz in [60, 90, 120]:
		game.flow.enter_stage(1, Vector3.ZERO, true)
		game.events.beacon_unsealed.emit(1)
		for tick in floori((DamRide.STILL - 1.0) * hz):
			column.advance(1.0 / hz)
		var worst := -INF
		for tick in 5 * hz:
			if T.plant_active("--plant-stands"):
				flare.mast.rotation = Vector3.ZERO
			if tick % (hz / 10) == 0:
				worst = maxf(worst, flare.span().y)
			column.advance(1.0 / hz)
		t.check("%d Hz: the pipe is out of the river a second before the water can take a ball" % hz, worst < lowest,
			"pipe up to %.1f, river from %.1f" % [worst, lowest])
		t.check("%d Hz: it hangs still on the hoist house" % hz, is_equal_approx(flare.mast.rotation.x, flare.HANG) and flare.span().x > foot.y - flare.tall)
	var moved := [["tips", true], ["rests", true]]
	t.eq("each fall tells its beginning at the foot and its end at the hanging mouth, once", said, moved + moved + moved)
	said.clear()
	var hangs: Transform3D = flare.mast.transform
	var previous := MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = true
	game.flow.enter_stage(1, Vector3.ZERO, true)
	game.events.beacon_unsealed.emit(1)
	column.advance(1.0 / Engine.physics_ticks_per_second)
	MotionPrefs.reduced_motion = previous
	t.check("reduced motion: it is down at once", flare.mast.transform.is_equal_approx(hangs) and not flare.flame.visible)
	game.flow.enter_stage(1, Vector3.ZERO, true)
	game.ctx.given.take(game.flow.WARDEN_BEATEN, {"beacon_hidden": false})
	Column.enter_stage(game.ctx, 1)
	t.check("a Dam already won has its pipe down and its sky clear", flare.mast.transform.is_equal_approx(hangs)
		and not flare.flame.visible and not column.view.visible)
	t.eq("a pipe that is down at once tells nothing", said, [])
	_at_night(game, column)
	t.check("nothing of the pipe is solid", flare.find_children("*", "CollisionObject3D", true, false).is_empty())
	game.flow.enter_stage(1, Vector3.ZERO, true)


# At night the smoke is a dark shape. Only its foot, right over the flame, is warm.
func _at_night(game, column) -> void:
	var mat: ShaderMaterial = column.view.material_override
	game.flow.enter_stage(1, Vector3.ZERO, true)
	var day: Color = mat.get_shader_parameter("light_side")
	game.run.extra[ShiftVariants.RUN_KEY] = [ShiftVariants.DAM_NIGHT_SHIFT]
	game.flow.enter_stage(1, Vector3.ZERO, true)
	var above: Color = mat.get_shader_parameter("light_side")
	var foot: Color = mat.get_shader_parameter("foot")
	t.check("at night the smoke is dark and only its foot is lit", game.flow.stage_look_id() == ShiftVariants.NIGHT_LOOK_ID
		and above.get_luminance() < day.get_luminance() * 0.5 and foot.get_luminance() > above.get_luminance() * 3.0, str([day, above, foot]))
	game.run.extra.erase(ShiftVariants.RUN_KEY)


# The lowest a ball's underside comes over the pipe, from the ride's own force, whatever speed it starts with.
func _river_floor(game, ride, along: float) -> float:
	var gravity: float = game.ctx.tuning.f("gravity")
	var low := INF
	var hz := Engine.physics_ticks_per_second
	for start_z: float in [-20.0, 0.0, 26.0]:
		for speed: float in [0.0, 14.0, 34.0, 45.0]:
			var p := Vector3(0.0, 1.0, start_z)
			var v := Vector3(0.0, 0.0, speed)
			for tick in hz * 12:
				v += (ride.current(p, v, gravity) + Vector3.DOWN * gravity) / hz
				p += v / hz
				if p.y < 1.0:
					p.y = 1.0
					v.y = maxf(v.y, 0.0)
				if absf(p.z - along) < 20.0:
					low = minf(low, p.y - 1.0)
				if p.z > ride.run:
					break
	return low


# The spire is a few metres thin up there: smoke that starts wider or higher hangs free in the air.
# Smoke comes out of the stone tip, not the iron lightning rod mounted above it.
func _on_the_tip(game, column, mat: ShaderMaterial) -> void:
	var stone_top := Vector3(0.0, -INF, 0.0)
	var iron_top := Vector3(0.0, -INF, 0.0)
	for part: MeshInstance3D in game.ctx.terrain.park_rows(6).landmark.find_children("landmark_spire_*", "MeshInstance3D", true, false):
		for surf in part.mesh.get_surface_count():
			var smat := part.mesh.surface_get_material(surf)
			if smat == null:
				continue
			var verts: PackedVector3Array = part.mesh.surface_get_arrays(surf)[Mesh.ARRAY_VERTEX]
			for point in verts:
				var at := part.global_transform * point
				if smat.resource_name == "elastomer" and at.y > stone_top.y:
					stone_top = at
				elif smat.resource_name == "steel" and at.y > iron_top.y:
					iron_top = at
	var from: Vector3 = column.home + mat.get_shader_parameter("tip")
	if T.plant_active("--plant-tip"):
		from = column.home + Vector3.UP * 16.0
	var wide: float = float(mat.get_shader_parameter("neck")) * float(mat.get_shader_parameter("width"))
	print("[smoke] stone_top=%s iron_top=%s smoke_from=%s" % [stone_top, iron_top, from])
	t.check("the Crown's smoke starts at the tip of its spire", from.distance_to(stone_top) < 4.0 and from.y < stone_top.y and wide < 4.0,
		"%.1f m from the tip, %.1f m wide" % [from.distance_to(stone_top), wide])


# The landmark itself is the mark here: from every point of the main line its whole width stays clear of the smoke.
func _from_chimney(map, column) -> void:
	var mark: Dictionary = map.park.landmark
	var at: Array = mark.smoke.at
	t.check("%s smokes from its chimney" % map.park.map, column.home == Vector3(at[0], at[1], at[2]) and column.view.visible)
	var tower := Vector2(mark.at[0], mark.at[1])
	var wide: float = maxf(mark.size[0], mark.size[2]) * 0.5
	var near := INF
	for row in map.park.park_rows:
		var eye := Vector2(row.at[0], row.at[1])
		if String(row.id).begins_with("fall_hill_") and eye.y < tower.y - 60.0:
			for part in 21:
				var h := part / 20.0
				var puff: Vector3 = column.sight_point(h)
				var thick: float = (14.0 + 51.0 * sqrt(h)) * float(mark.smoke.width) * 1.7
				var way := eye.direction_to(tower)
				var off := Vector2(puff.x, puff.z) - eye
				if off.dot(way) > 0.0:
					near = minf(near, absf(off.cross(way)) * eye.distance_to(tower) / off.dot(way) - thick)
	t.check("%s smoke never crosses the landmark from the main line" % map.park.map, near > wide and near < INF, "%.1f m of clear air, needs %.1f" % [near, wide])


func _road_view(map, column, height: Callable) -> void:
	var eyes := _first_view(map, height)
	var label: String = map.park.map
	if not t.check("%s has a road with a clear view of the landmark top" % label, not eyes.is_empty()):
		return
	var share: float = _share(column, eyes, height).share
	print("[smoke] %s first view %s: %d eyes, share %.3f" % [label, eyes[0], eyes.size(), share])
	t.check("%s Warden smoke visible from the road" % label, share >= SIGHT_SHARE, str(share))
	column.hide()
	t.check("%s hidden smoke fails the same view" % label, _share(column, eyes, height).share < SIGHT_SHARE)
	column.show()


func _first_view(map, height: Callable) -> Array:
	var points := {}
	for row in map.park.park_rows:
		points[row.id] = Vector2(row.at[0], row.at[1])
	for route in map.park.routes:
		if route.from != "drop_in":
			continue
		var start: Vector2 = map.spawn
		var eyes := []
		for id in route.via:
			if not points.has(id):
				break
			var dest: Vector2 = points[id]
			var run := start.direction_to(dest)
			var side := Vector2(run.y, -run.x)
			for metre in range(1, floori(start.distance_to(dest)) + 1):
				var p := start + run * metre
				var eye := Vector3(p.x, float(height.call(p.x, p.y)) + EYE_M, p.y)
				if not _clear(eye, map.landmark, height):
					eyes.clear()
					continue
				for offset in [-1, 0, 1]:
					var at := p + side * float(offset)
					eyes.append(Vector3(at.x, float(height.call(at.x, at.y)) + EYE_M, at.y))
				if eyes.size() >= 3 * (ROAD_M + 1):
					return eyes
			start = dest
	return []


func _first_deck(park: Dictionary) -> Dictionary:
	for route in park.routes:
		if route.from == "drop_in" and not route.via.is_empty():
			for row in park.park_rows:
				if row.id == route.via[0]:
					return row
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
