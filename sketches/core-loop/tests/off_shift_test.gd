# smoke: solo fixed-fps=15
extends SceneTree
# guards: src/presentation/audio.gd _connect_all

# A beaten heavy machine stays where it fell, harmless, and never costs the
# ball any speed. A light one leaves parts that roll on, within a fixed number.
# PLANT --plant-afloat -> [ballast_heavy lies on the ground]
# PLANT --plant-upright -> [ballast_heavy is much lower than it stood]
# PLANT --plant-lit -> [the lamps of anchor_crew are out]
const MachineShadow := preload("res://src/core/machine_shadow.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Shares := preload("res://tests/support/shares.gd")
# One run of all of it takes too long. The second file plays what the ball feels of the wrecks, the third how far a wreck
# is shoved, the last how wrecks and their pieces go.
const FILES := ["off_shift_test", "off_shift_ball_test", "off_shift_late_test", "off_shift_pieces_test"]
const Roster := preload("res://src/combat/roster.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const Augments := preload("res://src/movement/augments.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const STAY := {"plated_brute": "toppled", "prop_crew": "break", "ballast_heavy": "grounded"}
# These fall over and lie on the ground, whatever its slope.
const LIE := ["plated_brute", "gap_net", "anchor_crew", "ballast_heavy"]
const APART := ["chaser", "lobber", "hooker", "mag_trapper", "ramp_flipper", "winch_drone", "burrower", "lamp_swarm", "kite_drone", "line_cutter"]
const TICK_RATES := [60, 90, 120]


# Stands in for a crew machine's body: a named list of parts to take off.
class Body extends Node3D:
	var number := 42
	var wear := 0.0
	var left := {"Part_Disc": true, "Part_Barrel": false, "Part_WheelL": true}
	var tool := ""
	var hangs := {}

	func parts() -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for part_name in left:
			out.append({"name": part_name, "weight": 1.0, "rolls": left[part_name], "tool": part_name == tool})
		return out

	func take_off(part_name: String) -> Node3D:
		if not left.erase(part_name):
			return null
		var loose := MeshInstance3D.new()
		loose.mesh = CylinderMesh.new()
		loose.name = part_name
		loose.mesh.height = 0.2 if part_name != "Part_Barrel" else 1.4
		loose.transform = global_transform
		if left.has(hangs.get(part_name)):
			var hung := take_off(hangs[part_name])
			hung.transform = Transform3D(Basis.IDENTITY, Vector3.UP)
			loose.add_child(hung)
		return loose

	func show_wear(amount: float) -> void:
		wear = amount


# Stands in for the pool of a horde: only where its wrecks go.
class Crowd extends RefCounted:
	var space: Node3D

	func scatter_space() -> Node3D:
		return space


var game
var ball: Vector3
var t := T.new(Shares.suite(self))


func _initialize() -> void:
	_run.call_deferred()


func _frames(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# Left alone it rolls 300 m down through the park and breaks machines there, whose parts would count here.
func _ball_back() -> void:
	game.player.reset_to(ball)


func _run() -> void:
	# Headless seats no moving rig by itself.
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 23
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(0.1)
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	game.player.reset_to(game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05))
	await _frames(1.0)
	ball = game.player.shown_position()
	var share := Shares.mine(self, FILES)
	if share == 0:
		Shares.all_there(t, FILES, 4)
		await _first_wrecks()
	elif share == 1:
		await _ball_among_wrecks()
	elif share == 2:
		await _shoved_wrecks()
	else:
		await _wrecks_go()
	game.events.stage_content_cleared.emit("arena")
	await _frames(0.05)
	t.check("the next place starts empty", OffShift.standing(self).is_empty())
	EnemyClips.headless = false
	EnemyMotion.headless_idle = false
	quit(t.verdict())


func _first_wrecks() -> void:
	for kind in APART:
		t.check("%s flies apart" % kind, OffShift.manner_of(kind) == "")
	for kind in Roster.ROWS:
		if Roster.row(kind).get("stays", false):
			t.check("%s has a way to go off shift" % kind, OffShift.manner_of(kind) != "")
	for kind in STAY:
		await _goes_off_shift(kind)
	for kind in LIE:
		await _lies_on_the_ground(kind)
	await _falls_where_no_ground_is()
	await _paint_comes_off()


func _ball_among_wrecks() -> void:
	for kind in ["plated_brute", "ballast_heavy"]:
		await _ball_keeps_speed(kind)
	await _never_throws_a_resting_ball()
	await _nothing_trails_the_ball()


func _shoved_wrecks() -> void:
	await _stands_where_it_fell()
	await _leaves_a_spent_ball()
	await _bump_at_every_rate()
	await _shoved_into_a_pack()


func _wrecks_go() -> void:
	await _signs_off_last()
	await _never_too_many()
	await _light_parts()
	await _cleared_on_the_ground()
	await _shed_while_alive()
	await _crew_machines()
	await _crew_machine_ends()


# A net machine walks to the nearest rim by itself. Where the ground is asked for, it is put back.
func _beat(kind: String, away := 14.0, put_back := false) -> Node3D:
	var before := OffShift.standing(self)
	var at: Vector3 = game.ctx.terrain.drop_point(ball.x + away, ball.z, 1.5)
	var enemy = game.combat.spawn_enemy(kind, at)
	await _frames(0.3)
	if put_back:
		if kind == "plated_brute":
			var brute: Node3D = enemy
			var _off: bool = brute.call("strip_outer_plate")
		enemy.global_position = Vector3(at.x, game.ctx.terrain.height(at.x, at.z) + enemy.half_height, at.z)
	enemy.take_damage(99999.0)
	await _frames(0.8)
	for node in OffShift.standing(self):
		if not before.has(node):
			return node
	return null


func _goes_off_shift(kind: String) -> void:
	var hp: float = game.run.hp
	var told := []
	var hear := func(beaten: String, _at: Vector3): told.append(beaten)
	var mark: int = game.presentation.audio.cue_log_total
	game.events.pack_offshift.connect(hear)
	var body := await _beat(kind)
	game.events.pack_offshift.disconnect(hear)
	t.eq("%s is announced once" % kind, told, [kind])
	var heard: Array = game.presentation.audio.cues_since(mark).filter(func(cue): return str(cue[0]) == "pack_offshift")
	t.eq("%s is heard once" % kind, heard.map(func(cue): return cue[1]), ["offshift_sit"])
	t.check("%s stays" % kind, body != null)
	if body == null:
		return
	t.check("%s goes the way of its people" % kind, body.manner == STAY[kind], body.manner)
	var meshes := body.find_children("*", "MeshInstance3D", true, false).filter(func(mi): return mi.is_visible_in_tree())
	t.check("%s keeps its own body" % kind, meshes.size() > 1, "%d meshes" % meshes.size())
	t.check("%s is no enemy any more" % kind, not body.is_in_group("enemy"))
	t.check("%s never stands in the ball's way" % kind, body.collision_layer == Augments.GRAPPLE_HANDLE_MASK)
	t.check("%s can be hooked" % kind, body.is_in_group(Augments.ANCHOR_GROUP) and body.has_method("anchor_point"))
	await _frames(5.0)
	t.check("%s is still there later" % kind, is_instance_valid(body))
	t.check("%s hurts nobody" % kind, game.run.hp >= hp)
	var up: float = body.global_position.y - game.ctx.terrain.height(body.global_position.x, body.global_position.z) - body.half_height
	t.check("%s rests at its own height" % kind, absf(up) < 0.6, "%.2f m" % up)


# It falls over in one move, lies on the ground a ray meets, along the slope there, and looks beaten:
# much lower than before, lamps out, with a shadow.
func _lies_on_the_ground(kind: String) -> void:
	# The machine before it may have sent the ball far down the road, and a far machine casts no shadow.
	game.player.reset_to(ball)
	OffShift.clear(self)
	await _frames(0.05)
	var body := await _beat(kind, 14.0, true)
	t.check("%s falls over" % kind, body != null and OffShift.MANNERS[body.manner].falls)
	if not is_instance_valid(body):
		return
	var tilt: Node3D = body.get_node("Tilt")
	var down := INF
	var back := 0.0
	for i in ceili(1.5 * Engine.physics_ticks_per_second):
		await physics_frame
		var upright := tilt.basis.y.y
		back = maxf(back, upright - down)
		down = minf(down, upright)
	var aside := Vector2(tilt.position.x, tilt.position.z).length()
	t.check("%s stays over its own spot" % kind, aside < body.half_height, "%.2f m aside" % aside)
	t.check("%s goes down in one move" % kind, back < 0.06, "%.2f back up" % back)
	if T.plant_active("--plant-afloat"):
		tilt.position.y += 3.4
	if T.plant_active("--plant-upright"):
		tilt.transform = Transform3D.IDENTITY
	var under := _under(body)
	# Measured from the slope it lies on: x is the lowest part of it, y the highest.
	var lies := _reach(tilt, Transform3D(Basis(Quaternion(under.normal, Vector3.UP)), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -under.position) * tilt.global_transform)
	var stood := _reach(tilt, Transform3D.IDENTITY)
	print("%s falls %s: lowest part %.2f m over the ground, %.2f m high instead of %.2f, slope %.1f degrees" % [kind, "on its face" if body.fell_on_face() else "on its back", lies.x, lies.y - lies.x, stood.y - stood.x, rad_to_deg(Vector3.UP.angle_to(under.normal))])
	t.check("%s lies on the ground" % kind, lies.x < 0.02 and lies.x > -0.25, "%.2f m" % lies.x)
	# A broad one is wider than it is high: it reaches up no less once it has gone over, and one as deep as it is high keeps
	# its middle about where it was. But what was the top of it is down.
	var broad := _reach(tilt, Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3.ZERO))
	var flat: bool = broad.y - broad.x > stood.y - stood.x
	var up: Vector3 = under.normal
	var at: Vector3 = under.position
	var half: float = body.get(&"half_height")
	var middle := up.dot(tilt.global_position - at)
	var top := _top_of(tilt, stood)
	var was := top.y - stood.x
	var now := up.dot(tilt.global_transform * top - at)
	t.check("%s is much lower than it stood" % kind, now < was * 0.8 and middle < half and (flat or (middle < half * 0.8 and lies.y < (stood.y - stood.x) * 0.8)),
		"%.2f of %.2f m, its middle %.2f of %.2f m, its top %.2f of %.2f m" % [lies.y, stood.y - stood.x, middle, half, now, was])
	var over := tilt.basis.y.angle_to(under.normal)
	t.check("%s has the slope of the ground" % kind, absf(over - body.rests_at()) < 0.05 and over > 1.3, "%.0f degrees" % rad_to_deg(over))
	var views := tilt.get_child(0).find_children("*", "GeometryInstance3D", true, false).filter(func(view) -> bool: return view.is_visible_in_tree())
	# A machine with a body of its own is one skin, so one view can be all of it. The glass of such a body reads inst_lamp
	# and the older bodies read inst_dim.
	if T.plant_active("--plant-lit"):
		var first: GeometryInstance3D = views[0]
		first.set_instance_shader_parameter(&"inst_lamp", 1.0)
	var lit := views.filter(func(view: GeometryInstance3D) -> bool:
		return view.get_instance_shader_parameter(&"inst_dim") != 1.0 or view.get_instance_shader_parameter(&"inst_lamp") != -1.0)
	t.check("the lamps of %s are out" % kind, not views.is_empty() and lit.is_empty(), "%d of %d lit" % [lit.size(), views.size()])
	t.check("%s has a shadow" % kind, views.all(func(view) -> bool: return MachineShadow.shades(view) or (MachineShadow.of(view) == null and view.get_meta("no_shadow", false))))


# The middle of the upper quarter of it as it stood.
func _top_of(tilt: Node3D, stood: Vector2) -> Vector3:
	var low := Vector3.INF
	var high := -Vector3.INF
	for point in _shape(tilt, Transform3D.IDENTITY):
		if point.y > lerpf(stood.x, stood.y, 0.75):
			low = low.min(point)
			high = high.max(point)
	return (low + high) * 0.5


# How low and how high its own shape reaches, corner by corner.
func _reach(tilt: Node3D, seen: Transform3D) -> Vector2:
	var reach := Vector2(INF, -INF)
	for point in _shape(tilt, seen):
		reach = Vector2(minf(reach.x, point.y), maxf(reach.y, point.y))
	return reach


func _shape(tilt: Node3D, seen: Transform3D) -> PackedVector3Array:
	var to := seen * tilt.global_transform.affine_inverse()
	var out := PackedVector3Array()
	for view in tilt.find_children("*", "GeometryInstance3D", true, false):
		if not view.is_visible_in_tree() or view.top_level:
			continue
		var places: Array = [Transform3D.IDENTITY]
		var mesh: Mesh = view.mesh if view is MeshInstance3D else null
		if view is MultiMeshInstance3D:
			mesh = view.multimesh.mesh
			# An assembly knows its own poses: without drawing the batch forgets them.
			places = range(view.multimesh.instance_count).map(func(i): return view.call(&"pose", i) if view.has_method(&"pose") else view.multimesh.get_instance_transform(i))
		if mesh == null:
			continue
		# And a rig bends its skin: the mesh alone is the machine as it was built, standing.
		var bent := view as MeshInstance3D
		if bent != null and not bent.skeleton.is_empty():
			out.append_array(to * bent.global_transform * OffShift.bent_points(bent))
			continue
		for place: Transform3D in places:
			out.append_array(to * view.global_transform * place * mesh.get_faces())
	return out


func _under(body: Node3D) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(body.global_position + Vector3.UP, body.global_position + Vector3.DOWN * 40.0, Augments.WORLD_MASK)
	return body.get_world_3d().direct_space_state.intersect_ray(query)


# Beyond the edge of an island: it never stops in the air.
func _falls_where_no_ground_is() -> void:
	OffShift.clear(self)
	await _frames(0.05)
	var body := await _beat("ballast_heavy")
	await _frames(1.0)
	body.global_position += Vector3(5000.0, 0.0, 0.0)
	body.velocity = Vector3.RIGHT * 3.0
	var last := body.global_position.y
	var least := INF
	await _frames(0.3)
	for i in 4:
		if not is_instance_valid(body):
			break
		least = minf(least, last - body.global_position.y)
		last = body.global_position.y
		await _frames(0.2)
	t.check("with no ground under it, it falls on and on", least > 0.5, "%.2f m" % least)
	await _frames(3.0)
	t.check("and is gone when it is out of sight", not is_instance_valid(body) or body.is_queued_for_deletion())


# From the side it was struck on, over about a second.
func _paint_comes_off() -> void:
	OffShift.clear(self)
	game.player.reset_to(ball)
	var enemy = game.combat.spawn_enemy("plated_brute", game.ctx.terrain.drop_point(ball.x + 14.0, ball.z, 1.5))
	await _frames(0.3)
	var pictures := {}
	for view in enemy.find_children("*", "MeshInstance3D", true, false):
		var paint := view.get_active_material(0) as StandardMaterial3D if view.mesh != null else null
		if paint != null and paint.metallic_texture != null:
			pictures[view.name] = [paint.albedo_texture, paint.metallic_texture]
	enemy.take_damage(99999.0)
	var body: Node3D = null
	var bare := {}
	var step := 1.0 / Engine.physics_ticks_per_second
	var skin: Array[Node] = []
	for i in ceili(3.0 / step):
		await physics_frame
		if body == null:
			body = OffShift.standing(self).pop_back()
			if body == null:
				continue
			skin = body.find_children("*", "MeshInstance3D", true, false).filter(func(view: MeshInstance3D) -> bool: return view.get_instance_shader_parameter(&"inst_blow") != null)
		var gone = skin[0].get_instance_shader_parameter(&"inst_bare") if not skin.is_empty() else null
		if gone != null:
			bare[snappedf(body.age(), 0.01)] = gone
	var half: Array = bare.keys().filter(func(at: float) -> bool: return at > 0.4 and at < 0.6)
	t.check("the paint is halfway off after half a second", not half.is_empty() and half.all(func(at: float) -> bool: return bare[at] > 0.3 and bare[at] < 0.7))
	t.eq("and then as far as it goes", bare.values().back() if not bare.is_empty() else -1.0, 1.0)
	t.check("and nothing hangs in the air over it", body != null and body.find_children("*", "Label3D", true, false).is_empty())
	var kept := pictures.keys().filter(func(part: StringName) -> bool:
		var view := body.find_child(part, true, false) as MeshInstance3D
		var worn := view.get_active_material(0) as ShaderMaterial if view != null else null
		return worn != null and worn.get_shader_parameter("painted_tex") == pictures[part][0] and worn.get_shader_parameter("finish_rows") == pictures[part][1] and worn.get_shader_parameter("use_uv_atlas") == true)
	t.check("armour with its own colours keeps them", not pictures.is_empty() and kept.size() == pictures.size(), "%d of %d" % [kept.size(), pictures.size()])
	var near := 0
	for view in skin:
		var at: Vector4 = view.get_instance_shader_parameter(&"inst_blow")
		var blow: Vector3 = view.to_global(Vector3(at.x, at.y, at.z))
		if absf(blow.distance_to(body.global_position) - body.radius) < 0.6:
			near += 1
	t.check("it starts at the blow, on all of the body", skin.size() > 1 and near == skin.size(), "%d of %d" % [near, skin.size()])
	OffShift.clear(self)


# The same roll twice, with and without a machine in the lane.
func _ball_keeps_speed(kind: String) -> void:
	var speeds := []
	for blocked in [false, true]:
		OffShift.clear(self)
		await _frames(0.05)
		var body: Node3D = null
		if blocked:
			body = await _beat(kind, 8.0)
		game.player.reset_to(ball, Vector3.RIGHT * 16.0)
		await _frames(0.7)
		speeds.append(game.player.planar_velocity().length())
		if blocked:
			t.check("the ball did meet the %s" % kind, body != null and body.bumps == 1, str(body.bumps if body != null else -1))
	t.check("a bump into the %s costs the ball nothing" % kind, absf(speeds[0] - speeds[1]) < 0.15, str(speeds))
	game.player.reset_to(ball)


func _never_throws_a_resting_ball() -> void:
	OffShift.clear(self)
	# The park's own chaser finds a ball that rests here and lunges at it.
	for enemy in get_nodes_in_group("enemy"):
		game.world.dismiss(enemy)
	# What the ball does here by itself, with nothing near it.
	game.player.reset_to(ball)
	await _frames(0.5)
	var alone := 0.0
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		alone = maxf(alone, game.player.state.velocity.length())
	var body := await _beat("ballast_heavy", 9.0)
	game.player.reset_to(ball)
	await _frames(0.5)
	body.velocity = (ball - body.global_position).slide(Vector3.UP).normalized() * 30.0
	var met := INF
	var fastest := 0.0
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		met = minf(met, Vector2(body.global_position.x - ball.x, body.global_position.z - ball.z).length())
		fastest = maxf(fastest, game.player.state.velocity.length())
	t.check("a beaten machine flying at 30 m/s does not throw a resting ball", met < body.radius + 1.0 and fastest <= 2.0 and fastest < alone + 0.05, "came within %.2f m, ball %.3f m/s, alone %.3f" % [met, fastest, alone])
	OffShift.clear(self)
	game.player.reset_to(ball)
	await _frames(0.5)
	var wheel := MeshInstance3D.new()
	wheel.mesh = CylinderMesh.new()
	wheel.transform.origin = ball + Vector3(3.0, 0.5, 0.0)
	var loose := EnemyMotion.fling_parts([{"node": wheel, "weight": 1.0, "rolls": true}], game, Vector3.LEFT, Callable(game.ctx.terrain, "height"), 30.0)
	met = INF
	fastest = 0.0
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		met = minf(met, loose.get_child(0).global_position.distance_to(ball))
		fastest = maxf(fastest, game.player.state.velocity.length())
	t.check("nor does a loose part", met < 1.6 and fastest <= 2.0 and fastest < alone + 0.05, "came within %.2f m, ball %.3f m/s, alone %.3f" % [met, fastest, alone])
	await _frames(3.0)


# Rammed at full speed: half a second later nothing of it keeps the ball company.
func _nothing_trails_the_ball() -> void:
	_gap_is_to_the_metal()
	var way := _open_road(ball)
	if not t.check("there is an open road to ram along", way != Vector3.ZERO):
		return
	var beside := way.cross(Vector3.UP) * 0.3
	for kind in ["boom_tender", "plated_brute", "chaser", "lamp_swarm", "lobber", "hooker", "burrower"]:
		OffShift.clear(self)
		game.player.reset_to(ball)
		var enemy = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(ball.x + way.x * 3.4 + beside.x, ball.z + way.z * 3.4 + beside.z, 1.5))
		await _frames(0.3)
		game.player.reset_to(ball, way * 28.0)
		enemy.take_damage(99999.0)
		game.combat.bowl_hulk(enemy, way, 28.0)
		await _frames(0.6)
		var near := 0
		var longest := 0
		var company := _long_part() if T.plant_active("--plant-company") else null
		for i in ceili(1.6 * Engine.physics_ticks_per_second):
			await physics_frame
			if company != null:
				company.global_position = game.player.shown_position() + Vector3(0.0, 0.0, 1.4)
			near = near + 1 if _wreckage_gap(game.player.shown_position()) < 1.6 else 0
			longest = maxi(longest, near)
		# A ball that has run into something is no longer leaving anything behind.
		var speed: float = game.player.planar_velocity().length()
		t.check("the ball rolls on from the %s" % kind, speed > 12.0, "%.1f m/s" % speed)
		t.check("nothing of the %s hangs about the ball" % kind, longest < 0.12 * Engine.physics_ticks_per_second, "longest %.2f s" % (float(longest) / Engine.physics_ticks_per_second))
		if company != null:
			company.free()
		await _frames(1.5)
	game.player.reset_to(ball)
	OffShift.clear(self)


# The way from here with nothing in it and the least up and down.
func _open_road(from: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var flattest := INF
	for i in 24:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0)
		var slope := 0.0
		var clear := true
		var at := from
		for step in range(1, 17):
			var next: Vector3 = game.ctx.terrain.drop_point(from.x + way.x * step * 4.0, from.z + way.z * step * 4.0, 1.05)
			clear = clear and game.player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, next, Augments.WORLD_MASK)).is_empty()
			slope = maxf(slope, absf(next.y - at.y))
			at = next
		if clear and slope < flattest:
			flattest = slope
			best = way
	return best


# A thin bar, 6 m long, that leans over like a tripod's leg.
func _long_part() -> Node3D:
	var holder := Node3D.new()
	holder.name = "LoosePartsBar"
	var bar := MeshInstance3D.new()
	bar.mesh = BoxMesh.new()
	bar.mesh.size = Vector3(6.0, 0.1, 0.1)
	bar.rotation.z = PI * 0.25
	holder.add_child(bar)
	game.add_child(holder)
	return holder


# The upright box round a leaning leg is mostly air, and a ball may stand in it with the leg metres away.
func _gap_is_to_the_metal() -> void:
	var part := _long_part()
	part.global_position = ball + Vector3.UP * 40.0
	var beside := part.global_position + Vector3(1.0, -1.0, 0.0).normalized() * 2.05
	t.near("the gap to a long part is the one to its metal", _wreckage_gap(beside), 2.0, 0.01)
	part.free()


# A heavy one is a landmark: rammed at full speed it still stands near the place
# where it was beaten, beside the road, on the ground and on its feet. The way
# runs down a slope, where a machine that is only thrown sails out of the picture.
func _stands_where_it_fell() -> void:
	var before := Engine.physics_ticks_per_second
	for kind in ["boom_tender", "plated_brute"]:
		var went := []
		var beside := []
		var highest := 0.0
		var upright := 1.0
		for hz in TICK_RATES:
			Engine.physics_ticks_per_second = hz
			await process_frame
			await physics_frame
			OffShift.clear(self)
			game.player.reset_to(ball)
			var enemy = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(ball.x + 0.3, ball.z + 3.4, 1.5))
			await _frames(0.6)
			var from: Vector3 = enemy.global_position
			game.player.reset_to(ball, Vector3.BACK * 28.0)
			enemy.take_damage(99999.0)
			game.combat.bowl_hulk(enemy, Vector3.BACK, 28.0)
			for i in ceili(1.8 * hz):
				await physics_frame
				for body in OffShift.standing(self):
					highest = maxf(highest, body.global_position.y - body.half_height - game.ctx.terrain.height(body.global_position.x, body.global_position.z))
			for body in OffShift.standing(self):
				went.append(body.global_position.distance_to(from))
				beside.append(absf(body.global_position.x - ball.x))
				upright = minf(upright, (body.get_node("Tilt").get_child(0) as Node3D).global_basis.y.normalized().y)
		t.check("a beaten %s stands near where it was hit" % kind, went.size() == TICK_RATES.size() and went.max() < 20.0, str(went))
		t.check("the %s stands beside the road" % kind, beside.size() == TICK_RATES.size() and beside.min() > 2.4, str(beside))
		t.check("the %s never flies off upwards" % kind, highest < 1.6, "%.2f m" % highest)
		if OffShift.MANNERS[OffShift.manner_of(kind)].falls:
			var _flat := t.check("the %s falls flat" % kind, upright < 0.35, "%.2f" % upright)
			continue
		t.check("the %s goes over to one side, not onto its back" % kind, upright > 0.75 and upright < 0.97, "%.2f" % upright)
	Engine.physics_ticks_per_second = before
	await process_frame
	game.player.reset_to(ball)
	OffShift.clear(self)


# The blow took all of the ball's speed: the way ahead is free all the same.
func _leaves_a_spent_ball() -> void:
	OffShift.clear(self)
	game.player.reset_to(ball)
	var body := await _beat("plated_brute", 3.6)
	await _frames(1.2)
	var beside := absf(body.global_position.z - game.player.shown_position().z) if body != null else 0.0
	t.check("a beaten machine leaves the way ahead of a ball that stands", beside > body.radius + 1.8, "%.1f m to one side" % beside)
	var worn := body.get_node("Tilt").find_children("*", "MeshInstance3D", true, false).filter(func(view: MeshInstance3D) -> bool:
		return view.mesh != null and view.is_visible_in_tree() and not view.get_active_material(0) is ShaderMaterial)
	t.eq("all of its paint can come off", worn.map(func(view: MeshInstance3D) -> String: return view.name), [])


func _wreckage_gap(at: Vector3) -> float:
	var gap := INF
	var holders := OffShift.standing(self)
	holders.append_array(game.find_children("DeathScatter*", "Node3D", true, false))
	holders.append_array(game.find_children("LooseParts*", "Node3D", true, false))
	for holder in holders:
		for view in holder.find_children("*", "MeshInstance3D", true, false):
			if view.mesh != null and view.is_visible_in_tree():
				var box: AABB = view.global_transform * view.get_aabb()
				var boxed := at.distance_to(at.clamp(box.position, box.end))
				if boxed < gap:
					# A body on bones is drawn somewhere else than its mesh says: there the box has to do.
					var box_does: bool = view.skin != null or T.plant_active("--plant-box-gap")
					gap = minf(gap, boxed if box_does else _metal_gap(view, at))
	return gap


func _metal_gap(view: MeshInstance3D, at: Vector3) -> float:
	var gap := INF
	var faces: PackedVector3Array = view.global_transform * view.mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		for edge: Array in [[a, b], [b, c], [c, a]]:
			gap = minf(gap, at.distance_to(Geometry3D.get_closest_point_to_segment(at, edge[0], edge[1])))
		var normal := (b - a).cross(c - a).normalized()
		var over := normal * normal.dot(at - a)
		if absf(normal.dot(at - a)) < gap and Geometry3D.ray_intersects_triangle(at, -over, a, b, c) != null:
			gap = over.length()
	return gap


func _bump_at_every_rate() -> void:
	var before := Engine.physics_ticks_per_second
	var went := []
	for hz in TICK_RATES:
		Engine.physics_ticks_per_second = hz
		await process_frame
		await physics_frame
		OffShift.clear(self)
		game.player.reset_to(ball)
		var body := await _beat("plated_brute", 8.0)
		var from := body.global_position
		game.player.reset_to(ball, Vector3.RIGHT * 16.0)
		await _frames(1.6)
		went.append(body.global_position.distance_to(from))
	Engine.physics_ticks_per_second = before
	await process_frame
	game.player.reset_to(ball)
	t.check("a bump shoves it aside", went.min() > 3.0, str(went))
	t.check("and as far at every tick rate", went.max() - went.min() < 0.2 * went.max(), str(went))


func _shoved_into_a_pack() -> void:
	OffShift.clear(self)
	var body := await _beat("plated_brute", 8.0)
	var victim = game.combat.spawn_enemy("lobber", game.ctx.terrain.drop_point(ball.x + 14.0, ball.z, 1.5))
	await _frames(0.3)
	victim.global_position = body.global_position + Vector3(5.0, 0.0, 1.8)
	var hp: float = victim.hp
	game.player.reset_to(ball, Vector3.RIGHT * 20.0)
	await _frames(1.2)
	t.check("a shoved one hits the next pack", not is_instance_valid(victim) or victim.hp < hp, "%s of %s" % [victim.hp if is_instance_valid(victim) else 0.0, hp])
	game.player.reset_to(ball)
	if is_instance_valid(victim):
		victim.queue_free()
	await _frames(0.1)


func _signs_off_last() -> void:
	OffShift.clear(self)
	var mate = game.combat.spawn_enemy("lobber", game.ctx.terrain.drop_point(ball.x + 14.0, ball.z + 9.0, 1.5))
	var body := await _beat("prop_crew")
	await _frames(3.5)
	t.check("the lamp burns while a mate still fights", not body.signed_off())
	mate.take_damage(99999.0)
	await _frames(1.5)
	t.check("and a moment longer", not body.signed_off())
	await _frames(2.2)
	t.check("then it goes out", body.signed_off())


func _shed_while_alive() -> void:
	_ball_back()
	var enemy = game.combat.spawn_enemy("chaser", game.ctx.terrain.drop_point(ball.x + 14.0, ball.z, 1.5))
	await _frames(0.3)
	var part: String = enemy.machine.parts()[0].name if enemy.machine != null else "fin"
	t.check("a living machine can lose a named part", enemy.shed_part(part) and EnemyMotion.live_parts() == 1 and not enemy.is_dead(), part)
	t.check("but only once", not enemy.shed_part(part))
	t.check("and none it never had", not enemy.shed_part("no_such_part"))
	enemy.queue_free()
	await _frames(4.0)
	t.check("the shed part is swept up too", EnemyMotion.live_parts() == 0)


func _crew_machines() -> void:
	OffShift.clear(self)
	game.player.reset_to(ball)
	var enemy = game.combat.spawn_enemy("chaser", game.ctx.terrain.drop_point(ball.x + 14.0, ball.z, 1.5))
	await _frames(0.3)
	enemy.machine = Body.new()
	enemy.reaction_pivot.add_child(enemy.machine)
	t.check("a crew machine sheds from its own list", enemy.shed_part("Part_Disc") and EnemyMotion.live_parts() == 1)
	t.check("each part once", not enemy.shed_part("Part_Disc") and not enemy.shed_part("fin"))
	enemy.take_damage(99999.0)
	await _frames(0.4)
	t.check("beaten, it falls into the parts it had left", EnemyMotion.live_parts() == 3, str(EnemyMotion.live_parts()))
	var from := _loose("LooseParts")
	await _frames(0.9)
	var to := _loose("LooseParts")
	t.check("the round one runs on", from.size() == to.size() and range(from.size()).any(func(i): return from[i].distance_to(to[i]) > 2.0), "%s %s" % [from, to])
	enemy = game.combat.spawn_enemy("plated_brute", game.ctx.terrain.drop_point(ball.x + 14.0, ball.z, 1.5))
	await _frames(0.3)
	var body := Body.new()
	body.tool = "Part_Disc"
	enemy.machine = body
	enemy.reaction_pivot.add_child(body)
	enemy.take_damage(99999.0)
	await _frames(1.2)
	var held := OffShift.standing(self)
	t.check("a heavy crew machine stays and loses only what it hit with", held.size() == 1 and held[0].is_ancestor_of(body) and body.left.keys() == ["Part_Barrel", "Part_WheelL"], str(body.left))
	t.check("its paint comes off and its own number shows", body.wear == 1.0 and held[0].find_child("CrewNumber", true, false) == null)
	OffShift.clear(self)
	await _frames(3.0)


# Whichever way it ends, a crew machine breaks into its own parts, and a body
# that has none breaks as the old ones do.
func _crew_machine_ends() -> void:
	var at: Vector3 = game.ctx.terrain.drop_point(ball.x + 14.0, ball.z, 1.5)
	var crowd := Crowd.new()
	crowd.space = game.ctx.root
	for case in ["over the edge", "in a crowd", "with a crest", "without parts"]:
		for i in 40:
			if EnemyMotion.live_parts() == 0:
				break
			await _frames(0.1)
		var enemy = game.combat.spawn_enemy("chaser", at)
		await _frames(0.1)
		var body := Body.new()
		body.hangs = {"Part_Disc": "Part_Barrel"}
		if case == "without parts":
			body.left = {}
		enemy.machine = body
		enemy.reaction_pivot.add_child(body)
		var wreck := {"elite": false, "crest": _crest() if case == "with a crest" else null, "weight": {}, "finish": {}}
		if case == "over the edge":
			enemy.ringed_out = true
			enemy.shed_shell()
		elif case == "in a crowd":
			EnemyMotion.scatter_crowd(crowd, enemy, "chaser", Vector3.RIGHT, Callable(), Color.RED, wreck)
		else:
			EnemyMotion.scatter(enemy, "chaser", Vector3.RIGHT, Callable(), 0.0, wreck)
		var own := _loose("LooseParts").size()
		var old := _loose("DeathScatter").size()
		var want := {"over the edge": 3, "in a crowd": 2, "with a crest": 4, "without parts": 0}
		t.check("%s: its own parts" % case, own == want[case] and (old == 0) == (want[case] > 0), "%d own, %d of the old kit" % [own, old])
		enemy.queue_free()
	await _frames(1.5)


func _crest() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, SphereMesh.new().get_mesh_arrays())
	return mesh


func _loose(holder: String) -> Array:
	var at := []
	for node in game.find_children(holder + "*", "Node3D", true, false):
		for piece in node.get_children():
			at.append(piece.global_position)
	return at


func _never_too_many() -> void:
	for i in OffShift.STANDING + 4:
		var enemy = game.combat.spawn_enemy("plated_brute", game.ctx.terrain.drop_point(ball.x + 10.0 + i, ball.z + 8.0, 1.5))
		await _frames(0.03)
		enemy.take_damage(99999.0)
	await _frames(1.0)
	t.check("only so many stand about", OffShift.standing(self).size() == OffShift.STANDING, str(OffShift.standing(self).size()))
	OffShift.clear(self)


# While it is swept up a piece gets smaller. Its foot stays down.
func _cleared_on_the_ground() -> void:
	var enemy = game.combat.spawn_enemy("lobber", game.ctx.terrain.drop_point(ball.x + 10.0, ball.z, 1.5))
	await _frames(0.1)
	enemy.take_damage(99999.0)
	var most := 0.0
	var seen := 0
	var whole := {}
	for i in ceili(5.0 * Engine.physics_ticks_per_second):
		await physics_frame
		for node in game.find_children("DeathScatter*", "Node3D", true, false) + game.find_children("LooseParts*", "Node3D", true, false):
			for piece in node.get_children():
				if not piece is Node3D or not piece.is_visible_in_tree():
					continue
				var id: int = piece.get_instance_id()
				var size: float = piece.basis.get_scale().x
				whole[id] = maxf(whole.get(id, 0.0), size)
				if size > whole[id] * 0.7 or size < whole[id] * 0.1:
					continue
				var box := AABB()
				for view in piece.find_children("*", "MeshInstance3D", true, false) + ([piece] if piece is MeshInstance3D else []):
					if view.mesh != null:
						var own: AABB = view.global_transform * view.get_aabb()
						box = own if not box.has_surface() else box.merge(own)
				var foot := box.position.y
				if T.plant_active("--plant-hover"):
					foot += box.size.y * 0.5 * (whole[id] / size - 1.0)
				var middle := box.get_center()
				most = maxf(most, foot - game.ctx.terrain.height(middle.x, middle.z))
				seen += 1
	print("cleared away: %d looks, at most %.2f m over the ground" % [seen, most])
	t.check("pieces were seen getting smaller", seen > 10, str(seen))
	t.check("a piece that is cleared away stays on the ground", most < 0.25, "%.2f m" % most)


func _light_parts() -> void:
	_ball_back()
	var rolled := false
	var most := 0
	for i in 14:
		var enemy = game.combat.spawn_enemy("chaser", game.ctx.terrain.drop_point(ball.x + 10.0 + (i % 5) * 2.0, ball.z - 8.0, 1.5))
		await _frames(0.03)
		enemy.take_damage(99999.0)
		most = maxi(most, EnemyMotion.live_parts())
	for i in ceili(Engine.physics_ticks_per_second * 0.9):
		await physics_frame
		most = maxi(most, EnemyMotion.live_parts())
	for node in game.find_children("LooseParts*", "Node3D", true, false):
		rolled = rolled or node.get_children().any(func(piece: Node) -> bool: return piece.has_meta("rim") and piece.is_visible_in_tree())
	t.check("a light machine leaves a wheel that rolls", rolled)
	t.check("loose parts keep to their number", most > 10 and most <= EnemyMotion.LIVE_PARTS, str(most))
	t.check("a light machine leaves nobody standing", OffShift.standing(self).is_empty())
	_ball_back()
	await _frames(4.0)
	t.check("the parts are swept up", EnemyMotion.live_parts() == 0, str(EnemyMotion.live_parts()))
