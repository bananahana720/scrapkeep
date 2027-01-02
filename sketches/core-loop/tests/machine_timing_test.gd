# smoke: solo timeout=120s fixed-fps=120
extends SceneTree
# PLANT --plant-at-once -> [chaser: each part is fastest after what carries it]
# guards: src/presentation/machine_bones.gd aim _blow
# guards: src/presentation/machine_body.gd _keep_time _lateness _landing

# A machine is heavy, so a blow runs out from its foot to its tool and never moves all of it at once.
#   order    a part that hangs on a moving part is fastest later than that one
#   on time  the tool is there when the fight says so: no later than REACH.strike after the hit, and not before it
#   patient  the tool stays drawn back until the hit, though its foot has set off
#   in one   what carries something real, which the fight drops from where it is drawn, moves in one piece as before
#   set off  out of the crouch before a wind-up no part jumps, and no wheel leaves the ground that neither pose lifts
#   ground   on the way no part goes deeper than in the poses it moves between
#   cloth    wings and a tail hang on the wind, so the tool of what flies is its iron
#   spent    when its blow is spent nothing of it is buried, and the lamp stand stands on two of its three feet or more
# Planted fault, which must turn it red: --plant-at-once moves all parts together.
const MachineBody := preload("res://src/presentation/machine_body.gd")
const MachineBones := preload("res://src/presentation/machine_bones.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const T := preload("res://tests/support/t.gd")

const HZ := 120
const WARNING_S := 1.4
# So long before the hit it is all drawn back and nothing has set off yet.
const DRAWN_S := 0.125
const THROW_FROM_S := 0.2
const MOVES := 0.06
const DEEPER_M := 0.04
const STEP_M := 0.08
const BURIED_M := 0.07
# These go deeper today. They may not go deeper still.
const BURIED_TODAY: Dictionary[String, float] = {"lobber": 0.10, "ramp_flipper": 0.21, "burrower": 0.13, "prop_crew": 0.29}
# The trap stands on three pegs half a metre long, and those belong in the ground.
const PEGS_M: Dictionary[String, float] = {"pit_jaw": 0.50}

# The stand-in here stays on the ground, where these never are when their blow is spent. kite_dive_ground_test watches them.
const FLIES: Array[String] = ["kite_drone"]


class Crew extends CharacterBody3D:
	@warning_ignore("unused_signal")
	signal attack_phase(facts: Dictionary)
	var target: Node3D = null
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

	func gives_warning() -> bool:
		return false

	func at_work() -> bool:
		return false

	func state_name() -> String:
		return ""

	func windup_run() -> float:
		return progress if phase == "windup" else -1.0

	func on_its_feet() -> bool:
		return is_on_floor()

	func pose_ticks() -> int:
		return 1


var _t := T.new("machine_timing_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = HZ
	for kind: String in MachineBody.BUILT:
		await _strike(kind)
		var poses: Dictionary = MachineBody.stock(kind).poses
		if poses.has("gather"):
			await _from_crouch(kind)
	quit(_t.verdict())


func _stand(kind: String) -> MachineBody:
	var body := Crew.new()
	var hull := CollisionShape3D.new()
	hull.shape = BoxShape3D.new()
	body.add_child(hull)
	body.reaction_pivot = Node3D.new()
	body.add_child(body.reaction_pivot)
	root.add_child(body)
	var machine: MachineBody = MachineBody.stand(kind, body.reaction_pivot, 0.0)
	machine.seat(body)
	return machine


# The wind moves its wings and its tail at all times, so they are not what it strikes with.
func _is_cloth(kind: String, part: String) -> bool:
	var sails: Dictionary = MachineBody.SAILS.get(kind, {})
	return sails.values().any(func(cloth: String) -> bool: return part.begins_with(cloth))


func _lowest(machine: MachineBody) -> float:
	var low := INF
	for part: Array in MachineBody.stock(machine.kind).outline:
		var bone: int = part[0]
		for spot: Vector3 in part[1]:
			low = minf(low, (machine.skeleton.get_bone_global_pose(bone) * spot).y)
	return low


func _from_crouch(kind: String) -> void:
	var machine := _stand(kind)
	var body: Crew = machine.enemy
	var _has := machine.answer("gather")
	for i in HZ:
		await physics_frame
	await process_frame
	var before := _lowest(machine)
	var foot := machine.skeleton.get_bone_pose_position(0)
	body.phase = TelegraphRecord.PHASE_STARTUP
	var highest := -INF
	var step := 0.0
	for tick in roundi(0.8 * HZ):
		body.progress = float(tick) / roundi(WARNING_S * HZ)
		await physics_frame
		await process_frame
		var now := machine.skeleton.get_bone_pose_position(0)
		step = maxf(step, now.distance_to(foot))
		foot = now
		highest = maxf(highest, _lowest(machine))
	var after := _lowest(machine)
	var _set := _t.check("%s: out of its crouch it does not jump" % kind, step < STEP_M, "%.3f m in a tick" % step)
	var _down := _t.check("%s: out of its crouch it stays on the ground" % kind, highest <= maxf(before, after) + DEEPER_M, "%.3f m, before %.3f, after %.3f" % [highest, before, after])
	body.free()


func _strike(kind: String) -> void:
	var row: Dictionary = MachineBody.stock(kind)
	# The library takes the lateness of a kind once, as the first of it stands.
	if T.plant_active("--plant-at-once"):
		var together: PackedFloat32Array = row.get("late", PackedFloat32Array())
		together.fill(1.0)
		row.late = together
		var _packed := row.erase("packed")
	var machine := _stand(kind)
	var body: Crew = machine.enemy
	var poses_of: Dictionary = row.poses
	var throws := poses_of.has("release")
	var bones: Skeleton3D = machine.skeleton
	var hit := roundi(WARNING_S * HZ)
	# Every tick: where each part is on the one that carries it, and how low the machine reaches.
	var poses: Array[Array] = []
	var lows: Array[float] = []
	body.phase = TelegraphRecord.PHASE_STARTUP
	for tick in hit + HZ:
		body.progress = minf(1.0, float(tick) / hit)
		if tick == hit:
			body.phase = TelegraphRecord.PHASE_ACTIVE
			body.attack_phase.emit({"phase": TelegraphRecord.PHASE_ACTIVE})
		await physics_frame
		await process_frame
		var pose := []
		for i in bones.get_bone_count():
			pose.append(bones.get_bone_pose(i))
		poses.append(pose)
		lows.append(_lowest(machine))
	var drawn := hit - roundi((THROW_FROM_S if throws else DRAWN_S) * HZ)
	var done := hit - 1 if throws else hit + HZ - 1
	var latest := hit - 1 if throws else hit + roundi((MachineBody.REACH.strike + 0.02) * HZ)
	var parts := range(bones.get_bone_count()).filter(func(i: int) -> bool: return _apart(poses[drawn][i], poses[done][i]) > MOVES)
	var fastest_at := {}
	for i: int in parts:
		var most := 0.0
		for tick in range(drawn + 1, latest + 1):
			var step := _apart(poses[tick - 1][i], poses[tick][i])
			if step > most + 0.001:
				most = step
				fastest_at[i] = tick
	print("[timing] %s %s" % [kind, ", ".join(parts.map(func(i: int) -> String: return "%s %.0f ms" % [row.names[i], (fastest_at[i] - hit) * 1000.0 / HZ]))])
	var wrong := []
	var tool: int = parts[0]
	for i: int in parts:
		var up := bones.get_bone_parent(i)
		while up >= 0 and not up in parts:
			up = bones.get_bone_parent(up)
		if up >= 0 and fastest_at[i] <= fastest_at[up]:
			wrong.append(row.names[i])
		if row.late[i] > row.late[tool] and not _is_cloth(kind, row.names[i]):
			tool = i
	if kind in MachineBody.IN_ONE:
		var _whole := _t.check("%s: it moves in one piece" % kind, fastest_at.values().min() == fastest_at.values().max(), str(fastest_at))
	else:
		var _order := _t.check("%s: each part is fastest after what carries it" % kind, wrong.is_empty(), "together or before: %s" % [wrong])
	if not throws and String(row.table.load) == "":
		var way := _apart(poses[drawn][tool], poses[done][tool])
		var early := _apart(poses[drawn][tool], poses[hit - 1][tool])
		var there := range(hit, hit + HZ).filter(func(tick: int) -> bool: return _apart(poses[tick][tool], poses[done][tool]) < 0.1 * way)
		# A machine that strikes with its whole frame trembles with it as it holds.
		var trembles: float = 2.0 * MachineBones.TREMBLE if tool == row.root else 0.0
		var _still := _t.check("%s: its tool stays drawn back until the hit" % kind, early < 0.02 * way + trembles, "%.3f of %.3f" % [early, way])
		var _there := _t.check("%s: its tool is there in time" % kind, (there[0] - hit) / float(HZ) <= MachineBody.REACH.strike + 1.5 / HZ, "%.0f ms after the hit" % ((there[0] - hit) * 1000.0 / HZ))
	var allowed := minf(lows[drawn], lows[-1])
	var deepest: float = lows.slice(drawn).min()
	var _ground := _t.check("%s: no part of it goes into the ground on the way" % kind, deepest >= allowed - DEEPER_M, "%.3f m, its poses reach %.3f m" % [deepest, allowed])
	# Up to the last moment of its spent pose.
	body.phase = ""
	for tick in roundi(MachineBody.SPENT_HOLD * HZ) - 3:
		await physics_frame
	await process_frame
	_check_spent(machine)
	body.free()


func _check_spent(machine: MachineBody) -> void:
	if machine.kind in FLIES:
		return
	var low := _lowest(machine)
	var limit: float = BURIED_TODAY.get(machine.kind, BURIED_M) + PEGS_M.get(machine.kind, 0.0)
	var _buried := _t.check("%s: spent, no part of it is buried" % machine.kind, machine.clip == "spent" and low >= -limit, "%.3f m in %s" % [low, machine.clip])
	if machine.kind != "lamp_swarm":
		return
	# Its three feet lie a third of a turn apart, so each spot it stands on belongs to one of them.
	var row: Dictionary = MachineBody.stock(machine.kind)
	var lows := PackedFloat32Array([INF, INF, INF])
	for foot: Array in row.feet:
		var bone: int = foot[0]
		var place: Vector3 = foot[1]
		var rest := machine.skeleton.get_bone_global_rest(bone)
		var at := machine.skeleton.get_bone_global_pose(bone) * rest.affine_inverse() * (rest.origin + place)
		var which := posmod(roundi(atan2(place.z, -place.x) / TAU * 3.0), 3)
		lows[which] = minf(lows[which], at.y)
	var standing := Array(lows).filter(func(y: float) -> bool: return absf(y) <= BURIED_M).size()
	var _stands := _t.check("%s: spent, it stands on two feet or more" % machine.kind, standing >= 2, "feet at %s m" % [lows])


# Metres and radians together: a part a metre long moves about as far by either.
func _apart(from: Transform3D, to: Transform3D) -> float:
	return from.origin.distance_to(to.origin) + from.basis.get_rotation_quaternion().angle_to(to.basis.get_rotation_quaternion())
