# smoke: solo timeout=120s fixed-fps=60
extends SceneTree

# What the lamp swarm and the drill crew do in their crew machine bodies.
#   scatter  a ball that boosts through the lamps takes all three with it; they grow back before the next wind-up
#   auger    the drill turns while the crew waits
#   teeth    the ground is cut up where the bore will come down, and closes after it
#   rattle   a hit that leaves the plate on shakes it
#   plate    a full hit throws the plate, in the paint of a loose piece, and it comes to lie on the ground
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const T := preload("res://tests/support/t.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const LampSwarm := preload("res://src/combat/lamp_swarm.gd")
const DrillCrew := preload("res://src/combat/drill_crew.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Combat := preload("res://src/combat/combat.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const RunState := preload("res://src/core/run_state.gd")
const Juice := preload("res://src/presentation/juice.gd")

const MIDDLE := Vector2(0.0, -40.0)
const LAMPS := ["Part_Lamp0", "Part_Lamp1", "Part_Lamp2"]


class YardGame extends Game:
	func _chosen_table() -> Variant:
		return YardTable


var game: YardGame
var player: PlayerBall
var ground: Terrain
var t := T.new("machine_lost_moves_test")
var ball := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _until(cond: Callable, most := 600) -> bool:
	for frame in most:
		if cond.call():
			return true
		await physics_frame
	return cond.call()


func _boot() -> void:
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard: Yard = Yard.hook(game, "one_chaser", 11)
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	player = game.player
	ground = game.ctx.terrain
	game.ctx.calm = true
	player.source = Intent.Scripted.new()
	var run: RunState = game.run
	run.set_max_hp(99999.0)
	var juice: Juice = game.presentation.juice
	juice.hit_stop_sink = func(_seconds: float) -> void: pass
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	ball = ground.drop_point(MIDDLE.x, MIDDLE.y, 1.05)
	player.reset_to(ball)


func _spawn(kind: String) -> Enemy:
	var at := Vector3(ball.x + 9.0, 0.0, ball.z + 2.0)
	at.y = ground.height(at.x, at.z) + 1.5
	var combat: Combat = game.combat
	var crew: Enemy = combat.spawn_enemy(kind, at)
	crew.hp = 100000.0
	crew.max_hp = 100000.0
	return crew


func _names(machine: MachineBody) -> Array:
	return machine.parts().map(func(row: Dictionary) -> String: return row.name)


func _on_it(machine: MachineBody, wanted: Array) -> int:
	return _names(machine).filter(func(part: String) -> bool: return part in wanted).size()


func _size(machine: MachineBody, bone: String) -> float:
	return machine.skeleton.get_bone_pose_scale(machine.skeleton.find_bone(bone)).x


# The turn of a part, without the body it sits on.
func _turn(machine: MachineBody, bone: String) -> Quaternion:
	return machine.skeleton.get_bone_pose_rotation(machine.skeleton.find_bone(bone))


func _check(label: String, ok: bool, detail := "") -> void:
	var _held := t.check(label, ok, detail)


func _eq(label: String, got: int, want: int) -> void:
	var _held := t.eq(label, got, want)


func _run() -> void:
	await _boot()
	await _scatter()
	await _drill()
	game.free()
	EnemyClips.headless = false
	EnemyMotion.headless_idle = false
	quit(t.verdict())


func _scatter() -> void:
	var swarm: LampSwarm = _spawn("lamp_swarm")
	var body: MachineBody = swarm.machine
	swarm.next_attack = "flash_beam"
	swarm.prime_attack()
	await _frames(1)
	_eq("the swarm wears its lamps", _on_it(body, LAMPS), 3)
	await _until(func() -> bool: return swarm.phase == swarm.Phase.LIVE)
	var apex: Vector3 = swarm.beam_apex()
	var tuning: Tuning = game.ctx.tuning
	var fast := Vector3.RIGHT * 1.4 * tuning.f("cruise")
	player.reset_to(Vector3(apex.x, ball.y, apex.z), fast)
	await _until(func() -> bool: return swarm.apex_breaks > 0, 10)
	await physics_frame
	_eq("boosting through the beam's root breaks it", swarm.apex_breaks, 1)
	_eq("all three lamps are off", _on_it(body, LAMPS), 0)
	_eq("and fly as three pieces", EnemyMotion.live_parts(), 3)
	player.reset_to(ball)
	var flight: Array[Vector3] = _lamps_in_flight()
	await _frames(15)
	var after: Array[Vector3] = _lamps_in_flight()
	var along := INF
	for i in mini(flight.size(), after.size()):
		along = minf(along, (after[i] - flight[i]).dot(fast.normalized()) / 15.0 * Engine.physics_ticks_per_second)
	_check("the way the ball went, and faster for its speed", along > 8.0 and along < 40.0, "%.1f m/s" % along)
	await _frames(15)
	_eq("they stay off while it gathers itself", _on_it(body, LAMPS), 0)
	var small := [1.0]
	var back := func() -> bool:
		if _on_it(body, LAMPS) > 0:
			small[0] = minf(small[0], _size(body, "LampArm0"))
		return swarm.phase == swarm.Phase.WARN
	await _until(back)
	_check("they grow back", small[0] < 0.2, "from %.2f" % small[0])
	_check("and are whole as it winds up again", _on_it(body, LAMPS) == 3 and _size(body, "LampArm0") > 0.95,
		"%.2f" % _size(body, "LampArm0"))
	swarm.free()
	for loose in root.find_children("LooseParts*", "Node3D", true, false):
		loose.free()


func _lamps_in_flight() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for loose in root.find_children("LooseParts*", "Node3D", true, false):
		for piece: Node3D in loose.get_children():
			out.append(piece.global_position)
	return out


func _drill() -> void:
	var drill: DrillCrew = _spawn("drill_crew")
	var body: MachineBody = drill.machine
	var strikes_from: float = drill.attack_range
	drill.attack_range = 0.0
	await _frames(90)
	var turned := 0.0
	var was := _turn(body, "DrillBit")
	for frame in 60:
		await physics_frame
		var now := _turn(body, "DrillBit")
		turned += was.angle_to(now)
		was = now
	_check("the auger turns while it waits", turned > 1.5 and turned < 4.0, "%.2f rad in a second" % turned)

	var rest := _turn(body, "DrillPlate")
	drill.on_struck("ram", "", {"full": false})
	var shook := 0.0
	for frame in 15:
		await physics_frame
		shook = maxf(shook, rest.angle_to(_turn(body, "DrillPlate")))
	_check("a hit that leaves the plate on rattles it", shook > 0.04 and _on_it(body, ["Part_Shield"]) == 1, "%.3f rad" % shook)
	await _frames(20)
	_check("and it comes to rest", rest.angle_to(_turn(body, "DrillPlate")) < 0.002)

	drill.next_attack = "bore"
	drill.attack_range = strikes_from
	drill.prime_attack()
	await _until(func() -> bool: return drill.phase == drill.Phase.WARN)
	await _frames(40)
	var teeth: Node3D = drill.find_child("Cutters", true, false)
	var ring: Telegraph = drill.telegraph()
	_check("the ground is cut up where the bore will land", teeth != null and ring != null and teeth.is_visible_in_tree()
		and teeth.global_position.distance_to(ring.center) < 0.5)
	await _until(func() -> bool: return drill.phase == drill.Phase.ROAM)
	_check("and closes after it", teeth != null and not teeth.visible)

	drill.attack_range = 0.0
	# A large one that has turned: the plate leaves as it sat.
	drill.take_rank({"size": 1.4})
	await _frames(2)
	var worn: Transform3D = body.parts().filter(func(row: Dictionary) -> bool: return row.name == "Part_Shield")[0].at
	drill.on_struck("ram", "", {"full": true})
	var plates := _plates()
	_eq("a full hit throws the plate", plates.size(), 1)
	_eq("it is off the machine", _on_it(body, ["Part_Shield"]), 0)
	if plates.size() == 1:
		var flung: Node3D = plates[0]
		var plate: MeshInstance3D = flung.find_children("*", "MeshInstance3D", true, false)[0]
		var from := plate.global_position
		var drawn: MeshInstance3D = plate if plate.mesh != null else plate.find_children("*", "MeshInstance3D", true, false)[0]
		var paint: Material = drawn.material_override if drawn.material_override != null else drawn.get_active_material(0)
		var left := drawn.global_transform
		var grown := absf(left.basis.get_scale().x / worn.basis.get_scale().x - 1.0)
		var turned_by := left.basis.get_rotation_quaternion().angle_to(worn.basis.get_rotation_quaternion())
		_check("it leaves as large as it sat and turned the same way", grown < 0.01 and turned_by < 0.05, "%.2f, %.2f rad" % [grown, turned_by])
		# A paint that is worn loose already is handed back as it is. Any other comes back as a copy.
		_check("in the paint of a loose piece", paint != null and LoosePaint.of(paint) == paint and LoosePaint.refused().is_empty())
		await _frames(15)
		var went := plate.global_position - from
		_check("away from the ball", went.length() > 1.5 and went.dot(drill.global_position - player.ball_position()) > 0.0, "%.1f m" % went.length())
		await _frames(75)
		_check("and it lies on the ground, not under it", absf(plate.global_position.y - drill.global_position.y) < 1.5, "%.1f m" % (plate.global_position.y - drill.global_position.y))
	drill.free()


func _plates() -> Array:
	return root.find_children("*", "Node3D", true, false).filter(func(one: Node) -> bool: return one.name.begins_with("FlungDrillPlate"))
