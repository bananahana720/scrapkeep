# smoke: solo timeout=300s fixed-fps=60
extends SceneTree

# A machine that stands in one place is never quite still while it waits, and that never looks like a wind-up.
#   alive     its part swings, visibly, and what it stands with stays where it is
#   no threat the part never comes nearer to its wind-up pose than it is at rest, it never takes a pose with a red lamp
#   gone      within WAITS_OUT of the wind-up nothing of it is left, and it is the same pose as without any waiting
#   puffs     its pipe puffs at a steady pace while it waits, never as it winds up; the foreman's pipe is a signal: none
#   warning   a real foreman stands still through its horn call and its ring, which its body has no pose for
#   lamp      its big lamp is a cream slit until the start is called, then round, and red only as it winds up. All of
#             them are one draw
#   leads     one diamond stands over the foreman, far larger than those that run to his crew
#   still     with reduced motion nothing of this moves
# Planted fault, which must turn it red: --plant-nod swings each part the way it goes as it winds up,
# --plant-awake tells the lamps nothing of the wait.
const MachineBody := preload("res://src/presentation/machine_body.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const CrewLamp := preload("res://src/presentation/crew_lamp.gd")
const Foreman := preload("res://src/combat/foreman.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const WATCH_S := 9.0
# How far the end of a part goes from one side to the other, at least.
const SWINGS_M := 0.6
# The lengths of the parts from where they turn, for that.
const ARM_M := {"lobber": 3.5, "dispatcher": 2.7, "foreman": 2.6}


class Crew extends CharacterBody3D:
	@warning_ignore("unused_signal")
	signal attack_phase(facts: Dictionary)
	var target = null
	var hangs := false
	var hp := 1.0
	var max_hp := 1.0
	var reaction_pivot: Node3D
	var world_root: Node
	var waits := true
	var phase := ""
	var progress := 0.0

	func attack_phase_now() -> String:
		return phase

	func attack_progress() -> float:
		return progress

	func gives_warning() -> bool:
		return false

	func waits_for_start() -> bool:
		return waits and not T.plant_active("--plant-awake")

	func at_work() -> bool:
		return false


var _t := T.new("machine_waits_test")


func _initialize() -> void:
	_run.call_deferred()


func _crew(kind: String) -> Array:
	var body := Crew.new()
	var hull := CollisionShape3D.new()
	hull.shape = BoxShape3D.new()
	body.add_child(hull)
	body.reaction_pivot = Node3D.new()
	body.add_child(body.reaction_pivot)
	root.add_child(body)
	body.world_root = root
	var machine = MachineBody.stand(kind, body.reaction_pivot, 0.0)
	machine.seat(body)
	return [body, machine]


# The turn of a part from its place at rest, as it is drawn now.
func _turn(machine, part: String) -> Quaternion:
	return machine.skeleton.get_bone_global_pose(machine.skeleton.find_bone(part)).basis.get_rotation_quaternion()


func _run() -> void:
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for kind: String in MachineBody.WAITS:
			await _wait_and_strike(kind, hz)
	Engine.physics_ticks_per_second = 60
	EnemyMotion.motion_scale = 0.0
	for kind: String in MachineBody.WAITS:
		var part: String = MachineBody.WAITS[kind].parts.keys()[0]
		var crew := _crew(kind)
		var from := _turn(crew[1], part)
		var most := 0.0
		for i in 240:
			await physics_frame
			most = maxf(most, from.angle_to(_turn(crew[1], part)))
		_t.check("%s: still with reduced motion" % kind, most < 0.001 and crew[1].waiting() == 0.0, "%.4f rad" % most)
		crew[0].free()
	EnemyMotion.motion_scale = 1.0
	await _foreman_in_the_park()
	quit(_t.verdict())


func _wait_and_strike(kind: String, hz: int) -> void:
	var label := "%s, %d Hz" % [kind, hz]
	var row: Dictionary = MachineBody.WAITS[kind]
	var part: String = row.parts.keys()[0]
	var crew := _crew(kind)
	var body: Crew = crew[0]
	var machine = crew[1]
	var puffs := [0]
	machine.puffed.connect(func(pipe: Node3D) -> void: puffs[0] += int(pipe != null))
	await physics_frame
	var rest := _turn(machine, part)
	var stands: Transform3D = machine.transform
	# Where this part goes as it winds up, seen on a second machine.
	var other := _crew(kind)
	other[0].phase = "windup"
	other[0].progress = 0.8
	for i in hz:
		await physics_frame
	var drawn_up := _turn(other[1], part)
	var far := rest.angle_to(drawn_up)
	var least := far
	var side := Vector2(INF, -INF)
	var red := false
	var axis: Vector3 = row.parts[part][0]
	for i in int(WATCH_S * hz):
		await physics_frame
		var now := _turn(machine, part)
		if T.plant_active("--plant-nod"):
			now = rest.slerp(drawn_up, 0.1 * absf(sin(float(i) / hz)))
		least = minf(least, now.angle_to(drawn_up))
		var off := now * rest.inverse()
		var swing := 2.0 * atan2(Vector3(off.x, off.y, off.z).dot(axis), off.w)
		side = Vector2(minf(side.x, swing), maxf(side.y, swing))
		red = red or machine.clip in MachineBody.RED
	var metres: float = (side.y - side.x) * ARM_M[kind]
	_t.check("%s: its %s swings while it waits" % [label, part], metres >= SWINGS_M, "%.2f m" % metres)
	_t.check("%s: never nearer to its wind-up" % label, least >= far - deg_to_rad(0.5) and not red, "%.1f of %.1f degrees, red %s" % [rad_to_deg(least), rad_to_deg(far), red])
	_t.check("%s: it stands where it stood" % label, machine.transform.is_equal_approx(stands) and body.position == Vector3.ZERO)
	# The watch begins a second after it came to rest, just as the puffs do.
	var due := WATCH_S / MachineBody.PUFF_S
	_t.check("%s: its pipe %s" % [label, "puffs steadily" if row.puffs else "is silent"], absf(puffs[0] - due) <= 1.0 if row.puffs else puffs[0] == 0, "%d in %.0f s" % [puffs[0], WATCH_S])
	var lamp := machine.find_child("CrewLamp", true, false) as Node3D
	_t.check("%s: its lamp is a slit until the start, and not red" % label, lamp != null and is_equal_approx(lamp.lid(), CrewLamp.SLIT) and lamp.danger() == 0.0,
		"open %.2f" % lamp.lid())
	body.waits = false
	for i in ceili(CrewLamp.OPENS_S * hz) + 1:
		await physics_frame
	_t.check("%s: round and bright from the start on, and not red" % label, lamp.lid() == 1.0 and lamp.tint() == 1.0 and lamp.danger() == 0.0)
	_t.check("%s: it looks ahead, as far as its head turns" % label, lamp.global_basis.z.normalized().dot(-body.global_basis.z) > 0.6, str(lamp.global_basis.z))
	_t.eq("%s: all lamps are one draw" % label, root.find_children(CrewLamp.FIELD + "*", "MultiMeshInstance3D", false, false).size(), 1)
	puffs[0] = 0
	body.phase = "windup"
	for i in ceili(MachineBody.WAITS_OUT * hz) + 1:
		await physics_frame
	_t.check("%s: gone as it winds up" % label, machine.waiting() == 0.0)
	body.progress = 0.8
	for i in hz:
		await physics_frame
	_t.check("%s: the same wind-up as ever, without a puff" % label, _turn(machine, part).angle_to(drawn_up) < 0.01 and puffs[0] == 0,
		"%.4f rad, %d puffs" % [_turn(machine, part).angle_to(drawn_up), puffs[0]])
	_t.check("%s: its lamp is red as it winds up" % label, lamp.danger() > 0.9)
	body.free()
	other[0].free()


func _foreman_in_the_park() -> void:
	EnemyClips.headless = true
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	for i in 4:
		await physics_frame
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _foreman_warns(game, hz)
	Engine.physics_ticks_per_second = 60
	EnemyClips.headless = false
	game.free()


func _leads(boss, hz: int) -> void:
	for i in hz:
		await physics_frame
	# Without a picture the engine keeps nothing of what stands in a MultiMesh but its count.
	var diamonds: MultiMeshInstance3D = boss.find_child("ForemanDiamonds", false, false)
	var crew: int = boss.standing_crew().size()
	var big: Transform3D = boss.lead_diamond()
	_t.check("one large diamond stands over the foreman, %d Hz" % hz, diamonds.visible and diamonds.multimesh.visible_instance_count == crew + 2
		and big.basis.get_scale().y > 1.8 * Foreman.CREW_DIAMOND.y
		and big.origin.y > boss.global_position.y + boss.half_height and Vector2(big.origin.x - boss.global_position.x, big.origin.z - boss.global_position.z).length() < 1.0,
		"%d in the crew, at %s, size %s" % [crew, big.origin - boss.global_position, big.basis.get_scale()])


# From the first tick of a warning on: how much of its waiting still shows once it had time to go.
func _foreman_warns(game, hz: int) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	# The first park's shelf is level here for forty metres.
	game.player.reset_to(game.ctx.terrain.drop_point(20.0, -514.7, 1.0))
	var mate = game.combat.spawn_enemy("plated_brute", game.ctx.terrain.drop_point(-4.0, -514.7, 2.0))
	var boss = game.combat.spawn_enemy("foreman", game.ctx.terrain.drop_point(-10.0, -514.7, 2.0))
	var waited := 0.0
	var seen := {"horn": [], "ring": []}
	for i in hz * 20:
		await physics_frame
		if not is_instance_valid(mate) or not is_instance_valid(boss):
			break
		if boss.horns > 0 and not boss.horn_pulse_active():
			mate.hp = mate.max_hp * 0.4
		waited = maxf(waited, boss.machine.waiting())
		if boss.overtime_completes > 0:
			break
		if boss.is_telegraphing():
			seen.ring.append(boss.machine.waiting())
		elif boss.horn_pulse_active():
			seen.horn.append(boss.machine.waiting())
	if is_instance_valid(boss) and is_instance_valid(mate):
		await _leads(boss, hz)
	_t.check("the foreman waits in the park, %d Hz" % hz, waited == 1.0, "%.2f" % waited)
	var goes := ceili(MachineBody.WAITS_OUT * hz) + 1
	for warning: String in seen:
		var late: Array = seen[warning].slice(goes)
		_t.check("the foreman stands still through its %s, %d Hz" % [warning, hz], not late.is_empty() and late.max() == 0.0,
			"%d ticks after the first %d, at most %.2f of its waiting" % [late.size(), goes, late.max() if not late.is_empty() else INF])
