extends SceneTree
# The crew machines in assets/models/machines: what stands in the fight, that it changes nothing about
# the fight, what a hit and a far view make of it, and that its parts come off and come back.
# --plant-shifted sets every machine 5 mm aside in the middle of the fight it is compared in.

const Game := preload("res://src/game.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const InstanceBuffer := preload("res://src/core/instance_buffer.gd")
const Intent := preload("res://src/movement/intent.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const T := preload("res://tests/support/t.gd")

const NEAR_TRIANGLES := 10000
# The skin and the glass of its lamp.
const DRAWS := 2
# What the game lights on its own is one more: the clamps that say whether the armour would break.
const LIT_APART := {"plated_brute": 1}
const ANSWERS := {
	"chaser": ["gather", "crouch", "lean", "hop", "open", "stumble", "hang"],
	"lobber": ["wave", "hang"],
	"boom_tender": ["brace", "hang"],
	"hooker": ["wave", "hang"],
	"ramp_flipper": ["gather", "crouch", "lean", "hop", "open", "stumble", "hang"],
	"mag_trapper": ["wave", "hang"],
	"dispatcher": ["hang"],
	"foreman": ["hang"],
	"drill_crew": ["gather", "crouch", "lean", "hop", "open", "stumble", "hang"],
	"burrower": ["gather", "crouch", "open", "stumble", "hang"],
	"lamp_swarm": ["wave", "hang"],
	"prop_crew": ["gather", "crouch", "lean", "hop", "open", "stumble", "hang"],
	"line_cutter": ["stumble", "hang"],
	"anchor_crew": ["stumble", "dragged", "hang"],
	"kite_drone": ["stumble", "hang"],
	"ballast_heavy": ["stumble", "brace", "hang"],
	"gap_net": ["stumble", "hang"],
}

# Metres from the ball at which each starts a blow by itself.
const CLOSE := {"chaser": 8.0, "lobber": 15.0, "boom_tender": 8.0, "plated_brute": 5.0, "hooker": 15.0, "ramp_flipper": 15.0, "mag_trapper": 15.0, "dispatcher": 20.0, "foreman": 15.0, "drill_crew": 15.0, "burrower": 15.0, "lamp_swarm": 15.0, "prop_crew": 9.0, "line_cutter": 15.0, "anchor_crew": 12.0, "kite_drone": 15.0, "ballast_heavy": 6.0, "gap_net": 15.0}

# The longest of them, the boom tender, is 8.5 m from its middle to the tip.
const REACH := 9.0
const SLOPE := 14.0
const WHEEL_GAP := 0.05
# More than Combat.HORDE_NEAR_CAP: from there on a crowd saves on whoever is not nearest.
const CROWD := 28
const NEAR := 12
# Two fights are the same within this many metres and metres per second: the solver's last digits are nobody's to feel.
const SAME := 0.001

var _game
var _t := T.new("machine_bodies_test")


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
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
	var spawn: Vector3 = _game.ctx.terrain.spawn_point(1)
	_game.player.reset_to(_game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05))
	_game.player.body().freeze = true
	await _frames(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _spawn(kind: String, metres := 15.0) -> Enemy:
	var at: Vector3 = _game.player.ball_position() + Vector3(metres, 0.0, 0.0)
	var enemy = _game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(at.x, at.z, 2.1))
	for i in 90:
		if enemy.is_on_floor():
			break
		await _frames(1)
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	return enemy


# 0 is the warm light, 1 the red. A lamp that was never lit has no value yet.
func _red(enemy) -> float:
	var red = enemy.machine.skin.get_instance_shader_parameter("inst_lamp")
	return 0.0 if red == null else float(red)


func _until_windup(enemy, ticks: int) -> bool:
	for i in ticks:
		if enemy.attack_phase_now() == TelegraphRecord.PHASE_STARTUP:
			return true
		await physics_frame
	return false


func _run() -> void:
	# Without this nothing plays headless, and every machine would stand at rest.
	EnemyClips.headless = true
	_lamp_and_paint_apart()
	_a_part_is_one_draw()
	await _boot()
	for kind: String in MachineBody.BUILT:
		await _stands(kind)
		await _comes_apart(kind)
		await _answers(kind)
	for kind in ["chaser", "lobber"]:
		await _faces_alike(kind)
		await _stands_on_a_slope(kind)
		await _held_where_struck(kind)
	await _held_in_the_air()
	await _all_move()
	await _throw()
	await _interrupted()
	await _own_blows()
	await _armour_off()
	await _reduced_motion()
	_game.free()
	_game = null
	for kind: String in MachineBody.BUILT:
		await _same_fight(kind)
	quit(_t.verdict())


# Paint and lamp are two materials of one mesh, and the engine hands both the same row of values. If two of
# them share a place, a hit writes into the lamp and it burns red with nobody about to strike.
func _lamp_and_paint_apart() -> void:
	var places := {}
	var shared := []
	var numbered := RegEx.create_from_string("instance uniform \\w+ (\\w+)([^;]*);")
	for shader: Shader in [WornPaint.SHADER, WornPaint.LAMP]:
		for found in numbered.search_all(shader.code):
			var place := found.get_string(2).get_slice("instance_index(", 1).to_int() if found.get_string(2).contains("instance_index(") else -1
			if place < 0 or places.has(place):
				shared.append(found.get_string(1))
			places[place] = true
	_t.check("the lamp and the paint of a machine keep their values apart", places.size() >= 4 and shared.is_empty(), str(shared))


# The parts of a kind lie in one file that is never drawn whole, so its budget (class machine_parts) says
# nothing about what one of them costs in flight.
func _a_part_is_one_draw() -> void:
	var files := Array(ResourceLoader.list_directory(MachineBody.DIR)).filter(func(file: String) -> bool: return file.ends_with("_parts.glb"))
	var dear := []
	for file: String in files:
		var box := (load(MachineBody.DIR + file) as PackedScene).instantiate()
		for part: MeshInstance3D in box.find_children("*", "MeshInstance3D", true, false):
			if part.mesh.get_surface_count() > (2 if part.name == "look" else 1):
				dear.append("%s in %s" % [part.name, file])
		box.free()
	_t.check("a loose part is one draw, the head with its lamp two", files.size() >= MachineBody.BUILT.size() and dear.is_empty(), "%d files, too dear: %s" % [files.size(), dear])


func _stands(kind: String) -> void:
	var enemy := await _spawn(kind)
	var machine = enemy.machine
	if not _t.check("%s is a crew machine" % kind, machine != null):
		enemy.free()
		return
	var draws := 0
	var triangles := 0
	for part: MeshInstance3D in enemy.visual_root().find_children("*", "MeshInstance3D", true, false):
		if part.get_parent().name == "PlateCrack":
			continue
		# What it lays down in an attack is hidden while it carries its own. Its skin counts even while it is buried.
		if part != enemy.machine.skin and not part.is_visible_in_tree():
			continue
		draws += part.mesh.get_surface_count()
		triangles += part.mesh.get_faces().size() / 3
	_t.check("%s is one skinned mesh" % kind, draws <= DRAWS + int(LIT_APART.get(kind, 0)) and triangles > 1000 and triangles <= NEAR_TRIANGLES,
		"%d draws, %d triangles" % [draws, triangles])
	_t.eq("%s adds no body of its own to the physics" % kind, machine.find_children("*", "CollisionObject3D", true, false).size(), 0)
	_t.check("%s carries one warning lamp" % kind, machine.find_children("WarningLamp", "Node3D", true, false).size() == 1)
	var low := INF
	for point in machine.crowd_mesh(enemy.reaction_pivot).get_faces():
		low = minf(low, point.y)
	_t.near("%s stands on the ground its collider stands on" % kind, low, -enemy.half_height, 0.08)
	_t.check("%s is lit by a hit" % kind, enemy.shader_instances().has(machine.skin))
	enemy.flash()
	var flash = machine.skin.get_instance_shader_parameter("inst_flash_albedo")
	_t.check("%s whitens on the hit tick" % kind, flash is Color and flash.a > 0.0 or flash is Vector4 and flash.w > 0.0, str(flash))
	_t.check("%s keeps its place in the crowd's one draw" % kind,
		(enemy.leads_pack or kind in ["dispatcher", "foreman"]) if enemy.is_shadow_caster_kind()
		else _game.combat.horde_pool.has_dressing(kind))
	enemy.free()


func _comes_apart(kind: String) -> void:
	var enemy := await _spawn(kind)
	var machine = enemy.machine
	var whole: Array = machine.parts()
	var fallen := MachineBody.parts_scene(kind).instantiate()
	_t.check("%s has a scene with a mesh for each of its parts" % kind,
		whole.all(func(part): return fallen.find_child(part.name, true, false) is MeshInstance3D))
	fallen.free()
	_t.check("%s breaks into big parts, a tool among them" % kind,
		whole.size() >= 4 and whole.any(func(part): return part.tool), str(whole.map(func(part): return part.name)))
	var near := true
	for part in whole:
		near = near and (part.at.origin as Vector3).distance_to(enemy.global_position) < REACH
	_t.check("%s hands its parts over where they are" % kind, near)
	var tool: Dictionary = whole.filter(func(part): return part.tool)[0]
	var loose: Node3D = machine.take_off(tool.name)
	_t.check("%s gives up its tool once" % kind, loose != null and machine.take_off(tool.name) == null
		and machine.parts().size() < whole.size() and loose.transform.is_equal_approx(tool.at))
	if loose != null:
		loose.free()
	machine.settle()
	_t.eq("%s has everything again in its next life" % kind, machine.parts().size(), whole.size())
	enemy.free()


func _answers(kind: String) -> void:
	var enemy := await _spawn(kind)
	enemy.set_physics_process(false)
	var machine = enemy.machine
	var missing := []
	for pose: String in ANSWERS.get(kind, ["hang"]):
		if not machine.answer(pose):
			missing.append(pose)
	_t.check("%s has every pose it is asked for" % kind, missing.is_empty(), str(missing))
	_t.check("%s says so when it has no such pose" % kind, not machine.answer("no such pose"))
	machine.answer("")
	enemy.free()


# A blow holds the drawn machine for a moment while its body flies on, then the two are one again.
func _held_where_struck(kind: String) -> void:
	# Too far off to wind up: a wind-up is never held.
	var enemy := await _spawn(kind, 60.0)
	var pivot: Node3D = enemy.reaction_pivot
	var seat: Transform3D = pivot.global_transform.affine_inverse() * enemy.machine.get_parent().global_transform
	enemy.set_physics_process(false)
	enemy.machine.set_physics_process(false)
	# At rest it bobs, so it is drawn a little off its body's middle. A blow must not pull it there.
	pivot.position = Vector3.UP * 0.03
	var from := enemy.global_position
	var drawn := pivot.global_position
	enemy.machine.hold_contact(0.08)
	enemy.global_position = from + Vector3.RIGHT
	enemy.machine._physics_process(0.07)
	enemy.machine._physics_process(0.07)
	var held := pivot.global_position.distance_to(drawn)
	_t.check("%s is drawn where it was struck while its body flies on" % kind,
		held < 0.001 and is_equal_approx(enemy.global_position.x, from.x + 1.0), "%.3f m off" % held)
	enemy.machine._physics_process(0.01)
	var seat_now: Transform3D = pivot.global_transform.affine_inverse() * enemy.machine.get_parent().global_transform
	_t.check("%s has caught up with its body and sits in it as before" % kind,
		pivot.position.length() < 0.001 and seat_now.origin.distance_to(seat.origin) < 0.001,
		"%.3f m behind, seat moved %.3f m" % [pivot.position.length(), seat_now.origin.distance_to(seat.origin)])
	enemy.free()


# On a magnet or a perch it kicks and hangs as it is held. Let go, it stands as before.
func _held_in_the_air() -> void:
	_t.check("a kind without a machine has no parts scene", MachineBody.parts_scene("no such kind") == null)
	var enemy := await _spawn("chaser")
	var at := enemy.global_position + Vector3.UP * 8.0
	var lean := Basis(Vector3.BACK, deg_to_rad(25.0))
	var clips := {}
	for i in 90:
		enemy.hang(at, lean, 1.0 / Engine.physics_ticks_per_second)
		await physics_frame
		clips[enemy.machine.clip] = true
	_t.check("a held chaser kicks to both sides", clips.has("hang") and clips.has("hang" + MachineBody.LEFT), str(clips.keys()))
	_t.near("it leans as it is held", rad_to_deg(enemy.machine.global_basis.y.angle_to(lean.y)), 0.0, 1.0)
	enemy.unhang(Vector3.ZERO)
	await _frames(180)
	_t.check("let go, it no longer kicks", not String(enemy.machine.clip).begins_with("hang"), enemy.machine.clip)
	enemy.free()


# In the crowd's draw it looks the way its near body looks, so the change between the two does not show.
func _faces_alike(kind: String) -> void:
	var enemy := await _spawn(kind)
	await _frames(45)
	var near: Transform3D = enemy.machine.global_transform
	enemy.set_proxy_rendered(true)
	var crowd: InstanceBuffer = enemy.soa_proxy_buffer()
	if _t.check("%s goes into the crowd's draw" % kind, crowd != null):
		var far := crowd.pose(enemy.proxy_slot)
		var to_ball: Vector3 = (_game.player.ball_position() - enemy.global_position).normalized()
		var turned := Vector2(far.basis.z.x, far.basis.z.z).angle_to(Vector2(near.basis.z.x, near.basis.z.z))
		_t.near("%s faces the same way near and far" % kind, rad_to_deg(turned), 0.0, 3.0)
		_t.check("%s faces the ball from the crowd" % kind, -far.basis.z.dot(to_ball) > 0.9, str(-far.basis.z.dot(to_ball)))
	enemy.free()


# The collision body stays upright on a slope. What is drawn stands on it with every wheel.
func _stands_on_a_slope(kind: String) -> void:
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(90.0, 1.0, 90.0)
	shape.shape = box
	slab.add_child(shape)
	root.add_child(slab)
	var up := Vector3.UP.rotated(Vector3.BACK, deg_to_rad(SLOPE))
	var top: Vector3 = _game.player.ball_position() + Vector3(20.0, 60.0, 0.0)
	slab.global_transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(SLOPE)), top - up * 0.5)
	var enemy = _game.combat.spawn_enemy(kind, top + Vector3.UP * 3.0)
	for i in 120:
		if enemy.is_on_floor():
			break
		await physics_frame
	await _frames(45)
	var row := MachineBody.stock(kind)
	var bones: Skeleton3D = enemy.machine.skeleton
	var off := []
	for i in row.names.size():
		if row.rolls[i] > 0.0:
			var hub := bones.global_transform * bones.get_bone_global_pose(bones.find_bone(row.names[i])).origin
			off.append(snappedf((hub - top).dot(up) - row.rolls[i], 0.001))
	_t.check("%s has all its wheels on a slope of %d degrees" % [kind, SLOPE],
		enemy.is_on_floor() and off.size() >= 4 and off.all(func(gap): return absf(gap) < WHEEL_GAP), "metres off the ground: %s" % [off])
	if kind == "lobber":
		await _throws_onto_its_mark(enemy)
	enemy.free()
	slab.free()


# The tilt moves the bucket, never the place it warns of.
func _throws_onto_its_mark(lobber) -> void:
	var shells := []
	for i in 900:
		await physics_frame
		shells = get_nodes_in_group("enemy_shot").filter(func(shot): return shot.lobber == lobber)
		if not shells.is_empty():
			break
	if not _t.check("the lobber throws from the slope", not shells.is_empty() and lobber.machine.global_basis.y.angle_to(Vector3.UP) > deg_to_rad(SLOPE - 2.0)):
		return
	var shell = shells[0]
	var mark: Vector3 = shell.ring.center
	var fell := [Vector3.INF]
	shell.exploded.connect(func(_at: Vector3, _radius: float, _hit: bool): fell[0] = shell.global_position)
	for i in 600:
		if fell[0].is_finite():
			break
		await physics_frame
	_t.check("its stones come down on the mark", fell[0].distance_to(mark) < 0.3, "%.2f m off" % fell[0].distance_to(mark))


# In a big fight every machine that is drawn whole plays its poses, not only the nearest few.
func _all_move() -> void:
	var ball: Vector3 = _game.player.ball_position()
	var near: Array[Enemy] = []
	for i in CROWD:
		var close := i < NEAR
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / (NEAR if close else CROWD - NEAR))
		var at := ball + way * (22.0 if close else 34.0)
		var enemy: Enemy = _game.combat.spawn_enemy("lobber", _game.ctx.terrain.drop_point(at.x, at.z, 2.1))
		if close:
			near.append(enemy)
	await _frames(30)
	for enemy in near:
		enemy.machine.answer("wave")
	var still := near.duplicate()
	for i in 90:
		await physics_frame
		still = still.filter(func(enemy): return enemy.machine.clip == "rest")
	_t.check("the nearest %d of %d are drawn whole" % [NEAR, CROWD], near.all(func(enemy): return not enemy.is_proxy_rendered()))
	_t.check("all of them take up a new pose within a second", still.is_empty(), "%d stood frozen" % still.size())
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


# The stones lie in the bucket until the blow, leave from its mouth at the top of the swing and are
# loaded again before the next one.
func _throw() -> void:
	var enemy = await _spawn("lobber")
	var machine = enemy.machine
	var ready := true
	var top := 0.0
	var red := 0.0
	for i in 600:
		await physics_frame
		if enemy.shots > 0:
			break
		ready = ready and machine.parts().any(func(part): return part.name == "load")
		red = maxf(red, _red(enemy))
	top = enemy.muzzle_point().y - (enemy.global_position.y - enemy.half_height)
	var bucket: Node3D = machine.skeleton.find_child("Muzzle", true, false)
	_t.check("the stones lie in the bucket until it throws", ready and enemy.shots == 1)
	_t.check("the lamp is red before the throw", red > 0.99, str(red))
	_t.check("they leave from high up", top > 4.0, "%.2f m above its wheels" % top)
	_t.check("they leave from the bucket", bucket != null and bucket.global_position.distance_to(enemy.muzzle_point()) < 0.6,
		"%.2f m apart" % (bucket.global_position.distance_to(enemy.muzzle_point()) if bucket != null else INF))
	_t.check("the bucket is empty after it", not machine.parts().any(func(part): return part.name == "load"))
	var warned := await _until_windup(enemy, 600)
	_t.check("it is loaded again when the next warning begins", warned and machine.parts().any(func(part): return part.name == "load"))
	enemy.free()


# A blow that is broken off leaves neither the pose nor the red lamp standing.
func _interrupted() -> void:
	for kind in ["chaser", "lobber"]:
		var enemy = await _spawn(kind, CLOSE[kind])
		await _until_windup(enemy, 600)
		await _frames(24)
		_t.eq("%s is winding up" % kind, enemy.machine.clip, "windup")
		enemy.break_attack()
		await _frames(45)
		_t.check("%s drops the wind-up and the red with it" % kind,
			enemy.machine.clip != "windup" and _red(enemy) < 0.01,
			"%s, lamp %s" % [enemy.machine.clip, _red(enemy)])
		enemy.free()


# The plated brute shows which of its blows is coming, and ends each in its own pose. Its hurl needs a ball on a
# line in the air and is not covered here.
func _own_blows() -> void:
	for blow in ["windup", "charge"]:
		var brute = await _spawn("plated_brute", 14.0 if blow == "charge" else CLOSE.plated_brute)
		# A slam that has landed readies the charge.
		if blow == "charge":
			brute.trigger_live()
		await _until_windup(brute, 600)
		var seen := {}
		var red := false
		for i in 3 * Engine.physics_ticks_per_second:
			await physics_frame
			seen[brute.machine.clip] = true
			red = red or brute.machine.clip == blow and _red(brute) > 0.99
			if seen.has("spent"):
				break
		var others := MachineBody.BLOWS.keys().filter(func(other: String) -> bool: return other != blow and seen.has(other))
		_t.check("the brute's %s has its own wind-up and its own blow" % blow,
			seen.has(blow) and seen.has(MachineBody.BLOWS[blow]) and red and others.is_empty(), str(seen.keys()))
		brute.free()


# The stoplogs and their clamps go together and are back in its next life.
func _armour_off() -> void:
	var brute = await _spawn("plated_brute", 40.0)
	var clamps := brute.find_child("BrutePlates", true, false) as MeshInstance3D
	var whole: int = brute.machine.parts().size()
	var worn := clamps.is_visible_in_tree()
	brute.strip_plate()
	var flying: Array = _game.find_children("LooseParts*", "Node3D", true, false).map(func(node: Node) -> int: return node.get_child_count())
	_t.check("a brute's armour comes off whole", worn and not clamps.is_visible_in_tree()
		and brute.machine.parts().size() == whole - brute.LOGS.size() and flying == [brute.LOGS.size()], "%d parts left of %d, flying %s" % [brute.machine.parts().size(), whole, flying])
	brute.machine.settle()
	_t.check("and is on again in its next life", clamps.is_visible_in_tree() and brute.machine.parts().size() == whole)
	brute.free()


# Nothing trembles or sways at rest with reduced motion.
func _reduced_motion() -> void:
	var before := EnemyMotion.motion_scale
	EnemyMotion.motion_scale = 0.0
	var enemy = await _spawn("lobber")
	await _frames(60)
	var bone: int = enemy.machine.skeleton.find_bone("LobberBucket")
	var at: Transform3D = enemy.machine.skeleton.get_bone_global_pose(bone)
	var moved := 0.0
	for i in 30:
		await physics_frame
		moved = maxf(moved, enemy.machine.skeleton.get_bone_global_pose(bone).origin.distance_to(at.origin))
	_t.check("reduced motion rests still", enemy.machine.clip == "rest" and moved < 0.001, "%s, %.4f m" % [enemy.machine.clip, moved])
	EnemyMotion.motion_scale = before
	enemy.free()


# Numbers and places within SAME of each other, everything else exactly.
static func _alike(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	match typeof(a):
		TYPE_FLOAT:
			return absf(a - b) <= SAME
		TYPE_VECTOR3:
			return a.distance_to(b) <= SAME
		TYPE_TRANSFORM3D:
			return range(3).all(func(axis: int) -> bool: return a.basis[axis].distance_to(b.basis[axis]) <= SAME) and a.origin.distance_to(b.origin) <= SAME
		TYPE_ARRAY:
			return a.size() == b.size() and range(a.size()).all(func(i: int) -> bool: return _alike(a[i], b[i]))
		TYPE_DICTIONARY:
			return a.keys() == b.keys() and a.keys().all(func(key: Variant) -> bool: return _alike(a[key], b[key]))
	return a == b


# The same seconds with the machine and with the body it replaced: the fight must not know the difference.
func _same_fight(kind: String) -> void:
	var traces := []
	for on in [true, false]:
		MachineBody.enabled = on
		await _boot()
		var enemy = await _spawn(kind, CLOSE[kind])
		var ally: Enemy = null
		if kind == "foreman":
			ally = await _spawn("chaser", CLOSE[kind] + 4.0)
			ally.hp = ally.max_hp * 0.25
			ally.set_physics_process(false)
		elif kind in ["burrower", "prop_crew"]:
			_game.player.body().freeze = false
			await _frames(6)
		elif kind == "ballast_heavy":
			# It leaves for the rim of its island, out of reach, unless it strikes first.
			enemy.prime_attack()
		var shape: CollisionShape3D = enemy.find_children("*", "CollisionShape3D", true, false)[0]
		var trace := []
		for frame in 600:
			if on and frame == 200 and T.plant_active("--plant-shifted"):
				enemy.global_position.x += 0.005
			if frame == 400:
				enemy.knock(Vector3.RIGHT, 14.0)
			await physics_frame
			var warning = enemy.telegraph()
			trace.append([enemy.global_position, enemy.velocity, shape.global_transform, enemy.collision_layer, enemy.collision_mask,
				{} if warning == null else warning.descriptor(), enemy.attack_phase_now(), enemy.attack_progress(), enemy.radius,
				enemy.half_height, enemy.weight])
		traces.append(trace)
		_game.free()
		_game = null
	MachineBody.enabled = true
	_t.check("%s attacked while it was watched" % kind,
		traces[0].any(func(tick): return tick[6] == TelegraphRecord.PHASE_STARTUP or not (tick[5] as Dictionary).is_empty()))
	var first := -1
	for frame in traces[0].size():
		if not _alike(traces[0][frame], traces[1][frame]):
			first = frame
			break
	_t.check("%s fights as the body it replaced" % kind, first < 0,
		"" if first < 0 else "tick %d: %s versus %s" % [first, traces[0][first], traces[1][first]])
