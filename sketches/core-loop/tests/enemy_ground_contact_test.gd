# smoke: solo fixed-fps=120
extends SceneTree
# guards: src/presentation/machine_body.gd _rock_lift _outline _ground_below stock _deepest settle

# A crew stands on the ground, never in it (Andrew, 13 Nov 2026: "the enemies are clipping into
# the terrain"). Each walking crew is set on a slope of a real park and on the flat; its drawn
# model's lowest points are compared with the terrain under them while it stands and turns. The
# model may not sink more than SINK_MAX into the ground nor float more than FLOAT_MAX above it.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const Counter := preload("res://src/combat/counter.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const T := preload("res://tests/support/t.gd")
const Shares := preload("res://tests/support/shares.gd")
# One run of all of it takes ten minutes. The names of the files, and what each of them looks at.
const SHARES := {
	"enemy_ground_contact_test": ["stands"],
	"enemy_ground_rammed_flat_test": ["rammed 0"],
	"enemy_ground_rammed_12_test": ["rammed 12"],
	"enemy_ground_rammed_24_test": ["rammed 24"],
	"enemy_ground_turns_test": ["turns 60", "turns 90"],
	"enemy_ground_blow_test": ["turns 120", "blow"],
}
const TILTS: Array[int] = [0, 12, 24]
const RATES: Array[int] = [60, 90, 120]

const KINDS := ["hooker", "swatter", "mag_trapper", "netcaster", "bola_thrower", "catch_trap", "jolt_layer", "plated_brute", "deflector", "gyro_jammer"]
const SINK_MAX := 0.12
const FLOAT_MAX := 0.25
const LIFT_MAX := 0.1
const FOOTPRINT := 1.5
# Its frame is this long, and it rocks on its far edge.
const LONG := {"hooker": 1.8}
# Machines with a drawn body of their own. It is laid on the slope once, not by the walk and by itself.
const LIE_ON_SLOPES := ["hooker", "mag_trapper", "ramp_flipper", "drill_crew", "burrower", "lamp_swarm", "prop_crew", "lobber", "foreman"]
const SLOPE_OFF_MAX := 1.0
const SLOPE_MIN := 14.0
const SLOPE_MAX := 26.0
# The parks land machines on ground up to about 34 degrees.
const STEEP_MIN := 28.0
const STEEP_MAX := 32.0
const STEEP_GRID_M := 3
const AROUND: Array[Vector2] = [Vector2.ZERO, Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5)]
# What a player touches and what they see match within this.
const RAMMED_SINK_MAX := 0.4
# A machine that spins fast on a long arm is lifted fast, but it never jumps. In one step of 1/90 s:
const LIFT_STEP_MAX := 0.6
# Round stones that stand this high out of the plate, one in each machine's way and one half under it.
const STONE_UP_M := 1.3
const STONE_RADIUS_M := 2.0
const STONES_AT_M: Array[float] = [1.4, 5.0]
# A machine that is rammed so high over the plate lands while it is bowled over, or stands again long before it lands.
const FALLS_M: Array[float] = [8.0, 30.0]
# In the air there is nothing to roll over, so it stays about where its body is.
const FALL_LIFT_MAX := 1.1
const RAMMED_FROM := 12
const PLATE_UP_M := 60.0
const PLATE_GAP_M := 20.0
const PLATE_MARGIN_M := 60.0
# Over the middle of the plate: machines far from the ball know only the ground of the park.
const BALL_OVER_M := 14.0
const NEAR_BALL_M := 45.0
# The game sets no machine down lower than this. One whose middle starts at the ground can fall through it.
const SET_DOWN_M := 1.0

var _game
var _t := T.new(Shares.suite(self))
var _last_stand := {"measured": 0, "freed": false, "knocked": false}
var report := false
var _points_of := {}


func _initialize() -> void:
	report = "--report" in OS.get_cmdline_user_args()
	_run.call_deferred()


func _run() -> void:
	var file := Shares.suite(self)
	var mine: Array = SHARES[file]
	if file == "enemy_ground_contact_test":
		Shares.check_whole(_t, SHARES, ["stands", "blow"] + RATES.map(func(hz: int) -> String: return "turns %d" % hz)
			+ TILTS.map(func(tilt: int) -> String: return "rammed %d" % tilt))
	await _boot()
	EnemyMotion.headless_idle = true
	# The drawn bodies move as they do in the game: the ball rolls into the hooker on the flat and tips it.
	EnemyClips.headless = true
	var terrain = _game.ctx.terrain
	var ball: Vector3 = _game.player.ball_position()
	var slope := _find(terrain, ball, SLOPE_MIN, SLOPE_MAX)
	var flat := _find(terrain, ball, 0.0, 6.0)
	var steep := _find_steep(terrain, ball)
	_t.check("the park has a slope, a steep slope and a flat to stand on", slope != Vector3.INF and steep != Vector3.INF and flat != Vector3.INF, "%s %s %s" % [slope, steep, flat])
	if slope == Vector3.INF or steep == Vector3.INF or flat == Vector3.INF:
		quit(_t.verdict())
		return
	if "stands" in mine:
		await _all_stand(slope, steep, flat)
	for tilt in TILTS:
		if "rammed %d" % tilt in mine:
			await _all_rammed(float(tilt), ball)
	_game.player.reset_to(ball)
	for hz in RATES:
		if "turns %d" % hz in mine:
			for kind: String in Counter.TURNS_WHOLE:
				await _turns_as_one(kind, flat, hz)
	EnemyMotion.headless_idle = false
	EnemyClips.headless = false
	if "blow" in mine:
		for kind: String in Footprint.PARTS:
			if Footprint.has_loose_parts(kind):
				var got := await _blow_uphill(kind, slope)
				_t.check(kind + " keeps its wheels on the slope through a blow", got["phases"] > 1 and got["lift"] <= LIFT_MAX,
					"%d phases of the blow, lifted %.2f m" % [got["phases"], got["lift"]])
	quit(_t.verdict())


func _all_stand(slope: Vector3, steep: Vector3, flat: Vector3) -> void:
	var terrain = _game.ctx.terrain
	for kind in KINDS:
		for place in [["slope", slope], ["flat", flat]]:
			var got := await _stand(kind, place[1])
			var measured := int(_last_stand["measured"])
			var freed := bool(_last_stand["freed"])
			var hit := bool(_last_stand["knocked"])
			var line := "%s on the %s (%s): sinks %.2f m, floats %.2f m, measured %d frames%s%s" % [
				kind, place[0], place[1], got.x, got.y, measured, ", knocked" if hit else "", ", freed early" if freed else ""]
			if report:
				print("REPORT ", line)
			var ok: bool = not freed and measured > 0 and not hit and got.x <= SINK_MAX and got.y <= FLOAT_MAX
			_t.check(kind + " stands on the " + place[0], ok, line)
	for kind: String in LIE_ON_SLOPES:
		for place in [["slope", slope], ["steep slope", steep]]:
			var at: Vector3 = place[1]
			var off := await _off_the_slope(kind, at)
			_t.check("%s lies along the %s" % [kind, place[0]], off <= SLOPE_OFF_MAX, "%.1f degrees off a slope of %.1f" % [off, _slope_at(terrain, at.x, at.z)])


func _all_rammed(tilt: float, ball: Vector3) -> void:
	var ticks := Engine.physics_ticks_per_second
	var plate := _plate(ball + Vector3.UP * PLATE_UP_M, tilt)
	_game.player.reset_to(plate.position + Vector3.UP * BALL_OVER_M)
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for kind: String in ["hooker", "mag_trapper"]:
			var stones := _stones(plate)
			var over := await _rammed(kind, plate, float(EventKinds.impact("ram")["knock"]) * 2.0, hz, true)
			stones.free()
			_t.check("%s rides over stones when it is rammed on %.0f degrees, %d Hz" % [kind, tilt, hz],
				over.tipped > 20.0 and over.step <= LIFT_STEP_MAX, "tipped %.0f degrees; lifted %.2f m in one step" % [over.tipped, over.step])
			for from_m: float in FALLS_M:
				var fell := await _rammed(kind, plate, float(EventKinds.impact("ram")["knock"]), hz, false, from_m)
				_t.check("%s falls %.0f m with its body and lands on the ground, not in it, %.0f degrees, %d Hz" % [kind, from_m, tilt, hz],
					fell.tipped > 20.0 and fell.landed == RAMMED_FROM and fell.sink <= RAMMED_SINK_MAX and fell.lift <= FALL_LIFT_MAX,
					"tipped %.0f degrees, sinks %.2f m, lifted %.2f m, %d landed" % [fell.tipped, fell.sink, fell.lift, fell.landed])
			for hard in [1.0, 2.0]:
				var force: float = float(EventKinds.impact("ram")["knock"]) * hard
				var got := await _rammed(kind, plate, force, hz)
				_t.check("%s rolls over the ground when it is rammed with %.0f on %.0f degrees, %d Hz" % [kind, force, tilt, hz],
					got.sink <= RAMMED_SINK_MAX and got.tipped > 20.0 and got.step <= LIFT_STEP_MAX,
					"tipped %.0f degrees, sinks %.2f m, from %s; lifted %.2f m in one step" % [got.tipped, got.sink, got.sides, got.step])
	plate.free()
	Engine.physics_ticks_per_second = ticks


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	for i in 3:
		await physics_frame
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	# Left alone the ball rolls down into the crew on the flat, and its knock tips the crew over.
	_game.player.set_frozen(true)


func _slope_at(terrain, x: float, z: float) -> float:
	var e := 0.5
	var dx: float = terrain.height(x + e, z) - terrain.height(x - e, z)
	var dz: float = terrain.height(x, z + e) - terrain.height(x, z - e)
	return rad_to_deg(atan(Vector2(dx, dz).length() / (2.0 * e)))


# A spot 12 to 300 m from the ball whose ground, 2 m around, slopes between these degrees.
func _find(terrain, ball: Vector3, least: float, most: float) -> Vector3:
	for r in range(12, 300, 3):
		for a in 24:
			var x := ball.x + cos(TAU * a / 24.0) * r
			var z := ball.z + sin(TAU * a / 24.0) * r
			var steady := true
			for o in AROUND:
				var s := _slope_at(terrain, x + o.x, z + o.y)
				steady = steady and s >= least and s <= most
			if steady:
				return Vector3(x, terrain.height(x, z), z)
	return Vector3.INF


# The nearest steep spot, wherever it is in the park: such ground is rare, and rings of 24 spots miss it.
func _find_steep(terrain, ball: Vector3) -> Vector3:
	var nearest := Vector3.INF
	for x in range(-420, 421, STEEP_GRID_M):
		for z in range(-920, 700, STEEP_GRID_M):
			var spot := Vector3(x, ball.y, z)
			if nearest.is_finite() and spot.distance_squared_to(ball) >= Vector3(nearest.x, ball.y, nearest.z).distance_squared_to(ball):
				continue
			if AROUND.all(func(o: Vector2) -> bool:
				var s := _slope_at(terrain, x + o.x, z + o.y)
				return s >= STEEP_MIN and s <= STEEP_MAX):
				nearest = Vector3(x, terrain.height(x, z), z)
	return nearest


# A wide floor over the park, tilted up towards +X.
func _plate(at: Vector3, tilt: float) -> StaticBody3D:
	var plate := StaticBody3D.new()
	var solid := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(PLATE_GAP_M * 3.0 + PLATE_MARGIN_M * 2.0, 2.0, PLATE_GAP_M * 2.0 + PLATE_MARGIN_M * 2.0)
	solid.shape = box
	solid.position.y = -1.0
	plate.add_child(solid)
	plate.position = at
	plate.rotation.z = deg_to_rad(tilt)
	root.add_child(plate)
	return plate


func _ram_spot(i: int) -> Vector3:
	@warning_ignore("integer_division")
	return Vector3(i % 4 - 1.5, 0.0, i / 4 - 1.0) * PLATE_GAP_M


func _ram_way(i: int) -> Vector3:
	return Vector3.RIGHT.rotated(Vector3.UP, TAU * i / RAMMED_FROM)


func _stones(plate: StaticBody3D) -> StaticBody3D:
	var stones := StaticBody3D.new()
	for i in RAMMED_FROM:
		for out: float in STONES_AT_M:
			var solid := CollisionShape3D.new()
			var ball := SphereShape3D.new()
			ball.radius = STONE_RADIUS_M
			solid.shape = ball
			solid.position = _ram_spot(i) + _ram_way(i) * out + Vector3.UP * (STONE_UP_M - STONE_RADIUS_M)
			stones.add_child(solid)
	stones.transform = plate.transform
	root.add_child(stones)
	return stones


# The ball rams a machine from each side, with the shove and the reaction the game gives that hit. `again`: a small blow
# finds it bowled over, as when it lands. `from_m` over the plate it falls.
func _rammed(kind: String, plate: StaticBody3D, force: float, hz: int, again := false, from_m := 0.0) -> Dictionary:
	var crew := []
	for i in RAMMED_FROM:
		var spot := _ram_spot(i)
		var enemy = _game.combat.spawn_enemy(kind, plate.global_transform * spot + Vector3.UP * 1.6)
		enemy.hp = 100000.0
		enemy.walk_speed = 0.0
		crew.append(enemy)
	@warning_ignore("integer_division")
	for i in hz * 2 / 3:
		await physics_frame
	var ram: Dictionary = EventKinds.impact("ram")
	var lifted := []
	var down := {}
	for i in RAMMED_FROM:
		crew[i].global_position.y += from_m
		var way := _ram_way(i)
		crew[i].knock(way + Vector3.UP * float(ram["lift"]), force)
		crew[i].react(String(ram["react"]), way)
		# A machine that hangs is never lifted.
		crew[i].hangs = T.plant_active("--plant-no-rock")
		lifted.append(crew[i].machine.lifted())
	var got := {"sink": 0.0, "tipped": 0.0, "lift": 0.0, "step": 0.0, "sides": [], "landed": 0}
	var floor_up := plate.global_basis.y
	@warning_ignore("integer_division")
	for i in (hz * 2 if from_m > 0.0 else hz * 3 / 2):
		await physics_frame
		if again and i == hz / 4:
			for k in RAMMED_FROM:
				crew[k].react("flinch", _ram_way(k))
		for k in RAMMED_FROM:
			var pivot: Node3D = crew[k].reaction_pivot
			var shift: Vector3 = crew[k].machine.lifted()
			got.step = maxf(got.step, shift.distance_to(lifted[k]) * hz / 90.0)
			lifted[k] = shift
			got.lift = maxf(got.lift, shift.length())
			if crew[k].is_on_floor() and i > 2:
				down[k] = true
			var tip := rad_to_deg(pivot.global_basis.y.angle_to(Vector3.UP))
			got.tipped = maxf(got.tipped, tip)
			if tip < 1.0 or crew[k].global_position.distance_to(_game.player.ball_position()) > NEAR_BALL_M:
				continue
			var sink := 0.0
			for p: Vector3 in _drawn(crew[k].machine):
				sink = maxf(sink, -(p - plate.global_position).dot(floor_up))
			got.sink = maxf(got.sink, sink)
			@warning_ignore("integer_division")
			if sink > RAMMED_SINK_MAX and not got.sides.has(k * 360 / RAMMED_FROM):
				@warning_ignore("integer_division")
				got.sides.append(k * 360 / RAMMED_FROM)
	got.landed = down.size()
	for enemy in crew:
		enemy.free()
	await physics_frame
	return got


# Where its points are drawn now, each moved with its bone.
func _drawn(machine) -> PackedVector3Array:
	var out := PackedVector3Array()
	var bones: Skeleton3D = machine.skeleton
	for mi: MeshInstance3D in bones.find_children("Machine*", "MeshInstance3D", true, false):
		var points := _points(mi)
		for bind: int in points:
			var bone := mi.skin.get_bind_bone(bind)
			if bone < 0:
				bone = bones.find_bone(mi.skin.get_bind_name(bind))
			out.append_array(bones.global_transform * bones.get_bone_global_pose(bone) * mi.skin.get_bind_pose(bind) * (points[bind] as PackedVector3Array))
	return out


# The points that are looked at, by the bone they hang on. Reading them from the mesh in every step took most of the time.
func _points(mi: MeshInstance3D) -> Dictionary:
	if _points_of.has(mi.mesh):
		return _points_of[mi.mesh]
	var found := {}
	for surface in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		@warning_ignore("integer_division")
		var each := joints.size() / verts.size()
		@warning_ignore("integer_division")
		for i in range(0, verts.size(), maxi(1, verts.size() / 600)):
			var bind := joints[i * each]
			var held: PackedVector3Array = found.get(bind, PackedVector3Array())
			held.append(verts[i])
			found[bind] = held
	_points_of[mi.mesh] = found
	return found


# x: the deepest the model's points go under the ground; y: the most its lowest point floats.
func _stand(kind: String, at: Vector3) -> Vector2:
	var terrain = _game.ctx.terrain
	var enemy = _game.combat.spawn_enemy(kind, at + Vector3.UP * 1.6)
	enemy.hp = 100000.0
	enemy._rest = 999.0
	# It holds the spot so the read is the spot's slope; it still turns to watch the ball.
	enemy.walk_speed = 0.0
	var sink := 0.0
	var float_up := 0.0
	var measured := 0
	var knocked := false
	var freed := false
	var plant_free := T.plant_active("--plant-free-early")
	var plant_air := T.plant_active("--plant-hold-air")
	for i in 150:
		if plant_free and i == 80 and is_instance_valid(enemy):
			enemy.free()
		if plant_air and is_instance_valid(enemy):
			enemy.global_position = at + Vector3.UP * 6.0
			enemy.velocity = Vector3.ZERO
		await physics_frame
		if not is_instance_valid(enemy):
			freed = true
			break
		knocked = knocked or enemy.is_knocked()
		if i < 60 or not enemy.is_on_floor():
			continue
		var lowest := INF
		for mi: MeshInstance3D in enemy.find_children("*", "MeshInstance3D", true, false):
			if not mi.is_visible_in_tree() or mi.mesh == null or mi.layers == 0:
				continue
			var faces := mi.mesh.get_faces()
			@warning_ignore("integer_division")
			var step := maxi(1, faces.size() / 300)
			for v in range(0, faces.size(), step):
				var p: Vector3 = mi.global_transform * faces[v]
				# Only the crew's own footprint: the swatter's paddle is a long arm that sweeps the ground.
				if Vector2(p.x - enemy.global_position.x, p.z - enemy.global_position.z).length() > float(LONG.get(kind, FOOTPRINT)):
					continue
				var gap: float = p.y - terrain.height(p.x, p.z)
				sink = maxf(sink, -gap)
				lowest = minf(lowest, gap)
		if lowest < INF:
			measured += 1
			float_up = maxf(float_up, lowest)
	_last_stand = {"measured": measured, "freed": freed, "knocked": knocked}
	if is_instance_valid(enemy):
		enemy.free()
	await physics_frame
	return Vector2(sink, float_up)


# How far the drawn body leans from the ground it stands on, in degrees.
func _off_the_slope(kind: String, at: Vector3) -> float:
	var enemy = _game.ctx.spawner.muster(PackMuster.recruit(kind), at + Vector3.UP)
	enemy.hp = 100000.0
	if "walk_speed" in enemy:
		enemy.walk_speed = 0.0
	var most := INF
	for i in 120:
		await physics_frame
		if i >= 90 and enemy.is_on_floor():
			var off: float = rad_to_deg(enemy.machine.skeleton.global_basis.y.angle_to(enemy.get_floor_normal()))
			most = off if most == INF else maxf(most, off)
	enemy.free()
	await physics_frame
	return most


# A leader strikes at a ball further up the slope. What it lays down in front of it must not push it off the ground.
func _blow_uphill(kind: String, at: Vector3) -> Dictionary:
	var terrain = _game.ctx.terrain
	var up := Vector3(terrain.height(at.x + 0.5, at.z) - terrain.height(at.x - 0.5, at.z), 0.0,
		terrain.height(at.x, at.z + 0.5) - terrain.height(at.x, at.z - 0.5)).normalized()
	var ball: Vector3 = at + up * 13.0
	ball.y = terrain.height(ball.x, ball.z) + 1.5
	var enemy = _game.ctx.spawner.muster(PackMuster.ranks([kind])[0], at + Vector3.UP * SET_DOWN_M)
	enemy.hp = 100000.0
	enemy.walk_speed = 0.0
	enemy.rotation.y = atan2(up.x, up.z)
	var start := INF
	var lift := 0.0
	var phases := {}
	for i in 540:
		_game.player.reset_to(ball)
		await physics_frame
		if i == 40:
			start = enemy.global_position.y
			enemy.prime_attack()
		elif i > 40:
			lift = maxf(lift, enemy.global_position.y - start)
			phases[enemy.phase] = true
	enemy.free()
	return {"lift": lift, "phases": phases.size()}


# It watches a ball that goes from its front to its back. What is drawn and what is solid face the same way all the time.
func _turns_as_one(kind: String, at: Vector3, hz: int) -> void:
	var hz_before := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = hz
	var enemy = _game.ctx.spawner.muster(PackMuster.recruit(kind), at + Vector3.UP * SET_DOWN_M)
	enemy.hp = 100000.0
	enemy.walk_speed = 0.0
	enemy.attack_range = 0.0
	var apart := 0.0
	var off := 0.0
	for side: float in [1.0, -1.0]:
		var to_ball := Vector3(2.0, 0.0, 14.0) * side
		for i in hz * 2:
			_game.player.reset_to(enemy.global_position + to_ball)
			await physics_frame
			apart = maxf(apart, absf(angle_difference(_heading(enemy.reaction_pivot), _heading(enemy))))
		off = maxf(off, absf(angle_difference(_heading(enemy), atan2(to_ball.x, to_ball.z))))
	_t.check("%s turns as one at %d Hz" % [kind, hz], apart < 0.05 and off < 0.05,
		"picture and solid %.2f rad apart, %.2f rad off the ball" % [apart, off])
	enemy.free()
	Engine.physics_ticks_per_second = hz_before


func _heading(node: Node3D) -> float:
	return atan2(node.global_basis.z.x, node.global_basis.z.z)
