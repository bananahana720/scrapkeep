extends SceneTree
# guards: src/presentation/dam_torn.gd build tear carried _over lean pose _land
# guards: src/combat/warden_dam.gd on_chunk_lost _tear

# PLANT --plant-whole-stays -> [the blow swaps the whole shell for its torn one in that step]
# PLANT --plant-jumps -> [the drum is carried on without a jump]
# PLANT --plant-no-lens -> [he swings back over the lens of a fast rider]
# PLANT --plant-falls-behind -> [it stays ahead of a rolling ball]
# PLANT --plant-no-flight -> [the loose piece flies there without a jump]
# PLANT --plant-lean-snaps -> [he folds and settles without a jump]
# PLANT --plant-any-blow -> [a blow that tears nothing off changes nothing]
# PLANT --plant-no-call -> [the fight tears him at each blow he outlives]
# PLANT --plant-no-line -> [the fight hands the park's line on to the blow]
# PLANT --plant-same-scar -> [a fine line leaves a wider scar in the wall]
# PLANT --plant-line-swings -> [a fine line swings him no other way]

# What a blow that counts does to the first park's Warden, on a bare core with a stand-in shell and no park. The test
# poses it as the winch does, its next place first and then the way there, at three step rates.

const Torn := preload("res://src/presentation/dam_torn.gd")
const Driver := preload("res://src/combat/warden_dam.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEEDS := [13.0, 24.0, 32.0]
const HOME := Vector3(7.0, 2.0, -30.0)
const HANGS_AT := Vector3(0.0, 14.0, 6.0)
# Where he hangs next, from where he was struck: far up, or far behind the rider.
const NEXT := [Vector3(0.0, 11.0, 0.0), Vector3(0.0, 0.0, -28.0)]
# Metres and radians a second. A jump covers many metres in one step.
const DRUM_MPS := 100.0
const PIECE_MPS := 140.0
const LEAN_RAD_S := 6.0
# As in the fight: the rider strikes the drum from below and behind, still rising from the wave by this share of his
# speed, and comes down in the yard. His lens hangs this far behind and above him.
const RIDERS := [15.0, 24.0, 40.0]
const RIDER_FROM := Vector3(0.0, -3.0, -4.5)
const RIDER_RISES := 0.55
const RIDER_FALLS := 25.0
const YARD_M := 9.0
const LENS := Vector3(0.0, 4.0, -7.0)
# From his middle to the lens. His shell is 4.6 m in radius.
const LENS_CLEAR_M := 6.5
# Balls that leave a fine line something to add to the blow.
const LINE_SPEEDS := [13.0, 24.0]
const LINE := 0.7

var t := T.new("dam_torn_test")


# What the fight asks of its picture and of its machine when he loses a piece.
class View extends RefCounted:
	var torn: Array = []
	var lines: Array[float] = []

	func tear(n: int, velocity: Vector3, line := 0.0) -> void:
		torn.append([n, velocity])
		lines.append(0.0 if T.plant_active("--plant-no-line") else line)


class Park extends RefCounted:
	var line := 0.0

	func line_share() -> float:
		return line


class Run extends RefCounted:
	var world := Park.new()


class Body extends RefCounted:
	var linear_velocity := Vector3(1.0, 0.0, 24.0)


class Ball extends RefCounted:
	var held := Body.new()

	func body() -> Body:
		return held


class Ctx extends RefCounted:
	var player := Ball.new()
	var root := Run.new()


class Fleet extends RefCounted:
	var ctx := Ctx.new()


class Machine extends RefCounted:
	var fleet := Fleet.new()
	var world_root: Node3D

	func chunk_count() -> int:
		return 3


class Rig extends RefCounted:
	var winch := Node3D.new()
	var core := Node3D.new()
	var torn := Torn.new()
	var whole: Array[Node3D] = []
	var sounds: Array[String] = []

	func _init(at: Node) -> void:
		at.add_child(winch)
		winch.position = HOME
		winch.add_child(core)
		core.position = HANGS_AT
		for part: String in ["Drum", "Dial_Front", "Hand_Front"]:
			var mesh := MeshInstance3D.new()
			mesh.name = part
			mesh.mesh = BoxMesh.new()
			core.add_child(mesh)
			whole.append(mesh)
		winch.add_child(torn)
		torn.build(core, whole, StandardMaterial3D.new(), StandardMaterial3D.new(),
				func(id: String, _where: Vector3, _pitch := 1.0, _db := 0.0) -> void: sounds.append(id))

	# The names of what is drawn of the drum itself.
	func shell() -> Array[String]:
		var seen: Array[String] = []
		for mesh: MeshInstance3D in core.find_children("*", "MeshInstance3D", true, false):
			if mesh.is_visible_in_tree() and mesh.mesh != null:
				seen.append(String(mesh.name))
		seen.sort()
		return seen

	func piece(n: int) -> Node3D:
		return torn.get_node("Piece_%d" % n) as Node3D

	func stuck(n: int) -> Vector3:
		return winch.global_transform * Torn.STICKS[n]

	# How wide the broken place in the wall is drawn, 0 while none is.
	func scar(n: int) -> float:
		var star := torn.get_node("Scar_%d" % n) as MeshInstance3D
		return (star.global_transform * star.get_aabb()).size.x if star.is_visible_in_tree() else 0.0

	func rests(n: int) -> bool:
		return piece(n).is_visible_in_tree() and piece(n).global_position.distance_to(stuck(n)) < 0.01

	# One step as the winch poses it: back to his place, on by a step, then carried.
	func step(place: Vector3, dt: float) -> void:
		core.global_position = place
		torn.pose(dt)
		core.global_position = torn.carried(place)
		core.rotation.z = torn.lean()

	func drop() -> void:
		winch.free()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_shell()
	_carried()
	_over_lens()
	_piece()
	_lean()
	_nothing()
	_called()
	_line_handed_on()
	_line_seen()
	MotionPrefs.reset_for_tests()
	quit(t.verdict())


func _shell() -> void:
	var rig := Rig.new(root)
	var bad: Array = []
	for n: int in [1, 2]:
		rig.torn.tear(n, Vector3.BACK * 24.0)
		if T.plant_active("--plant-whole-stays"):
			rig.whole[0].visible = true
		var want: Array[String] = ["Dial_%d" % n, "Hull_%d" % n, "Works_%d" % n]
		if rig.shell() != want:
			bad.append([n, rig.shell()])
		for i in 180:
			rig.step(rig.core.global_position, 1.0 / 60.0)
		if rig.shell() != want:
			bad.append([n, "later", rig.shell()])
	var _ok_1 := t.check("the blow swaps the whole shell for its torn one in that step", bad.is_empty(), str(bad))
	rig.drop()


func _carried() -> void:
	var jumped: Array = []
	var behind: Array = []
	var astray: Array = []
	var uneven: Array = []
	var at_60 := {}
	var fastest := 0.0
	for hz: int in RATES:
		for speed: float in SPEEDS:
			for next: Vector3 in NEXT:
				var rig := Rig.new(root)
				var start := rig.core.global_position
				var place := start + next
				var run := [hz, speed, next]
				rig.torn.tear(1, Vector3.BACK * speed)
				var was := rig.torn.carried(place)
				if was.distance_to(start) > 0.01:
					jumped.append(run + ["at the blow", was - start])
				var seen: Array[Vector3] = []
				for i in 3 * hz:
					rig.step(place, 1.0 / hz)
					var now := rig.core.global_position
					if T.plant_active("--plant-jumps"):
						now = place
					elif T.plant_active("--plant-falls-behind") and rig.torn.swings():
						now = start.lerp(now, 0.5)
					fastest = maxf(fastest, now.distance_to(was) * hz)
					if now.distance_to(was) > DRUM_MPS / hz and jumped.size() < 4:
						jumped.append(run + [i, now.distance_to(was)])
					var since := float(i + 1) / hz
					var lead := (now - start).z - speed * since
					if since <= 0.5 and lead <= 0.0 and behind.size() < 4:
						behind.append(run + [since, lead])
					was = now
					if (i + 1) % roundi(hz * 0.5) == 0:
						seen.append(now)
				if rig.torn.swings() or rig.torn.carried(place) != place or was.distance_to(place) > 0.01:
					astray.append(run + [was - place])
				var key := [speed, next]
				if hz == RATES[0]:
					at_60[key] = seen
				else:
					for k in seen.size():
						if seen[k].distance_to(at_60[key][k]) > 0.05:
							uneven.append(run + [k, seen[k] - at_60[key][k]])
				rig.drop()
	var _ok_2 := t.check("the drum is carried on without a jump", jumped.is_empty(), "%.0f m/s at most %s" % [fastest, jumped])
	var _ok_3 := t.check("it stays ahead of a rolling ball", behind.is_empty(), str(behind))
	var _ok_4 := t.check("it ends where he hangs next", astray.is_empty(), str(astray))
	var _ok_5 := t.check("it goes the same way at every step rate", uneven.is_empty(), str(uneven.slice(0, 4)))



# The rider goes through below while he swings back: his shell never comes through the lens.
func _over_lens() -> void:
	var lens := Camera3D.new()
	if not T.plant_active("--plant-no-lens"):
		root.add_child(lens)
		lens.make_current()
	var near: Array = []
	var nearest := INF
	for hz: int in RATES:
		for speed: float in RIDERS:
			for next: Vector3 in NEXT:
				var rig := Rig.new(root)
				var start := rig.core.global_position
				var closest := INF
				rig.torn.tear(1, Vector3.BACK * speed)
				for i in 3 * hz:
					var since := float(i + 1) / hz
					var ball := start + RIDER_FROM + Vector3(0.0, RIDER_RISES, 1.0) * speed * since
					ball.y = maxf(start.y - YARD_M, ball.y - 0.5 * RIDER_FALLS * since * since)
					lens.position = ball + LENS
					rig.step(start + next, 1.0 / hz)
					if rig.torn.swings():
						closest = minf(closest, rig.core.global_position.distance_to(lens.position))
				nearest = minf(nearest, closest)
				if closest <= LENS_CLEAR_M:
					near.append([hz, speed, next, snappedf(closest, 0.1)])
				rig.drop()
	lens.free()
	var _ok_14 := t.check("he swings back over the lens of a fast rider", near.is_empty(), "%.1f m at least %s" % [nearest, near])


func _piece() -> void:
	var jumped: Array = []
	var loose: Array = []
	var uneven: Array = []
	var at_60: Array[Vector3] = []
	for hz: int in RATES:
		var rig := Rig.new(root)
		for n: int in [1, 2]:
			rig.torn.tear(n, Vector3.BACK * 24.0)
			var was := rig.piece(n).global_position
			if was.distance_to(rig.core.global_position) > 0.01 or not rig.piece(n).is_visible_in_tree():
				jumped.append([hz, n, "at the blow"])
			for i in 3 * hz:
				rig.step(rig.core.global_position, 1.0 / hz)
				var now := rig.piece(n).global_position
				if T.plant_active("--plant-no-flight"):
					now = rig.stuck(n)
				if now.distance_to(was) > PIECE_MPS / hz and jumped.size() < 4:
					jumped.append([hz, n, i, now.distance_to(was)])
				was = now
				if i + 1 == roundi(hz * 0.5):
					if hz == RATES[0]:
						at_60.append(now)
					elif now.distance_to(at_60[n - 1]) > 0.05:
						uneven.append([hz, n, now - at_60[n - 1]])
			if not rig.rests(n):
				loose.append([hz, n, rig.piece(n).global_position])
		rig.drop()
		var twice := Rig.new(root)
		twice.torn.tear(1, Vector3.BACK * 24.0)
		for i in roundi(hz * 0.3):
			twice.step(twice.core.global_position, 1.0 / hz)
		var flew := not twice.rests(1)
		twice.torn.tear(2, Vector3.BACK * 24.0)
		var landed := twice.rests(1)
		for i in 3 * hz:
			twice.step(twice.core.global_position, 1.0 / hz)
		if not (flew and landed and twice.rests(1) and twice.rests(2)):
			loose.append([hz, "a second blow", flew, landed, twice.rests(1), twice.rests(2)])
		twice.drop()
	var _ok_6 := t.check("the loose piece flies there without a jump", jumped.is_empty(), str(jumped))
	var _ok_7 := t.check("each piece stays stuck in the dam, a second blow or not", loose.is_empty(), str(loose))
	var _ok_8 := t.check("it flies the same way at every step rate", uneven.is_empty(), str(uneven))


func _lean() -> void:
	var jumped: Array = []
	var askew: Array = []
	var uneven: Array = []
	var at_60 := {}
	for reduced: bool in [false, true]:
		MotionPrefs.reduced_motion = reduced
		for hz: int in RATES:
			var rig := Rig.new(root)
			for n: int in [1, 2]:
				var was := rig.torn.lean()
				rig.torn.tear(n, Vector3.BACK * 24.0)
				if absf(rig.torn.lean() - was) > 0.001:
					jumped.append([reduced, hz, n, "at the blow", was, rig.torn.lean()])
				for i in 8 * hz:
					rig.step(rig.core.global_position, 1.0 / hz)
					var now: float = Torn.HANGS[n] if T.plant_active("--plant-lean-snaps") else rig.torn.lean()
					if absf(now - was) > LEAN_RAD_S / hz and jumped.size() < 4:
						jumped.append([reduced, hz, n, i, now - was])
					was = now
					if i + 1 == hz:
						if hz == RATES[0]:
							at_60[[reduced, n]] = now
						elif absf(now - at_60[[reduced, n]]) > 0.01:
							uneven.append([reduced, hz, n, now - at_60[[reduced, n]]])
				if absf(rig.torn.lean() - Torn.HANGS[n]) > 0.005:
					askew.append([reduced, hz, n, rig.torn.lean()])
			rig.drop()
	MotionPrefs.reset_for_tests()
	var _ok_9 := t.check("he folds and settles without a jump", jumped.is_empty(), str(jumped))
	var _ok_10 := t.check("he hangs askew as each blow left him", askew.is_empty(), str(askew))
	var _ok_11 := t.check("he swings the same at every step rate", uneven.is_empty(), str(uneven))


func _nothing() -> void:
	var rig := Rig.new(root)
	var whole := rig.shell()
	for n: int in [0, 3]:
		rig.torn.tear(1 if T.plant_active("--plant-any-blow") else n, Vector3.BACK * 24.0)
	var as_before := rig.shell() == whole and rig.sounds.is_empty() and not rig.torn.swings() and rig.torn.lost == 0 \
			and rig.torn.lean() == 0.0 and not rig.piece(1).visible and not rig.piece(2).visible
	var _ok_12 := t.check("a blow that tears nothing off changes nothing", as_before, str([rig.shell(), rig.sounds, rig.torn.lost]))
	rig.drop()


func _called() -> void:
	var fight := Driver.new()
	var view := View.new()
	if not T.plant_active("--plant-no-call"):
		fight.bind_winch(view)
	var machine := Machine.new()
	var speed := machine.fleet.ctx.player.body().linear_velocity
	for left: int in [2, 1]:
		fight.on_chunk_lost(machine, left)
	var _ok_13 := t.check("the fight tears him at each blow he outlives", view.torn == [[1, speed], [2, speed]], str(view.torn))


func _line_handed_on() -> void:
	var fight := Driver.new()
	var view := View.new()
	fight.bind_winch(view)
	var machine := Machine.new()
	var run := machine.fleet.ctx.root
	run.world.line = LINE
	fight.on_chunk_lost(machine, 2)
	run.world.line = 0.0
	fight.on_chunk_lost(machine, 2)
	run.world = null
	fight.on_chunk_lost(machine, 2)
	var _ok_15 := t.check("the fight hands the park's line on to the blow", view.lines == [LINE, 0.0, 0.0], str(view.lines))


# The same ball with and without a fine line behind it.
func _line_seen() -> void:
	var narrow: Array = []
	var astray: Array = []
	var widths: Array = []
	for hz: int in RATES:
		for speed: float in LINE_SPEEDS:
			for n: int in [1, 2]:
				var plain := Rig.new(root)
				var fine := Rig.new(root)
				var place := plain.core.global_position + Vector3(NEXT[1])
				var faster := 4.0 if T.plant_active("--plant-line-swings") else 0.0
				plain.torn.tear(n, Vector3.BACK * speed, 0.0)
				fine.torn.tear(n, Vector3.BACK * (speed + faster), 0.0 if T.plant_active("--plant-same-scar") else 1.0)
				for i in 3 * hz:
					plain.step(place, 1.0 / hz)
					fine.step(place, 1.0 / hz)
					if fine.core.global_position != plain.core.global_position and astray.size() < 4:
						astray.append([hz, speed, n, i, fine.core.global_position - plain.core.global_position])
				var wide := [snappedf(plain.scar(n), 0.1), snappedf(fine.scar(n), 0.1)]
				if hz == RATES[0]:
					widths.append([speed, n, wide])
				if plain.scar(n) <= 0.0 or fine.scar(n) < plain.scar(n) * 1.1:
					narrow.append([hz, speed, n, wide])
				plain.drop()
				fine.drop()
	var _ok_16 := t.check("a fine line leaves a wider scar in the wall", narrow.is_empty(), "metres %s, too narrow %s" % [widths, narrow])
	var _ok_17 := t.check("a fine line swings him no other way", astray.is_empty(), str(astray))
