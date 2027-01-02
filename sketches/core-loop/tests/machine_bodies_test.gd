# smoke: solo fixed-fps=60 (every wait is counted in physics frames)
extends SceneTree
# guards: src/combat/dispatcher.gd _build_tool
# guards: src/combat/lobber.gd _step_attack proxy_transform setup
# guards: src/combat/horde_skin.gd capture
# guards: src/presentation/machine_body.gd built
# The crew machines in assets/models/machines: what stands in the fight, that it changes nothing about
# the fight, what a hit and a far view make of it, and that its parts come off and come back.

const Game := preload("res://src/game.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const InstanceBuffer := preload("res://src/core/instance_buffer.gd")
const Intent := preload("res://src/movement/intent.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const LineCutter := preload("res://src/combat/line_cutter.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const AnchorCrew := preload("res://src/combat/anchor_crew.gd")
const GapNet := preload("res://src/combat/gap_net.gd")
const BallastHeavy := preload("res://src/combat/ballast_heavy.gd")
const KiteDrone := preload("res://src/combat/kite_drone.gd")
const AnchorChain := preload("res://src/combat/anchor_chain.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const T := preload("res://tests/support/t.gd")
const Shares := preload("res://tests/support/shares.gd")

# The kinds whose fight each file plays twice. This one plays everything else.
const SHARES := {
	"machine_bodies_test": [],
	"machine_bodies_fight_test": ["chaser", "lobber", "hooker", "ramp_flipper", "mag_trapper", "dispatcher", "foreman", "drill_crew", "line_cutter"],
	"machine_bodies_fight_late_test": ["burrower", "lamp_swarm", "prop_crew", "pit_jaw", "tail_loader", "toller", "pourer", "powder_car", "kite_drone", "anchor_crew"],
	"machine_bodies_fight_last_test": ["gap_net", "ballast_heavy"],
}

const NEAR_TRIANGLES := 10000
# The skin and the glass of its lamp.
const DRAWS := 2
# What lies level in its pot cannot turn with the pot, so that is a mesh of its own.
const ONE_MORE_DRAW := ["pourer"]
const ANSWERS := {
	"chaser": ["gather", "crouch", "lean", "hop", "open", "stumble", "hang"],
	"lobber": ["wave", "hang"],
	"hooker": ["wave", "hang"],
	"ramp_flipper": ["gather", "crouch", "lean", "hop", "open", "stumble", "hang"],
	"mag_trapper": ["wave", "hang"],
	"dispatcher": ["hang"],
	"foreman": ["hang"],
	"drill_crew": ["gather", "crouch", "lean", "hop", "open", "stumble", "hang"],
	"burrower": ["gather", "crouch", "open", "stumble", "hang"],
	"lamp_swarm": ["wave", "hang"],
	"prop_crew": ["gather", "crouch", "lean", "hop", "open", "stumble", "hang"],
	"pit_jaw": ["spent", "stumble", "hang"],
	"line_cutter": ["wave", "hang"],
	"kite_drone": ["wave", "hang"],
	"anchor_crew": ["wave", "hang"],
	"gap_net": ["wave", "hang"],
	"ballast_heavy": ["wave", "hang"],
}

# Metres from the ball at which each starts a blow by itself.
const CLOSE := {"chaser": 8.0, "lobber": 15.0, "hooker": 15.0, "ramp_flipper": 15.0, "mag_trapper": 15.0, "dispatcher": 20.0, "foreman": 15.0, "drill_crew": 15.0, "burrower": 15.0, "lamp_swarm": 15.0, "prop_crew": 9.0, "pit_jaw": 9.0, "tail_loader": 15.0, "toller": 15.0, "pourer": 15.0, "powder_car": 15.0, "line_cutter": 20.0, "kite_drone": 15.0, "anchor_crew": 14.0, "gap_net": 12.0, "ballast_heavy": 7.0}

# The longest of them, the boom tender, is 8.5 m from its middle to the tip.
const REACH := 9.0
const SLOPE := 14.0
const WHEEL_GAP := 0.05
# More than Combat.HORDE_NEAR_CAP: from there on a crowd saves on whoever is not nearest.
const CROWD := 28
const NEAR := 12


# Flat ground: on the slice's slope a ball rolls off, and a jaw goes for one that lies still.
class YardGame extends Game:
	func _chosen_table() -> Variant:
		return YardTable


# So far the mast goes to and fro in all while the chain comes home, in radians.
const MAST_WORKS := 1.0
var _game
var _t := T.new(Shares.suite(self))


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot(flat := false) -> void:
	_game = YardGame.new() if flat else Game.new()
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
	var fights: Array = SHARES.get(Shares.suite(self), [])
	if fights.is_empty():
		Shares.check_whole(_t, SHARES, MachineBody.BUILT)
		await _bodies()
	for kind: String in fights:
		await _same_fight(kind)
	quit(_t.verdict())


func _bodies() -> void:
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
	await _throws_its_disc()
	await _big_one_throws_no_bigger_disc()
	await _throws_a_line_and_reloads()
	await _sails_on_the_wind()
	await _crest_sits_on_it()
	await _drops_like_a_dart()
	await _net_mast_warns_the_ball()
	await _whirls_and_casts_its_anchor(false)
	await _whirls_and_casts_its_anchor(true)
	await _anchor_falls_back_when_broken_off()
	await _slab_goes_over_its_head("counter_tug")
	await _interrupted()
	await _reduced_motion()
	var park: Node = _game
	park.free()
	# Where there is an edge to go to it walks off before it slams, and where there is none it never pulls.
	await _boot(true)
	await _slab_goes_over_its_head("slam")
	_game.free()
	_game = null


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
		# What it lays down in an attack is hidden while it carries its own. Its skin counts even while it is buried.
		if part != enemy.machine.skin and not part.is_visible_in_tree():
			continue
		draws += part.mesh.get_surface_count()
		triangles += part.mesh.get_faces().size() / 3
	_t.check("%s is one skinned mesh" % kind, draws <= DRAWS + int(kind in ONE_MORE_DRAW) and triangles > 1000 and triangles <= NEAR_TRIANGLES,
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
	var crowd: Array[Enemy] = []
	for i in CROWD:
		var close := i < NEAR
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / (NEAR if close else CROWD - NEAR))
		var at := ball + way * (22.0 if close else 34.0)
		crowd.append(_game.combat.spawn_enemy("lobber", _game.ctx.terrain.drop_point(at.x, at.z, 2.1)))
	await _frames(30)
	# Too steep a place sets a machine down further off, so the nearest are counted where they stand.
	ball = _game.player.ball_position()
	crowd.sort_custom(func(a, b): return a.global_position.distance_squared_to(ball) < b.global_position.distance_squared_to(ball))
	var near := crowd.slice(0, NEAR)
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


# The disc lies flat until the warning, then turns its face to the ball. While it flies the arm is empty and stays out.
func _throws_its_disc() -> void:
	var enemy: LineCutter = await _spawn("line_cutter", CLOSE.line_cutter)
	enemy.next_attack = "boomerang"
	var machine: MachineBody = enemy.machine
	var bone := machine.skeleton.find_bone("CutterDisc")
	var ball: Vector3 = _ball_at()
	var to_ball := (ball - enemy.global_position).normalized()
	var faced := {"rest": 0.0, "windup": 0.0}
	var kept := true
	var red := 0.0
	var flew := 0
	var doubled := 0
	var launched := INF
	var shown := INF
	var hop := INF
	for i in 480:
		await physics_frame
		if enemy.flying_disc() != null:
			if flew == 0:
				launched = machine.to_local(machine.mouth()).distance_to(Vector3.UP * (enemy.half_height + LineCutter.HEIGHT))
			flew += 1
			shown = minf(shown, enemy.flying_disc().global_basis.y.normalized().dot(to_ball))
			doubled += int(machine.shows_load() or (flew > 3 and machine.clip != ("release" if enemy.returning_disc else "strike")))
		elif flew > 0:
			# On a slope the machine leans and the flight does not, so this too is measured as it stands.
			hop = machine.to_local(machine.load_spot().origin).distance_to(Vector3.UP * (enemy.half_height + LineCutter.HEIGHT))
			break
		else:
			kept = kept and machine.shows_load()
			if faced.has(machine.clip):
				# Up as the model has it: the bone itself lies over at rest.
				var up := machine.skeleton.get_bone_global_rest(bone).basis.inverse() * Vector3.UP
				var normal := ((machine.skeleton.global_transform * machine.skeleton.get_bone_global_pose(bone)).basis * up).normalized()
				faced[machine.clip] = maxf(float(faced[machine.clip]), absf(normal.dot(to_ball)))
			red = maxf(red, _red(enemy))
	_says("the cutter's disc lies on its arm until it throws", kept and flew > 30, "%d ticks in the air" % flew)
	_says("it turns its face to the ball in the warning", float(faced.windup) > 0.8 and float(faced.rest) < 0.4, str(faced))
	_says("the lamp is red before the cutter throws", red > 0.99, str(red))
	_says("in the air it shows the ball its face", flew > 0 and shown > 0.6, "%.2f" % shown)
	_says("the arm lets go where the throw begins", launched < 0.25, "%.2f m off" % launched)
	_says("while it flies there is no second one on the arm", doubled == 0, "%d ticks" % doubled)
	_says("it comes home to an arm held up for it", hop < 0.4, "%.2f m from the air to the arm" % hop)
	_says("the disc that came home lies on the arm again", machine.shows_load())
	enemy.free()


# The disc of a machine that leads a pack is as big in the air as on its arm.
func _big_one_throws_no_bigger_disc() -> void:
	var enemy: LineCutter = await _spawn("line_cutter", CLOSE.line_cutter)
	enemy.take_rank({"size": 1.4})
	enemy.next_attack = "boomerang"
	var size := 0.0
	for i in 480:
		await physics_frame
		if enemy.flying_disc() != null:
			size = enemy.flying_disc().global_basis.get_scale().x
			break
	_says("a leader's disc is as big in the air as on its arm", absf(size - 1.4) < 0.01, "%.2f" % size)
	enemy.free()


# The throw that does not come back: the disc turns ever faster in the warning, the blow is held while it flies, and the
# arm stays empty until it takes a new one.
func _throws_a_line_and_reloads() -> void:
	var enemy: LineCutter = await _spawn("line_cutter", CLOSE.line_cutter)
	var machine: MachineBody = enemy.machine
	enemy.next_attack = "line"
	var spun := 0.0
	var flew := 0
	var held := 0
	var empty := 0
	for i in 480:
		enemy.target.player.kit.hooked = flew == 0
		await physics_frame
		if machine.clip == "windup":
			spun = maxf(spun, machine.spun())
		if enemy.flying_disc() != null:
			flew += 1
			held += int(machine.clip == "strike")
		elif flew > 0:
			if machine.shows_load():
				break
			empty += 1
	_says("the disc turns in the warning", spun > 1.0, "%.1f" % spun)
	_says("the cutter holds the blow while its disc flies", flew > 30 and held >= flew - 2, "%d of %d ticks" % [held, flew])
	_says("then its arm is empty for a while, and has a new one", empty > 30 and machine.shows_load(), "%d ticks" % empty)
	enemy.free()


func _sails_on_the_wind() -> void:
	var enemy: KiteDrone = await _spawn("kite_drone", CLOSE.kite_drone)
	var machine: MachineBody = enemy.machine
	var swing := {"KiteWingR": 0.0, "KiteTail1": 0.0}
	var from := {}
	for i in 60:
		await physics_frame
		if machine.clip != "rest":
			from.clear()
			continue
		for part: String in swing:
			var turn := machine.skeleton.get_bone_pose_rotation(machine.skeleton.find_bone(part))
			if not from.has(part):
				from[part] = turn
			var first: Quaternion = from[part]
			swing[part] = maxf(float(swing[part]), first.angle_to(turn))
	_says("the kite's wings beat and its tail waves", float(swing.KiteWingR) > 0.05 and float(swing.KiteTail1) > 0.1, str(swing))
	enemy.bank = 0.4
	await physics_frame
	await physics_frame
	_says("it lies over in a turn", machine.bank < -0.2, "%.2f" % machine.bank)
	enemy.free()


func _crest_sits_on_it() -> void:
	for kind: String in ["line_cutter", "kite_drone", "anchor_crew", "gap_net", "ballast_heavy"]:
		var enemy := await _spawn(kind)
		var seat := EliteAffixes.mount_y_for(kind, enemy.half_height)
		var crest := Vector3.UP * seat
		var up := Vector3.UP
		var gap := INF
		var machine: MachineBody = enemy.machine
		var on_bone := EliteAffixes.mount_bone_for(kind)
		if on_bone != "":
			var riding := machine.bone_mount_transform(on_bone, seat, enemy.half_height)
			crest = riding * (Vector3.UP * (seat + enemy.half_height))
			up = riding.basis.y
		var faces := machine.crowd_mesh(enemy.reaction_pivot as Node3D).get_faces()
		for i in range(0, faces.size(), 3):
			var hit: Variant = Geometry3D.segment_intersects_triangle(crest + up * 0.5, crest - up * 3.0, faces[i], faces[i + 1], faces[i + 2])
			if hit is Vector3:
				var spot: Vector3 = hit
				gap = minf(gap, (crest - spot).dot(up))
		_says("the elite crest of the %s stands on it" % kind, absf(gap) < 0.22, "%.2f m above it" % gap)
		enemy.free()


# The wings stand up for the warning and lie back for the drop. That is all one sees of it against the sky.
func _drops_like_a_dart() -> void:
	var enemy: KiteDrone = await _spawn("kite_drone", CLOSE.kite_drone)
	var machine: MachineBody = enemy.machine
	var wing := machine.skeleton.find_bone("KiteWingR")
	var level := machine.skeleton.get_bone_global_pose(wing).basis.x
	var high := 0.0
	var drop := 0
	var dart := 0
	var seen := 0.0
	for i in 480:
		await physics_frame
		if machine.clip == "windup":
			high = maxf(high, rad_to_deg(level.angle_to(machine.skeleton.get_bone_global_pose(wing).basis.x)))
		if enemy.state_name() == "live":
			drop += 1
			dart += int(machine.clip == "strike")
			if drop == 20:
				var ball: Vector3 = _ball_at()
				var back := ((ball - enemy.global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
				seen = _lamp_seen(machine, ball + back * 9.0 + Vector3.UP * 4.0)
		elif drop > 0:
			break
	_says("the kite puts its wings up before it drops", high > 45.0, "%.0f degrees" % high)
	_says("it is a dart for as long as it drops", drop > 30 and dart >= drop - 2, "%d of %d ticks" % [dart, drop])
	_says("the one it drops on still sees its red lamp", seen > 0.6, "%.0f%% of the glass" % (seen * 100.0))
	enemy.free()


# Of the lamp glass that faces the eye, how much no other face of the posed skin covers, by area.
func _lamp_seen(machine: MachineBody, eye: Vector3) -> float:
	var body: MeshInstance3D = machine.skin
	var bones := machine.skeleton
	var faces := PackedVector3Array()
	var glass: Array[int] = []
	for surface in body.mesh.get_surface_count():
		var arrays := body.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		@warning_ignore("integer_division")
		var each := joints.size() / verts.size()
		var posed := PackedVector3Array()
		for i in verts.size():
			var bind := joints[i * each]
			var bone := body.skin.get_bind_bone(bind)
			if bone < 0:
				bone = bones.find_bone(body.skin.get_bind_name(bind))
			@warning_ignore("return_value_discarded")
			posed.append(bones.global_transform * (bones.get_bone_global_pose(bone) * (body.skin.get_bind_pose(bind) * verts[i])))
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			if body.get_active_material(surface) == WornPaint.glass() and faces.size() % 3 == 0:
				glass.append(faces.size())
			@warning_ignore("return_value_discarded")
			faces.append(posed[i])
	var facing := 0.0
	var clear := 0.0
	for g in glass:
		var across := (faces[g + 2] - faces[g]).cross(faces[g + 1] - faces[g])
		var middle := (faces[g] + faces[g + 1] + faces[g + 2]) / 3.0
		var area := across.dot((eye - middle).normalized())
		if area <= 0.0:
			continue
		facing += area
		var from := middle.move_toward(eye, 0.002)
		var covered := false
		for i in range(0, faces.size(), 3):
			if Geometry3D.segment_intersects_triangle(from, eye, faces[i], faces[i + 1], faces[i + 2]) != null:
				covered = true
				break
		if not covered:
			clear += area
	return clear / maxf(facing, 0.000001)


# The anchor goes round over the mast in the warning, faster and faster, and leaves in the tick of the blow. It flies down
# the lane, or to the ball, and comes home on its chain before the machine goes back to rest.
func _whirls_and_casts_its_anchor(hits: bool) -> void:
	var name_of := "on a ball" if hits else "past a ball"
	var enemy: AnchorCrew = await _spawn("anchor_crew", CLOSE.anchor_crew)
	var machine: MachineBody = enemy.machine
	var hang := machine.skeleton.find_bone("AnchorChain")
	var iron := machine.skeleton.find_bone("AnchorIron")
	var mast := machine.skeleton.find_bone("AnchorMast")
	var bowed := 0.0
	var worked := 0.0
	var rest_side := (machine.skeleton.get_bone_global_pose(iron).origin - machine.skeleton.get_bone_global_pose(hang).origin).normalized()
	var high := -INF
	var early := 0.0
	var late := 0.0
	var kept := true
	var before := 0.0
	var gap := INF
	var farthest := 0.0
	var out := 0
	var doubled := 0
	var jump := 0.0
	var spot := Vector3.INF
	var hung := Vector3.INF
	var ball := _ball_at()
	if hits:
		enemy.prime_attack()
	for i in 480:
		await physics_frame
		if enemy.attack_phase_now() == TelegraphRecord.PHASE_STARTUP:
			if not hits and enemy.attack_progress() > 0.5:
				_move_ball(ball + Vector3(0.0, 0.0, 9.0))
			kept = kept and machine.shows_load()
			hung = machine.load_spot().origin
			var turned := machine.whirled() - before
			before = machine.whirled()
			if enemy.attack_progress() < 0.3:
				early = maxf(early, turned)
			else:
				late = maxf(late, turned)
			high = maxf(high, machine.skeleton.get_bone_global_pose(iron).origin.y)
		elif enemy.chain().is_out():
			var now := enemy.chain().anchor_spot()
			if out == 0:
				gap = now.distance_to(hung)
			else:
				jump = maxf(jump, now.distance_to(spot))
			spot = now
			out += 1
			doubled += int(machine.shows_load())
			farthest = maxf(farthest, now.distance_to(enemy.global_position))
			var bow := machine.skeleton.get_bone_global_pose(mast).basis.y.angle_to(Vector3.UP)
			worked += absf(bow - bowed) if out > 45 else 0.0
			bowed = bow
		elif out > 0:
			break
	_says("the anchor hangs at its side until the warning, %s" % name_of, rest_side.y < -0.95, str(rest_side))
	_says("it goes round over the mast, faster and faster, %s" % name_of, kept and high > 4.0 and late > early * 2.0, "%.1f m up, %.2f then %.2f rad a tick" % [high, early, late])
	_says("it leaves from where it was, %s" % name_of, gap < 2.0, "%.2f m off" % gap)
	_says("it flies %s" % ("to the ball" if hits else "down the lane"), farthest > (10.0 if hits else 15.0) and jump < 3.0, "%.1f m, at most %.1f m a tick" % [farthest, jump])
	_says("the mast works to and fro as it hauls, %s" % name_of, worked > MAST_WORKS, "%.2f rad in all" % worked)
	_says("it is wound home and never drawn twice, %s" % name_of, out > 45 and out < 200 and doubled == 0 and machine.shows_load(), "%d ticks, twice in %d" % [out, doubled])
	_move_ball(ball)
	enemy.free()


# The net machine stands where it stands. Its mast turns both arms to the ball, puts them up for the warning and holds
# them level while the net is live, and its flywheel runs all that time. The net's stay ends at the mast head throughout.
func _net_mast_warns_the_ball() -> void:
	var enemy: GapNet = await _spawn("gap_net", CLOSE.gap_net)
	var machine: MachineBody = enemy.machine
	var left := machine.skeleton.find_bone("NetArmL")
	var right := machine.skeleton.find_bone("NetArmR")
	var wheel := machine.skeleton.find_bone("NetFlywheel")
	var mast := machine.skeleton.find_bone("NetMast")
	var loose := 0.0
	var high := -INF
	var across := 1.0
	var level := 0.0
	var slowest := INF
	var turned := Quaternion.IDENTITY
	var live := 0
	for i in 480:
		await physics_frame
		var frame := machine.skeleton.global_transform
		# The arms are built level, so each one's own X points along it.
		var arm_l: Vector3 = -(frame.basis * machine.skeleton.get_bone_global_pose(left).basis.x).normalized()
		var arm_r: Vector3 = (frame.basis * machine.skeleton.get_bone_global_pose(right).basis.x).normalized()
		var spun := machine.skeleton.get_bone_pose_rotation(wheel)
		if i > 5:
			var stay: MeshInstance3D = enemy.nets[0]["stay"]
			var foot: Vector3 = stay.global_transform * Vector3(0.0, -stay.mesh.get_aabb().size.y * 0.5, 0.0)
			loose = maxf(loose, foot.distance_to(machine.socket_at("Muzzle")))
		if enemy.phase == enemy.Phase.WARN and enemy.attack_progress() > 0.8:
			high = maxf(high, minf(arm_l.y, arm_r.y))
			var span := arm_r - arm_l
			var to_ball := _ball_at() - enemy.global_position
			span.y = 0.0
			to_ball.y = 0.0
			across = minf(across, 1.0 - absf(span.normalized().dot(to_ball.normalized())))
		elif machine.clip == "strike":
			live += 1
			if live > 60:
				# Square to its mast, for it may stand on a slope.
				var up := machine.socket_at("Muzzle").direction_to(frame * machine.skeleton.get_bone_global_pose(mast).origin)
				level = maxf(level, maxf(absf(arm_l.dot(up)), absf(arm_r.dot(up))))
				slowest = minf(slowest, turned.angle_to(spun))
		elif live > 0:
			break
		turned = spun
	_says("the net machine puts both arms up to warn", high > 0.75, "%.2f of their length up" % high)
	_says("it shows them to the ball, not their ends", across > 0.9, "%.2f" % across)
	_says("its arms lie level while the net is live", live > 100 and level < 0.25, "%d ticks, at most %.2f off level" % [live, level])
	_says("its flywheel runs as long as the net is live", slowest > 0.25, "%.2f rad a tick" % slowest)
	_says("the stay of the net ends at the mast head", loose < 0.3, "%.2f m off" % loose)
	enemy.free()


# The slab is the warning of the slam. The pull on its line must not look like one.
func _slab_goes_over_its_head(attack: String) -> void:
	var enemy := await _spawn("ballast_heavy", 6.5 if attack == "slam" else 12.0) as BallastHeavy
	var machine: MachineBody = enemy.machine
	var slab := machine.skeleton.find_bone("BallastSlab")
	var home := machine.skeleton.get_bone_pose_position(slab).z
	enemy.next_attack = attack
	var up := 0.0
	var fallen := INF
	var slumped := 0
	var upright := 0
	var tugs := false
	for i in 590:
		await physics_frame
		var high := machine.skeleton.get_bone_pose_position(slab).z - home
		if enemy.phase == enemy.Phase.WARN:
			tugs = enemy.warn_seconds == BallastHeavy.TUG_WARN
			up = maxf(up, high)
		elif enemy.spent():
			fallen = minf(fallen, high)
			if machine.clip in ["strike", "spent"]:
				slumped += 1
			else:
				upright += 1
		elif fallen < INF:
			break
		elif up > 0.0 and attack == "counter_tug" and enemy.phase != enemy.Phase.WARN and i > 300:
			break
	if attack == "slam":
		_says("the ballast heavy lifts its slab over its own head to warn", up > 2.0, "%.2f m" % up)
		_says("the slab is home again when it has slammed", fallen < 0.1, "%.2f m up" % fallen)
		_says("it lies slumped for as long as it is open", slumped > 60 and upright == 0, "%d ticks, %d of them upright" % [slumped + upright, upright])
	else:
		_says("it leaves the slab where it is to pull", tugs and up < 0.2, "%.2f m, tug %s" % [up, tugs])
	enemy.free()


# A warning that is broken off lets the anchor fall. It ends up hanging at its side, without a jump on the way.
func _anchor_falls_back_when_broken_off() -> void:
	_says("a link that reaches past the mast is not thrown up", AnchorChain.droop(0.5, 1.0) == 1.0 and AnchorChain.droop(4.0, 1.0) >= 0.0, "%.1f m down" % AnchorChain.droop(4.0, 1.0))
	var enemy: AnchorCrew = await _spawn("anchor_crew", CLOSE.anchor_crew)
	var machine: MachineBody = enemy.machine
	for i in 480:
		if enemy.attack_phase_now() == TelegraphRecord.PHASE_STARTUP and enemy.attack_progress() > 0.7:
			break
		await physics_frame
	enemy.break_attack()
	var before := machine.whirled()
	var jump := 0.0
	for i in 170:
		await physics_frame
		jump = maxf(jump, absf(angle_difference(before, machine.whirled())))
		before = machine.whirled()
	_says("broken off, the anchor falls back to its side without a jump", jump < 0.3 and absf(before) < 0.25 and machine.shows_load(), "%.2f rad a tick, ends at %.2f" % [jump, before])
	enemy.free()


func _move_ball(to: Vector3) -> void:
	@warning_ignore("unsafe_method_access")
	_game.player.reset_to(to)


func _says(what: String, ok: bool, saw := "") -> void:
	@warning_ignore("return_value_discarded")
	_t.check(what, ok, saw)


func _ball_at() -> Vector3:
	@warning_ignore("unsafe_method_access")
	return _game.player.ball_position()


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


# These three go for a ball on the floor. Left to settle, that ball differs in the sixth digit between two
# runs of one body, and they aim at it: so it lands, and is then held on one exact spot.
func _ball_at_rest() -> void:
	@warning_ignore("unsafe_method_access")
	var ball: RigidBody3D = _game.player.body()
	var spot := ball.global_position
	ball.freeze = false
	await _frames(30)
	ball.freeze = true
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	ball.global_position = spot
	await _frames(2)
	_game.player.state.velocity = Vector3.ZERO


# The same seconds with the machine and with the body it replaced: the fight must not know the difference.
func _same_fight(kind: String) -> void:
	var traces := []
	for on in [true, false]:
		MachineBody.enabled = on
		await _boot(kind in ["pit_jaw", "ballast_heavy"])
		if kind in ["pit_jaw", "burrower", "prop_crew"]:
			await _ball_at_rest()
		var enemy = await _spawn(kind, CLOSE[kind])
		var ally: Enemy = null
		if kind == "foreman":
			ally = await _spawn("chaser", CLOSE[kind] + 4.0)
			ally.hp = ally.max_hp * 0.25
			ally.set_physics_process(false)
		var shape: CollisionShape3D = enemy.find_children("*", "CollisionShape3D", true, false)[0]
		var trace := []
		for frame in 600:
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
		if traces[0][frame] != traces[1][frame]:
			first = frame
			break
	_t.check("%s fights exactly as the body it replaced" % kind, first < 0,
		"" if first < 0 else "tick %d: %s versus %s" % [first, traces[0][first], traces[1][first]])
