# smoke: solo timeout=120s fixed-fps=60
extends SceneTree

# A machine that stands in one place is never quite still while it waits, and that never looks like a wind-up.
#   alive     its part swings, visibly, and what it stands with stays where it is
#   no threat the part never comes nearer to its wind-up pose than it is at rest, it never takes a pose with a red lamp
#   gone      within WAITS_OUT of the wind-up nothing of it is left, and it is the same pose as without any waiting
#   puffs     its pipe puffs at a steady pace while it waits, never as it winds up; the foreman's pipe is a signal: none
#   still     with reduced motion nothing of this moves
# Planted fault, which must turn it red: --plant-nod swings each part the way it goes as it winds up.
const MachineBody := preload("res://src/presentation/machine_body.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const WATCH_S := 9.0
# How far the end of a part goes from one side to the other, at least.
const SWINGS_M := 0.12
# The lengths of the parts from where they turn, for that.
const ARM_M := {"lobber": 3.5, "dispatcher": 2.7, "foreman": 2.6}


class Crew extends CharacterBody3D:
	signal attack_phase(facts: Dictionary)
	var target = null
	var hangs := false
	var hp := 1.0
	var max_hp := 1.0
	var reaction_pivot: Node3D
	var phase := ""
	var progress := 0.0

	func attack_phase_now() -> String:
		return phase

	func attack_progress() -> float:
		return progress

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
	body.free()
	other[0].free()
