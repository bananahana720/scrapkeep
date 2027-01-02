extends Node3D

signal struck(part: String, broken: bool)

const LoosePaint := preload("res://src/core/loose_paint.gd")
const Augments := preload("res://src/movement/augments.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const JIB := preload("res://assets/models/world_one/fd_jib_fallen.glb")
const VALVE := preload("res://assets/models/world_one/fd_valve_wheel.glb")
const SCOOTER := preload("res://assets/models/world_one/fd_scooter.glb")
const View := preload("res://src/boss/brindle_view.gd")
const Load := preload("res://src/boss/crane_load.gd")
const Palette := preload("res://src/core/palette.gd")
const BigBlow := preload("res://src/boss/big_blow.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Toss := preload("res://src/boss/crate_toss.gd")
const Lamp := preload("res://src/combat/warning_lamp.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const EJECT_MARK_LIVE := 0.3
const BANK_LIVE := 2.5
const BANK_RUNOFF := 2.25
const RESIDUAL_HEAT := 2.2
const BANK_GAP := 4.0
const BANK_LEAD := 1.5
const CUT_STEP_S := 0.05
const CUT_MAX_S := 5.0
const BEND_MOST := 2.4
const BANK_SPAN := TAU / 3.0
const PATIENCE := 45.0
# The ball's middle to the middle of a wheel. Drawn a metre and a half wider than the casting, and as much wider to catch.
const WHEEL_SCALE := 1.6
const WHEEL_UP := 4.0
const WHEEL_REACH := 6.25
const LOOSE_REACH := 7.25
const LOOSE_SCALE := 1.2
const VENT_NEAR := 9.5
const SMASH_HOP := 4.0
# The machine itself reminds an idle player at 20 s. Only when that did not help is the player stuck.
# The clock stands still while a mark warns, and the later phases warn far more often, so their waits are shorter.
const STUCK_S := [30.0, 30.0, 15.0, 15.0, 30.0]
# A crash takes the player far longer to earn than a hit in the phases before.
const QUOTAS := [0, 4, 4, 3]
const WALL_NEAR := 5.0
# A tool that fires ten times a second does not get ten answers.
const DULL_EVERY_S := 0.35
const AIM_AT_TARGET_DEG := 25.0
const LAMP_BOW := Vector3(0.0, 5.1, -6.2)
const LAMP_FURNACE := Vector3(0.0, 16.2, 3.0)
const LAMP_HOLD := Vector3(3.2, 5.1, -3.0)
const LAMP_SCOOTER := Vector3(0.0, 1.5, -1.5)
const NEAR_SPEED := 17.0
const FLEE_SPEED := 23.0
const FLEE_S := 1.5
# How fast he turns at most while he spins out, in radians a second, and how hard he brakes the turn as it comes
# round. He is solid: his corners sweep with the turn on top of his way, and no point of him may outrun POINT_MPS. The
# middle of a ball beside him, a metre farther out, then stays under SolidWatch.MOST_MPS, so he never lets it pass.
const SPIN_RATE := 7.5
const SPIN_BRAKE := 20.0
const POINT_MPS := 44.0
const CORNER_M := 2.6
# On a faster flight than this there is no room for the turn, and he only drives.
const SPIN_BELOW := 33.0
# His coat and head as they are drawn on the seat, a hand's breadth smaller. Hat and feather are left out.
const RIDER_R := 1.6
const RIDER_H := 3.8
const RIDER_NEAR := 1.4
const RIDER_TOP := 0.7
const HONK_NEAR := 14.0
# A crash is baited, never given away: shorter than this and he has not charged at all.
const RUN_UP := 16.0
const CLANG_DB := 3.0
const CLANG_PITCH := 0.42
const CLANG_NEAR := 18.0
const CLANG_CARRY_DB := 12.0
const VALVE_SKEW := [0.48, -0.48, 0.48, -0.48]
# Short enough that it is over before a second one: he runs once for one horn and twice for two.
const HORN := "works_horn"
var loads: Array[Load] = []
var dull_hits := 0
var _dull
var _dull_wait := 0.0
var _pointed := false
var toss := Toss.new()
# One caged lamp above the root of each tool that hits: both cranes, the bow, the furnace, the hold, the scooter.
var _lamps := {}
var vents: Array[Node3D] = []
var opened := 0
var _lined_up: Node3D
var _refused: Node3D
var _loose := false
var _hull: Node3D
var brushes := 0
var rebuffs := 0
var _brushed: Node3D
var _brush_gap := INF
var _brush_told := false
var hits := 0
var reminders := 0
var _burst: Callable
var _idle := 0.0
var _since_gain := 0.0
var _patience := INF
var _audio
var _mouth: Node3D
var _river
var _lighting
var _sight: View
var _jibs: Array[Node3D] = []
var _mist := 0.0
var _honk := 0.0
var _jet := 0
var _cases: Array[Node3D] = []
var _packed := 0
var horns := 0
var _horn_left := 0.0
var _horn_at := Vector3.ZERO
var _stool: MeshInstance3D
var _rider_shape: CollisionShape3D
var _spar: MeshInstance3D
var _wheels: Array[Node3D] = []


# It joins the tree in build(). Without it nobody else frees it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(toss) and toss.get_parent() == null:
		toss.free()


func build(arena, ship, ctx, burst: Callable) -> void:
	_river = arena.get_node_or_null("RiverIntake")
	_burst = burst
	name = "RiverWorks"
	arena.add_child(self)
	var presentation = ctx.root.get("presentation")
	_audio = presentation.audio if presentation != null else null
	_dull = presentation.dull_hit if presentation != null else null
	for i in 2:
		var bundle := Load.new()
		add_child(bundle)
		bundle.build(ctx.events, _river.dress_part if _river != null else Callable())
		loads.append(bundle)
	_hull = ship.hull
	add_child(toss)
	toss.build(burst)
	for i in 2:
		_lamps["crane_%d" % i] = Lamp.fit(ship, Requisition.CRANE_PIVOTS[i] + Vector3.UP * 0.35, 1.5)
	_lamps["charge"] = Lamp.fit(ship, LAMP_BOW, 1.9)
	_lamps["slag"] = Lamp.fit(ship, LAMP_FURNACE, 1.9)
	_lamps["crate"] = Lamp.fit(ship, LAMP_HOLD, 1.5)
	for i in arena.VENT_ANGLES.size():
		var vent := _mount(self, VALVE)
		vent.name = "Quench"
		vent.global_position = arena.point_at(deg_to_rad(arena.VENT_ANGLES[i]), arena.VENT_RADII[i], WHEEL_UP)
		var axis := (vent.global_position - global_position).slide(Vector3.UP).normalized()
		axis = axis.rotated(Vector3.UP, VALVE_SKEW[vents.size()])
		vent.global_basis = Basis.looking_at(-axis) * Basis(Vector3.RIGHT, PI / 2)
		vent.scale = Vector3(WHEEL_SCALE, 1.0, WHEEL_SCALE)
		vents.append(vent)
	_mouth = Node3D.new()
	_mouth.name = "FurnaceThroat"
	ship.add_child(_mouth)
	_mouth.position = Vector3(0.0, 11.8, 3.0)
	_lighting = arena.get_node_or_null("BowlLighting")
	if _lighting != null:
		_lighting.mount(_mouth)
	if _river != null:
		_river.fit(_mouth, vents)
	_sight = View.new()
	_sight.name = "Sightline"
	add_child(_sight)
	_sight.bind(arena, ctx.player, ship)


func _mount(host: Node3D, scene: PackedScene) -> Node3D:
	var model := scene.instantiate() as Node3D
	if _river != null:
		_river.dress_part(model)
	host.add_child(model)
	return model


func enter(phase: int) -> void:
	hits = 0
	toss.close()
	for tool in _lamps:
		if is_instance_valid(_lamps[tool]):
			_lamps[tool].quiet()
			_lamps[tool].visible = not tool.begins_with("crane") or phase == 1
	if phase == 1:
		_hull.set_meta(Augments.HANDLES, loads)
	elif _hull != null and _hull.has_meta(Augments.HANDLES):
		_hull.remove_meta(Augments.HANDLES)
	_loose = false
	_refused = null
	_lined_up = null
	_brushed = null
	if _river != null:
		_river.chair.occupied(phase < 4)
		_river.stoke(phase == 3)
	if phase == 3 and _lighting != null:
		_lighting.fit_crash_plates(QUOTAS[phase])
	hush_horn()
	wait_anew()
	_patience = STUCK_S[phase]
	if _mouth != null:
		_mouth.basis = Basis(Vector3.RIGHT, -PI * 0.5)
	if phase <= 2:
		opened = 0
	_idle = 0.0
	_pointed = false
	for vent in vents:
		vent.visible = phase == 2
	for bundle in loads:
		bundle.retire()
	if _mouth != null:
		_mouth.visible = true
	# Every round asks for something else, so the words come before his first blow.
	explain()


# He is in the wall and open. Nothing is off the bar yet.
func crash(at: Vector3) -> void:
	_since_gain = 0.0
	_burst.call(self, "slam_ring", at, 28)
	_burst.call(self, "slam_dust", at, 18)
	if _audio != null:
		_audio.play_at("slammed", at, -2.0, 0.78, "SFX", "smash_crack")


func score(phase: int, at: Vector3, part := "cockpit") -> void:
	if hits >= QUOTAS[phase]:
		return
	hits += 1
	_since_gain = 0.0
	if phase == 3 and last_ask(phase):
		explain()
	if phase in [1, 3] and _lighting != null:
		_lighting.fracture(hits)
	if phase == 3:
		# No steam at the furnace here: it would hide the plate that flies off.
		_burst.call(self, "slam_ring", at, 28)
		_burst.call(self, "slam_dust", at, 18)
	_burst.call(self, "brass_spark", at, 24)
	_idle = 0.0
	if _audio != null:
		_audio.play_at("slammed", at, -2.0, 0.78, "SFX", "smash_crack")
		if phase == 1:
			_audio.play_at("slammed", at, CLANG_DB + _carry(at), CLANG_PITCH, "SFX", "bat_return_clang")
	struck.emit(part, hits >= QUOTAS[phase])


# The load lands a second after the throw, when the ball has rolled on. This gives back what the distance
# takes, so the furnace is heard from where it stands without a look at it.
func _carry(at: Vector3) -> float:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return 0.0
	return clampf(linear_to_db(camera.global_position.distance_to(at) / CLANG_NEAR), 0.0, CLANG_CARRY_DB)


func mouth() -> Vector3:
	return _mouth.global_position


func lift(i: int, ball: Vector3, run) -> void:
	var amount := clampi(roundi(run.mass * Rules.STEAL_SHARE), Rules.STEAL_MIN, Rules.STEAL_MAX)
	var stolen: int = run.lose_scrap(mini(amount, int(run.mass)), ball, "crane")
	loads[i].lift(ball, stolen)
	if _audio != null:
		_audio.play_at("slammed", ball, -4.0, 1.28, "SFX", "womp")


func _hanging(ball: Vector3) -> Node3D:
	var pick: Node3D = null
	for bundle in loads:
		if bundle.droppable() and (pick == null or bundle.global_position.distance_squared_to(ball) > pick.global_position.distance_squared_to(ball)):
			pick = bundle
	return pick


# Nobody came for the cargo. Rattle the farther load, then let it go, so one crane can sweep again.
func rattle_load(ball: Vector3) -> void:
	var bundle := _hanging(ball)
	if bundle == null:
		return
	bundle.rattle()
	if _audio != null:
		_audio.play_at("slammed", bundle.global_position, -5.0, 1.2, "SFX", "womp")


func shake_loose(ball: Vector3) -> int:
	var bundle := _hanging(ball)
	if bundle == null:
		return -1
	bundle.drop(get_parent().ground(bundle.global_position), _load_down)
	return loads.find(bundle)


func _load_down(at: Vector3) -> void:
	_burst.call(self, "slam_dust", at, 18)
	_burst.call(self, "brass_spark", at, 14)
	if _audio != null:
		_audio.play_at("slammed", at, -1.0, 0.7, "SFX", "smash_crack")


func run_up(vent: Node3D, ball: Vector3) -> Vector3:
	var at := vent.global_position
	var line := vent.global_basis.y
	var start := at - line * 31.0
	if ball.distance_to(start) < 7.0:
		_lined_up = vent
	if (ball - at).dot(line) > 3.0:
		_lined_up = null
	return at if _lined_up == vent else start


# A ball that just misses a wheel strikes sparks off its rim, once each pass.
func _brush(ball: Vector3, velocity: Vector3) -> void:
	if _brushed != null:
		var gap := ball.distance_to(_brushed.global_position)
		if not _brushed.visible or gap > VENT_NEAR + 2.0:
			_brushed = null
		elif not _brush_told and gap > _brush_gap + 0.25 and velocity.length_squared() >= 16.0:
			_brush_told = true
			brushes += 1
			var rim := _brushed.global_position.move_toward(ball, 2.2 * WHEEL_SCALE)
			_burst.call(self, "brass_spark", rim, 18)
			if _audio != null:
				_audio.play_at("slammed", rim, -4.0, 1.5, "SFX", "smash_crack")
			if _river != null:
				_river.refuse(_brushed)
		_brush_gap = minf(_brush_gap, gap)
		return
	for vent in vents:
		if vent.visible and ball.distance_to(vent.global_position) < VENT_NEAR:
			_brushed = vent
			_brush_gap = INF
			_brush_told = false
			return


# The closed hull shrugs a ram off. It still has to feel like tons of iron, and it sends the eye on
# to what does count.
func rebuff(ball: Vector3, hull: Vector3, phase: int) -> void:
	rebuffs += 1
	var at := ball + ball.direction_to(hull + Vector3.UP * 2.0)
	_burst.call(self, "slam_ring", at, 20)
	_burst.call(self, "brass_spark", at, 22)
	if _audio != null:
		_audio.play_at("slammed", at, 0.0, 0.58, "SFX", "womp")
	var target := nearest(ball, phase) if phase < 3 else null
	if target == null:
		return
	_burst.call(self, "brass_spark", target.global_position, 10)
	if target is Load:
		target.rattle()


func open_vent(ball: Vector3, velocity: Vector3) -> bool:
	_brush(ball, velocity)
	if _refused != null and ball.distance_squared_to(_refused.global_position) > 64.0:
		_refused = null
	for i in vents.size():
		var at := vents[i].global_position
		var reach := LOOSE_REACH if _loose else WHEEL_REACH
		if vents[i].visible and ball.distance_to(at) <= reach:
			if velocity.length_squared() < 16.0:
				if _refused != vents[i]:
					_refused = vents[i]
					if _audio != null:
						_audio.play_at("slammed", at, -3.0, 1.16, "SFX", "smash_crack")
					if _river != null:
						_river.refuse(_refused)
				return false
			_lined_up = null
			opened |= 1 << i
			vents[i].hide()
			if _river != null:
				_river.flood(i)
			if _audio != null:
				_audio.play_at("slammed", at, -2.0, 1.34, "SFX", "womp")
			if _burst.is_valid():
				_burst.call(self, "steam_puff", at, 20)
			return true
	return false


func cooled(point: Vector3) -> bool:
	var p := to_local(point)
	var index := (0 if p.z >= 0.0 else 3) if p.x >= 0.0 else (1 if p.z >= 0.0 else 2)
	return (opened & (1 << index)) != 0


func nearest(ball: Vector3, phase: int) -> Node3D:
	var target: Node3D = null
	if phase == 2 and is_instance_valid(_lined_up) and _lined_up.visible:
		return _lined_up
	var candidates: Array = vents
	if phase == 1:
		candidates = loads
	for node in candidates:
		if not node.visible or (phase == 1 and node.is_dead()):
			continue
		if target == null or node.global_position.distance_squared_to(ball) < target.global_position.distance_squared_to(ball):
			target = node
	return target


static func impatience(elapsed: float) -> float:
	return smoothstep(PATIENCE, PATIENCE + 3.0, elapsed)


# An impatient charge needs another half second to brake. Commit the
# extra distance when painting the lane, never once the hull is moving.
static func run_on(elapsed: float) -> float:
	return Rules.CHARGE_OVERSHOOT + Rules.CHARGE_SPEED * 0.5 * impatience(elapsed)


# No load in the furnace, no valve, no crash and no hit on the scooter for a long while.
func stuck() -> bool:
	return _since_gain >= _patience


# Which telling of the words is due. They come as a round begins, again for his last plate, and once more to a
# player who then gains nothing for long, or who asks by a shot at the admiral.
func telling(phase: int) -> String:
	var due := "again"
	if _since_gain < _patience * 2.0:
		if hits == 0:
			due = "start"
		elif phase == 3 and last_ask(phase):
			due = "last"
	return due + "_asked" if _pointed else due


# One more of what this phase asks for, and it is over.
func last_ask(phase: int) -> bool:
	return hits == QUOTAS[phase] - 1


# The words for this phase now, not after the long wait.
func explain() -> void:
	_since_gain = maxf(_since_gain, _patience)


# The second horn of two does not come.
func hush_horn() -> void:
	_horn_left = 0.0


func wait_anew() -> void:
	_since_gain = 0.0


func step_horns(dt: float) -> void:
	if _horn_left <= 0.0:
		return
	_horn_left -= dt
	if _horn_left <= 0.0:
		horn(_horn_at)


func no_gain(dt: float) -> void:
	_since_gain += dt


func nudge(dt: float, target: Node3D, elapsed := 0.0) -> void:
	_idle += dt
	var impatient := elapsed >= PATIENCE and elapsed - dt < PATIENCE
	if (_idle < 20.0 and not impatient) or not is_instance_valid(target):
		return
	_idle = 0.0
	reminders += 1
	if _audio != null:
		_audio.play_at("slammed", target.global_position, -3.0, 1.1, "SFX", "womp")
	if _burst.is_valid():
		_burst.call(self, "steam_puff", target.global_position, 14)
	if target is Load:
		target.rattle()
	elif target in vents:
		# Raise the remaining wheels and widen their catch.
		if not _loose:
			_loose = true
			for vent in vents:
				if vent.visible:
					vent.create_tween().tween_property(vent, "scale", Vector3(WHEEL_SCALE * LOOSE_SCALE, 1.0, WHEEL_SCALE * LOOSE_SCALE), 0.4)
		if impatient:
			# Boiler pressure spins every remaining handwheel free.
			for vent in vents:
				if vent.visible:
					_spin(vent, TAU)
			return
		_spin(target, PI * 0.5)


# The admiral hangs over the bowl and nothing can hurt him. A shot that reaches him, or the ball, leaves the mark of a
# hit that changes nothing. The first try in a phase also gets an answer, even with a tool too short to reach him:
# he points at what does count, and the words for the phase come.
func hit_admiral(from: Vector3, to: Vector3, ball: Vector3, target: Node3D) -> bool:
	if _river == null:
		return false
	var chair = _river.chair
	var reached: bool = chair.struck(from, to)
	if not reached and (_pointed or not chair.meant(from, to) or _aims_at(from, to, target)):
		return false
	if reached and _dull_wait <= 0.0:
		_dull_wait = DULL_EVERY_S
		dull_hits += 1
		var at: Vector3 = chair.middle()
		if _dull != null:
			_dull.marks.stamp(chair, at.move_toward(from, 1.5), at.direction_to(ball), 0.5)
		if _audio != null:
			_audio.play_at("strike_deflected", at, 0.0, 1.0, "SFX")
	if not _pointed and is_instance_valid(target):
		_pointed = true
		chair.point(target)
		_burst.call(self, "steam_puff", target.global_position, 14)
		if target is Load:
			target.rattle()
		explain()
	return true


# Who already shoots at what counts needs no pointing.
func _aims_at(from: Vector3, to: Vector3, target: Node3D) -> bool:
	if not is_instance_valid(target):
		return false
	var way := (to - from).slide(Vector3.UP)
	return way.angle_to((target.global_position - from).slide(Vector3.UP)) < deg_to_rad(AIM_AT_TARGET_DEG)


func _spin(vent: Node3D, arc: float) -> void:
	var wheel := vent.find_child("Wheel", true, false)
	if wheel != null:
		wheel.create_tween().tween_property(wheel, "rotation:y", arc, 0.5).as_relative()


func fit_scooter(scooter: Node3D, craft) -> AnimationPlayer:
	var anim := Requisition.dress_scooter(scooter)
	var carrier := scooter
	if anim != null:
		# Keep the original ejection and chase tracks on the sprung chassis.
		carrier = scooter.find_child("ScooterSeat", true, false)
		scooter.find_child("ScooterBody", true, false).hide()
		scooter.find_child("Drums", true, false).hide()
		BossModel.play(anim, "eject")
	else:
		var body := MeshInstance3D.new()
		body.name = "ScooterHullCraft"
		body.mesh = craft.brindle_scooter_hull(Vector3(2.0, 1.0, 2.8))
		body.material_override = Palette.solid(Palette.BRASS)
		scooter.add_child(body)
	var model := _mount(carrier, SCOOTER)
	model.position.y = -0.7
	_lamps["scooter"] = Lamp.fit(scooter, LAMP_SCOOTER, 0.9)
	for id in ["Wheel_F", "Wheel_R"]:
		_wheels.append(model.find_child(id, true, false))
	_stool = model.find_child("Seat", true, false)
	var brace := MeshInstance3D.new()
	var spar := BoxMesh.new()
	spar.size = Vector3(0.38, 1.0, 0.41)
	brace.mesh = spar
	brace.material_override = Palette.solid(Palette.CHARCOAL)
	brace.hide()
	scooter.add_child(brace)
	_spar = brace
	for i in loads.size():
		var cache := model.find_child("Case_%d" % (i + 1), true, false) as Node3D
		cache.visible = loads[i].stolen > 0
		if cache.visible:
			_cases.append(cache)
			_packed += 1
	return anim


# The rider pitches forward on a sprung arm when the wheels land.
# Keep the deck and the collision body on their committed path.
func settle_seat(scooter: Node3D, elapsed: float, distance: float) -> void:
	for wheel in _wheels:
		wheel.rotate_x(-distance / 0.68)
	if elapsed > 2.5:
		return
	var rider = scooter.get_node_or_null("Admiral")
	if rider == null:
		return
	if not is_instance_valid(_rider_shape):
		_rider_shape = CollisionShape3D.new()
		_rider_shape.name = "RiderShape"
		_rider_shape.shape = CapsuleShape3D.new()
		_rider_shape.shape.radius = RIDER_R
		_rider_shape.shape.height = RIDER_H
		scooter.add_child(_rider_shape)
	var travel := smoothstep(0.0, 0.22, elapsed) * (1.0 - smoothstep(1.15, 2.4, elapsed))
	rider.absorb_landing(travel)
	_rider_shape.transform = rider.torso()
	var foot := scooter.to_local(_stool.get_parent_node_3d().to_global(Vector3(-2.75, 3.03, 1.2)))
	var seat: Vector3 = rider.position - Vector3.UP * 0.75
	_stool.global_position = scooter.to_global(seat)
	var arm := seat - foot
	_spar.visible = arm.length_squared() > 0.001
	if not _spar.visible:
		return
	_spar.position = foot + arm * 0.5
	_spar.basis = Basis(Quaternion(Vector3.UP, arm.normalized())).scaled_local(Vector3(1, arm.length(), 1))


# While he spins off and flees he cannot be caught, and his body would swing round into the ball.
func rider_passes(on: bool) -> void:
	if is_instance_valid(_rider_shape):
		_rider_shape.disabled = on


# The ball is on him, not on the scooter below him.
func meets_rider(ball: Vector3) -> bool:
	return is_instance_valid(_rider_shape) and not _rider_shape.disabled and _rider_gap(ball).length() <= RIDER_R + RIDER_NEAR


# From above on him: the ball stands on his head or his shoulders.
func over_rider(ball: Vector3) -> bool:
	return meets_rider(ball) and _rider_gap(ball).normalized().y >= RIDER_TOP


# From the middle line of his body to the ball.
func _rider_gap(ball: Vector3) -> Vector3:
	var body := _rider_shape.global_transform
	var reach := body.basis.y * (RIDER_H * 0.5 - RIDER_R)
	return ball - Geometry3D.get_closest_point_to_segment(ball, body.origin - reach, body.origin + reach)


func shed_case(at: Vector3) -> bool:
	if _cases.is_empty():
		return false
	_idle = 0.0
	var cache: Node3D = _cases.pop_back()
	_burst.call(self, "brass_spark", at, 20)
	cache.reparent(self)
	LoosePaint.wear(cache)
	var tween := cache.create_tween()
	tween.tween_property(cache, "global_position", at + Vector3.UP * 3.0, 0.25)
	tween.tween_property(cache, "scale", Vector3.ONE * 0.01, 0.34)
	tween.tween_callback(cache.queue_free)
	if _audio != null:
		_audio.play_at("slammed", at, -2.0, 1.12, "SFX", "smash_crack")
	return true


func cooling(dt: float, phase: int, ball: Vector3) -> void:
	_dull_wait -= dt
	if _river != null:
		_river.chair.travel(ball, get_viewport().get_camera_3d(), dt)
	if phase == 1 or phase == 3:
		# The bowl floor is well below the deck. Present the opening
		# broadside at ball height, then turn to meet a taut line.
		var aim := ball
		for cargo in loads:
			if cargo.hooked:
				aim = cargo.global_position
				break
		var face := mouth().direction_to(aim).slide(Vector3.UP)
		if face.length_squared() > 0.02:
			var local := _mouth.get_parent_node_3d().global_basis.inverse() * face
			var turn := Basis.looking_at(local) * Basis(Vector3.RIGHT, -PI * 0.5)
			_mouth.basis = _mouth.basis.slerp(turn, minf(1.0, dt * 5.0))
	if phase == 3:
		_mist -= dt
		if _mist <= 0.0:
			_mist = 0.34
			_burst.call(self, "steam_puff", mouth() + Vector3.UP * 2.6, 12)
			_burst.call(self, "steam_puff", mouth() + Vector3.UP * 6.0, 6)
	if phase != 2 or opened == 0:
		return
	_mist -= dt
	if _mist > 0.0:
		return
	_mist = 0.29
	_jet += 1
	for i in 4:
		if opened & (1 << i):
			var angle := (i + (0.15 if _jet % 2 == 0 else 0.85)) * PI / 2.0
			var at := Vector3.RIGHT.rotated(Vector3.UP, -angle) * (18.0 if _jet % 3 == 0 else 33.0)
			_burst.call(self, "steam_puff", to_global(at + Vector3.UP * 0.28), 5)


func shutdown() -> void:
	_sight.rout = true
	if _lighting != null:
		_lighting.extinguish()
	for i in 4:
		_burst.call(self, "steam_puff", mouth() + Vector3.RIGHT.rotated(Vector3.UP, i * PI / 2.0) * 2.0, 16)
	if _audio != null:
		_audio.play_at("slammed", mouth(), -1.0, 0.64, "SFX", "womp")


# The lamp of the tool behind this blow. One that sweeps or runs keeps its lamp to the end of its way.
func _warn_lamp(mark) -> void:
	var id: String = mark.attack_id
	var tool := "slag" if id.begins_with("slag") else ("scooter" if id == "charge" and _lamps.has("scooter") else id)
	if _lamps.has(tool) and is_instance_valid(_lamps[tool]):
		_lamps[tool].watch(mark, id.begins_with("crane") or id == "charge")


func step_lamps(delta: float) -> void:
	for lamp in _lamps.values():
		if is_instance_valid(lamp):
			lamp.step(delta)


func lamp(tool: String) -> Node3D:
	return _lamps.get(tool)


func signal_order(mark) -> void:
	_warn_lamp(mark)
	if _river != null:
		_river.chair.warn(mark.warn_seconds)
	if _audio != null and mark.attack_id == "slag_ring_bank":
		_audio.play_at("boss_attack_telegraphed", mouth(), 0.0, 1.0, "SFX", "tele_slag_ring")


func board_scooter(fallback: Vector3) -> Vector3:
	if _river == null:
		return fallback
	# Launch the rider from the seat he occupied, not a second seat above it.
	return _river.chair.global_position - (_stool.position + Vector3.UP * 0.75)


# Steer during the ejection arc. If the ball crosses the landing line
# at the last moment, finish the turn on the ring at the same rate.
static func scooter_facing(current: float, ahead: Vector3, delta: float) -> Basis:
	var yaw := atan2(-ahead.x, -ahead.z)
	return Basis(Vector3.UP, rotate_toward(current, yaw, TAU * delta / Rules.EJECT_FLIGHT))


static func flight(arena, origin: Vector3, to: Vector3, f: float) -> Vector3:
	# Boost out early, then coast down to the locked landing spot.
	var arc := 4.0 * f * (1.0 - f)
	var at := origin.lerp(to, f + 0.22 * arc)
	# Start exactly on the hanging seat. Raising the whole scooter to
	# clear the outer bank on frame one throws the cap out of view.
	var height := lerpf(origin.y, to.y, f * f) + 0.28 * arc
	at.y = lerpf(height, maxf(arena.ground(at) + 0.7, height), smoothstep(0.0, 0.28, f))
	return at


func horn(at: Vector3, wait := 0.0) -> void:
	if wait > 0.0:
		_horn_left = wait
		_horn_at = at
		return
	horns += 1
	if _audio != null:
		_audio.play_at("boss_attack_telegraphed", at, 1.0, 1.0, "SFX", HORN)


# He holds a charge back: the furnace revs up from his side and iron scrapes under his keel.
func rev(ship, on: bool) -> void:
	if ship.revving() == on:
		return
	ship.rev(on)
	if not on:
		return
	var at: Vector3 = ship.global_position
	for side: float in [-1.0, 1.0]:
		var keel: Vector3 = at + (ship.heading.cross(Vector3.UP) as Vector3) * side * Requisition.HULL.x * 0.5 + Vector3.UP * 0.4
		_burst.call(self, "brass_spark", keel, 18)
		_burst.call(self, "slam_dust", keel, 10)
	if _audio != null:
		_audio.play_at("boss_attack_telegraphed", at, -3.0, 1.35, "SFX", "tele_charge")


func exposed() -> bool:
	return returning() or not loads[0].is_dead() or not loads[1].is_dead()


func returning() -> bool:
	return loads[0].airborne() or loads[1].airborne()


func orbit_rate() -> float:
	return lerpf(1.0, 0.38, smoothstep(8.0, 16.0, _idle))


func drop_booms(ship: Node3D) -> void:
	for i in loads.size():
		if loads[i].stolen == 0:
			continue
		var jib := _mount(self, JIB)
		var at: Vector3 = ship.magnets[i].global_position
		var out := ship.global_position.direction_to(at).slide(Vector3.UP).normalized()
		jib.global_transform = Transform3D(Basis.looking_at(out), at)
		var bank := at + out * 3.0
		bank.y = get_parent().ground(bank) + 1.04
		var fall := jib.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.tween_property(jib, "global_position", bank, 0.75)
		_jibs.append(jib)
		_sight.guard(jib.find_child("FallenJib", true, false))


# Sweep the bow along the committed lane against each shoe and lattice.
# Choose the first contact before painting the lane, never retarget mid-run.
static func in_lane(p: Vector3, from: Vector3, heading: Vector3, half: float, width: float) -> bool:
	var offset := p - from
	return offset.dot(heading) >= -half and absf(offset.dot(heading.cross(Vector3.UP))) <= width + 0.7


# Booms, ramps and kickers under the running hull break up. They cost him nothing and count for nobody.
func plough(at: Vector3, heading: Vector3, half: float, width: float) -> void:
	for middle in get_parent().smash(at, heading, Vector2(width, half)):
		_burst.call(self, "slam_dust", middle, 26)
		_burst.call(self, "slam_ring", middle, 22)
		_burst.call(self, "brass_spark", middle, 30)
		scatter_sheets(middle, heading)
		if _audio != null:
			_audio.play_at("slammed", middle, 0.0, 0.62, "SFX", "smash_crack")
	for jib in _jibs:
		if not jib.visible:
			continue
		for n in 9:
			var p := jib.to_global(Vector3.FORWARD * n)
			if in_lane(p, at, heading, half, width) and (p - at).dot(heading) <= half:
				crush({"part": jib, "at": p})
				break


# The sheet iron flies ahead of the bow.
func scatter_sheets(middle: Vector3, heading: Vector3) -> void:
	if MotionPrefs.reduced_motion:
		return
	for i in 7:
		var sheet := MeshInstance3D.new()
		var plate := BoxMesh.new()
		plate.size = Vector3(1.4 + 0.5 * (i % 3), 0.14, 2.6 - 0.4 * (i % 2))
		sheet.mesh = plate
		sheet.material_override = Palette.solid(Palette.RUST if i % 2 == 0 else Palette.CHARCOAL)
		add_child(sheet)
		LoosePaint.own(sheet.material_override, LoosePaint.clearance(plate.size.z))
		var side := heading.cross(Vector3.UP) * (i - 3.0) * 2.4
		var launch := heading * (13.0 + 2.0 * (i % 3)) + side + Vector3.UP * (8.0 + 1.5 * (i % 4))
		var axis := Vector3(1.0, 0.4 * (i - 3.0), 0.7).normalized()
		sheet.create_tween().tween_method(func(t: float):
			sheet.global_transform = Transform3D(Basis(axis, 7.0 * t), middle + side * 0.3 + launch * t + Vector3.DOWN * 13.0 * t * t), 0.0, 1.5, 1.5)
		sheet.create_tween().tween_callback(sheet.queue_free).set_delay(1.5)


static func travel_to_rim(arena, from: Vector3, heading: Vector3) -> float:
	var p := Vector2(from.x - arena.global_position.x, from.z - arena.global_position.z)
	var d := Vector2(heading.x, heading.z)
	var b := p.dot(d)
	var c := p.length_squared() - Rules.CHARGE_STOP_R * Rules.CHARGE_STOP_R
	return maxf(0.0, -b + sqrt(maxf(0.0, b * b - c)))


# Where a run may end: never with the hull inside a ramp, a kicker or a mast. He runs on past one
# if the bowl leaves room, or pulls up in front of it.
static func pull_up(arena, from: Vector3, heading: Vector3, length: float, half: Vector2, shortest: float, longest: float) -> float:
	for step in 40:
		for candidate: float in [length + step, length - step]:
			if candidate >= shortest and candidate <= longest and arena.stands_clear(from + heading * candidate, heading, half):
				return candidate
	return length


# The lane that runs past the ball and into the wall: the straightest one with a run-up, no mast in it
# and the ball's place still inside. It digs in up to two metres deeper to end clear. Empty if there is none.
static func wall_run(arena, from: Vector3, heading: Vector3, aim: Vector3, half: Vector2) -> Dictionary:
	var to_aim := (aim - from).slide(Vector3.UP)
	for step in 90:
		var near := false
		for side: float in [1.0, -1.0]:
			var turned := heading.rotated(Vector3.UP, deg_to_rad(side * step))
			if to_aim.dot(turned) < 0.0 or absf(to_aim.dot(turned.cross(Vector3.UP))) > half.x:
				continue
			near = true
			for deeper in 3:
				var length: float = travel_to_rim(arena, from, turned) + deeper
				if length >= RUN_UP and arena.lane_misses_masts(from, turned, length, half) \
						and arena.stands_clear(from + turned * length, turned, half):
					return {"heading": turned, "length": length, "into_wall": true}
		if not near:
			break
	return {}


# A run with nothing to win for either side: it stops on the floor, well short of the wall, with no
# mast in it. From the wall itself he swings round until he has room.
static func short_run(arena, from: Vector3, heading: Vector3, wanted: float, half: Vector2, shortest: float) -> Dictionary:
	# Standing against a mast every line grazes it. Then only the place where he stops has to be clear.
	for grazes in [false, true]:
		for step in 91:
			for side: float in [1.0, -1.0]:
				var turned := heading.rotated(Vector3.UP, deg_to_rad(side * step * 2.0))
				var room := travel_to_rim(arena, from, turned) - WALL_NEAR - 1.0
				if room < shortest * 2.0:
					continue
				var length := pull_up(arena, from, turned, clampf(wanted, shortest, room), half, shortest, room)
				if (grazes or arena.lane_misses_masts(from, turned, length, half)) and arena.stands_clear(from + turned * length, turned, half):
					return {"heading": turned, "length": length, "into_wall": false}
	return {"heading": heading, "length": shortest, "into_wall": false}


# Hits still owed in this phase: loads, then valves, then crashes. The bar loses one piece for each.
func tally(phase: int) -> Dictionary:
	# Each case of stolen scrap on the scooter is one hit, and the admiral himself the last.
	if phase == QUOTAS.size():
		return {"of": _packed + 1, "left": _cases.size() + 1}
	if phase < 1 or phase > QUOTAS.size():
		return {}
	return {"of": QUOTAS[phase], "left": QUOTAS[phase] - hits}


func crush(obstacle_hit: Dictionary) -> void:
	obstacle_hit.part.hide()
	_burst.call(self, "brass_spark", obstacle_hit.at, 28)


# The wreck has only two boils left once the admiral abandons ship.
static func bank_ready(phase: int, elapsed: float) -> bool:
	var since_launch := elapsed - Rules.EJECT_FLIGHT
	return since_launch >= 0.0 and (phase == 3 or (phase == 4 and since_launch < 2.0 * (Rules.SLAG_WARN + BANK_LIVE + BANK_GAP)))


# Where a run that starts in `warn` seconds meets a ball that keeps its line at the speed it has. Nothing
# rolls through his hull, so a ball coming at him is met where it would touch.
static func cut_off(arena, ball: Vector3, velocity: Vector3, from: Vector3, warn: float, reach: float, body: float, bend := 0.0) -> Vector3:
	var meets := func(time: float) -> bool:
		var gap := (ahead(arena, ball, velocity, time, bend) - from).slide(Vector3.UP).length()
		return gap <= body or (time >= warn and gap <= reach + Rules.CHARGE_SPEED * (time - warn))
	var late := 0.0
	while late < CUT_MAX_S and not meets.call(late):
		late += CUT_STEP_S
	var early := maxf(0.0, late - CUT_STEP_S)
	for i in 6:
		var mid := (early + late) * 0.5
		if meets.call(mid):
			late = mid
		else:
			early = mid
	return ahead(arena, ball, velocity, late, bend)


# Follow the tangent around the bank rather than projecting straight
# through its wall. Lock the leading third of the bowl for the whole pour.
static func heat_bank(mark, arena, ball: Vector3, velocity: Vector3, abandoned := false) -> void:
	var offset: Vector3 = (ball - arena.global_position).slide(Vector3.UP)
	var angle := atan2(offset.z, offset.x)
	var speed := Vector3(-sin(angle), 0.0, cos(angle)).dot(velocity)
	var radius := clampf(offset.length(), arena.FLOOR_R, arena.BANK_R)
	var ahead := angle + BANK_LEAD * speed / radius
	var side := -1.0 if speed < 0.0 else 1.0
	# A stationary ball has no leading side. Centre the pour over it.
	var span: float = BANK_SPAN * BigBlow.wider(mark.big)
	var start := ahead - side * span * 0.5 * (1.0 - smoothstep(0.0, 8.0, absf(speed)))
	mark.commit_sector("slag_ring_bank", mark.Threat.Type.INSTANT, arena.global_position,
		Vector2(arena.FLOOR_R - BANK_RUNOFF, arena.BANK_R - 3.0), start, start + side * span,
		Rules.SLAG_REACH, Rules.SLAG_WARN + BigBlow.longer(mark.big), RESIDUAL_HEAT if abandoned else BANK_LIVE)


# Cut across the run to the other hook. Aim once, before painting
# the strip, and never chase a player who changes course afterwards.
func sweep_line(pivot: Vector3, ball: Vector3, velocity: Vector3) -> Vector3:
	var at := ball
	var bundle := nearest(ball, 1)
	if bundle != null:
		var path := (bundle.global_position - ball).slide(Vector3.UP)
		at += path.limit_length(minf(14.0, velocity.length() * 1.15))
	else:
		at += (velocity * 0.65).limit_length(10.0)
	return (at - pivot).slide(Vector3.UP)


# Where the ball will be if it keeps its line: straight across the floor, or on round the curve it is
# rolling at `bend` radians a second, and round the bowl on the bank.
static func ahead(arena, ball: Vector3, velocity: Vector3, seconds: float, bend := 0.0) -> Vector3:
	var flat := velocity.slide(Vector3.UP)
	var radius: float = arena.radius_of(ball)
	var curved := minf(seconds, BEND_MOST / maxf(absf(bend), 0.001))
	var straight := ball + flat * seconds
	if absf(bend) > 0.05:
		var turned := flat.rotated(Vector3.UP, -bend * curved)
		straight = ball + (flat.cross(Vector3.UP) - turned.cross(Vector3.UP)) / bend + turned * (seconds - curved)
	if radius > arena.FLOOR_R - 4.0:
		var angle: float = arena.angle_of(ball)
		var along: float = flat.dot(arena.tangent(angle))
		var climb: float = flat.dot(arena.dir(angle))
		var out := clampf(radius + climb * seconds * 0.5, arena.FLOOR_R - 6.0, arena.BANK_R - 3.0)
		if climb > -6.0:
			return arena.point_at(angle + along * seconds / maxf(radius, 1.0), out)
	var r := minf(arena.radius_of(straight), arena.BANK_R - 3.0)
	return arena.point_at(arena.angle_of(straight), r)


# A smash into the scooter goes on along the bank behind him, low and never out over the rim. The faster
# the ball, the more the round of the bowl carries it up by itself.
static func smash_way(arena, at: Vector3, velocity: Vector3, his_way: float) -> Vector3:
	var speed := maxf(velocity.length(), SMASH_HOP * 2.0)
	var angle: float = arena.angle_of(at)
	var along: float = velocity.dot(arena.tangent(angle))
	var climb := clampf(velocity.dot(arena.dir(angle)), -speed * 0.5, 9.0 - 0.3 * speed)
	var run := sqrt(speed * speed - climb * climb - SMASH_HOP * SMASH_HOP) * signf(along if absf(along) > 2.0 else his_way)
	return arena.tangent(angle) * run + arena.dir(angle) * climb + Vector3.UP * SMASH_HOP


static func sweep_band(distance: float) -> Vector2:
	# Run the carriage out along the jib before the tell. The marked
	# strip stays the same width and remains fixed once committed.
	var extension := clampf(distance - 12.0, 0.0, 21.0)
	return Rules.CRANE_BAND + Vector2.ONE * extension


func landing_mark(arena, angle: float) -> Node3D:
	var to: Vector3 = arena.point_at(angle, Rules.SCOOTER_RING, 0.7)
	var h = Hazard.new()
	h.ground = arena.ground
	h.color = Palette.SAND
	h.commit_annulus("eject_landing", Hazard.Threat.Type.INSTANT, Vector3(to.x, arena.ground(to), to.z),
		Vector2(0.0, Rules.SCOOTER_LANDING), Rules.SCOOTER_LANDING, Rules.EJECT_FLIGHT, EJECT_MARK_LIVE)
	arena.add_child(h)
	return h


static func landing(arena, ball: Vector3, velocity: Vector3) -> float:
	var angle: float = arena.angle_of(ball)
	var along: float = arena.tangent(angle).dot(velocity)
	var side := 1.0 if along >= 0.0 else -1.0
	# Leave the landing spot ahead of a rider who holds the same bank
	# line throughout the flight. The mark never follows a dodge.
	var travel := clampf(along, -28.0, 28.0) * Rules.EJECT_FLIGHT
	return angle + travel / Rules.SCOOTER_RING + side * 0.34


# A bump throws him into one full turn.
static func spin(eject: Dictionary) -> void:
	eject["spin_left"] = 0.0 if MotionPrefs.reduced_motion or float(eject.get("flee", FLEE_SPEED)) > SPIN_BELOW else TAU


# Which way he faces after this step on his ring. While he spins the road does not steer him: turn and steering never add up.
static func facing_on_ring(eject: Dictionary, yaw: float, road: Vector3, speed: float, delta: float) -> float:
	var left := float(eject.get("spin_left", 0.0))
	if left <= 0.0:
		return scooter_facing(yaw, road, delta * 1.6).get_euler().y
	var rate := minf(minf(SPIN_RATE, (POINT_MPS - speed) / CORNER_M), sqrt(2.0 * SPIN_BRAKE * left) + 0.5)
	var step := minf(left, rate * delta)
	eject["spin_left"] = left - step
	return yaw + step


# He looks over his shoulder at a ball that comes close, and leans on the horn. Closer is quicker and shriller.
func honk(at: Vector3, ball: Vector3, delta: float) -> void:
	_honk -= delta
	var gap := at.distance_to(ball)
	if gap > HONK_NEAR or _honk > 0.0:
		return
	var fear := 1.0 - gap / HONK_NEAR
	_honk = lerpf(0.9, 0.28, fear)
	_burst.call(self, "steam_puff", at + Vector3.UP * 1.4, 4)
	if _audio != null:
		_audio.play_at("boss_attack_telegraphed", at, -5.0, 1.5 + 0.6 * fear, "SFX", "tele_charge_wall")


func about_turn(at: Vector3) -> void:
	_burst.call(self, "slam_dust", at, 12)
	_burst.call(self, "brass_spark", at, 10)
	if _audio != null:
		_audio.play_at("slammed", at, -4.0, 1.7, "SFX", "womp")


static func pace(eject: Dictionary, clock: float, phase_clock: float, gap: float) -> float:
	var burn: float = float(eject.get("boost_until", -1.0)) - clock
	if burn > 0.0:
		return float(eject.get("flee", FLEE_SPEED)) * lerpf(0.8, 1.0, smoothstep(0.0, 0.6, burn))
	# With the ball on his tail he can just outrun a cruise. That lasts one good breath, then he is winded.
	var winded := maxf(smoothstep(9.0, 18.0, gap), smoothstep(6.0, 16.0, phase_clock))
	var speed := lerpf(NEAR_SPEED, Rules.SCOOTER_SPEED, winded)
	speed = lerpf(speed, Rules.SCOOTER_MIN_SPEED, smoothstep(20.0, 30.0, phase_clock))
	if clock < eject.get("slow_until", -1.0):
		speed = maxf(Rules.SCOOTER_MIN_SPEED, speed * Rules.SCOOTER_SLOW)
	return speed


# The nearest edge can be behind a ball already leaving the mark.
# Choose a clear exit along the roll before asking for the shove.
func slag_exit(mark, ball: Vector3, drift: Vector3, clear_arc: Callable) -> Vector3:
	var offset := (ball - global_position).slide(Vector3.UP)
	var out := offset.normalized()
	var toward := out if mark.attack_id == "slag_ring_inner" or offset.length() >= (mark.r_in + mark.r_out) * 0.5 else -out
	var across := Vector3.UP.cross(out)
	for candidate: Vector3 in [toward, -toward, across, -across]:
		if candidate.dot(drift) >= -1.0 and clear_arc.call(ball, candidate * Rules.SLAG_BOUNCE_OUT + Vector3.UP * Rules.SLAG_BOUNCE_UP):
			return candidate
	return drift.normalized() if drift.length() > 2.0 else toward


static func charge_exit(mark, ball: Vector3, drift: Vector3) -> Vector3:
	var crossing := drift.dot(mark.side())
	var lateral: float = crossing if absf(crossing) > 2.0 else mark.lane_lateral(ball)
	return mark.side() * (1.0 if lateral >= 0.0 else -1.0)
