extends Node3D

signal struck(part: String, broken: bool)

const Requisition := preload("res://src/boss/requisition.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const View := preload("res://src/boss/brindle_view.gd")
const Load := preload("res://src/boss/crane_load.gd")
const Palette := preload("res://src/core/palette.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const BANK_LIVE := Rules.SLAG_LIVE
const BANK_GAP := 3.1
const BANK_LEAD := 1.5
const BANK_SPAN := TAU / 3.0
const QUOTAS := [0, 4, 4, 6]
const VALVE_SKEW := [0.48, -0.48, 0.48, -0.48]
var loads: Array[Load] = []
var vents: Array[Node3D] = []
var opened := 0
var _lined_up: Node3D
var _loose := false
var hits := 0
var reminders := 0
var _burst: Callable
var _idle := 0.0
var _audio
var _mouth: MeshInstance3D
var _river
var _lighting
var _sight: View
var _jibs: Array[MeshInstance3D] = []
var _mist := 0.0
var _jet := 0
var _cases: Array[Node3D] = []
var _stool: MeshInstance3D
var _spar: MeshInstance3D


func build(arena, ship, ctx, burst: Callable) -> void:
	_burst = burst
	name = "RiverWorks"
	arena.add_child(self)
	var presentation = ctx.root.get("presentation")
	_audio = presentation.audio if presentation != null else null
	for i in 2:
		var bundle := Load.new()
		add_child(bundle)
		bundle.build(ctx.events)
		loads.append(bundle)
	for degrees in arena.VENT_ANGLES:
		var vent := MeshInstance3D.new()
		vent.name = "Quench"
		var wheel := TorusMesh.new()
		wheel.outer_radius = 2.5
		wheel.inner_radius = 1.8
		vent.mesh = wheel
		vent.material_override = Palette.unshaded(Palette.ARC)
		add_child(vent)
		vent.global_position = arena.point_at(deg_to_rad(degrees), arena.VENT_R, 2.5)
		var axis := (vent.global_position - global_position).slide(Vector3.UP).normalized()
		axis = axis.rotated(Vector3.UP, VALVE_SKEW[vents.size()])
		vent.global_basis = Basis.looking_at(-axis) * Basis(Vector3.RIGHT, PI / 2)
		vents.append(vent)
	_mouth = MeshInstance3D.new()
	_mouth.name = "FurnaceThroat"
	var lip := CylinderMesh.new()
	lip.top_radius = 1.95
	lip.bottom_radius = 1.95
	lip.height = 0.08
	_mouth.mesh = lip
	_mouth.material_override = Palette.unshaded(Palette.HAZARD)
	ship.add_child(_mouth)
	_mouth.position = Vector3(0.0, 11.8, 3.0)
	_lighting = arena.get_node_or_null("BowlLighting")
	if _lighting != null:
		_lighting.mount(_mouth)
	_river = arena.get_node_or_null("RiverIntake")
	if _river != null:
		_river.fit(_mouth, vents)
	_sight = View.new()
	_sight.name = "Sightline"
	add_child(_sight)
	_sight.bind(arena, ctx.player, ship)


func enter(phase: int) -> void:
	hits = 0
	_loose = false
	_lined_up = null
	if _river != null:
		_river.chair.occupied(phase < 4)
		_river.stoke(phase == 3)
	if _mouth != null:
		_mouth.basis = Basis(Vector3.RIGHT, -PI * 0.5)
	if phase <= 2:
		opened = 0
	_idle = 0.0
	for vent in vents:
		vent.visible = phase == 2
	for bundle in loads:
		bundle.retire()
	if _mouth != null:
		_mouth.visible = true


func score(phase: int, at: Vector3, part := "cockpit") -> void:
	if hits >= QUOTAS[phase]:
		return
	hits += 1
	if phase == 1 and _lighting != null:
		_lighting.fracture(hits)
	_burst.call(self, "brass_spark", at, 24)
	_idle = 0.0
	if _audio != null:
		_audio.play_at("slammed", at, -2.0, 0.78, "SFX", "smash_crack")
	struck.emit(part, hits >= QUOTAS[phase])


func mouth() -> Vector3:
	return _mouth.global_position


func lift(i: int, ball: Vector3, run) -> void:
	var amount := clampi(roundi(run.mass * Rules.STEAL_SHARE), Rules.STEAL_MIN, Rules.STEAL_MAX)
	var stolen: int = run.lose_scrap(mini(amount, int(run.mass)), ball, "crane")
	loads[i].lift(ball, stolen)
	if _audio != null:
		_audio.play_at("slammed", ball, -4.0, 1.28, "SFX", "womp")


func run_up(vent: Node3D, ball: Vector3) -> Vector3:
	var at := vent.global_position
	var line := vent.global_basis.y
	var start := at - line * 31.0
	if ball.distance_to(start) < 7.0:
		_lined_up = vent
	if (ball - at).dot(line) > 3.0:
		_lined_up = null
	return at if _lined_up == vent else start


func open_vent(ball: Vector3, velocity: Vector3) -> bool:
	if velocity.length() < 4.0:
		return false
	for i in vents.size():
		var at := vents[i].global_position
		var reach_squared := 28.09 if _loose else 18.0
		if vents[i].visible and ball.distance_squared_to(at) <= reach_squared:
			# Hit the wheel face down its feed line. A fast, glancing
			# ram can also knock the pawl out of the way.
			var outward := vents[i].global_basis.y
			if not _loose and velocity.normalized().dot(outward) < 0.60 and velocity.length() < 24.0:
				continue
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


func nudge(dt: float, target: Node3D) -> void:
	_idle += dt
	if _idle < 20.0 or not is_instance_valid(target):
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
		# Twenty seconds without a quench blows the pawls off the
		# remaining wheels. Now even a side swipe can turn them.
		if not _loose:
			_loose = true
			for vent in vents:
				if vent.visible:
					vent.create_tween().tween_property(vent, "scale", Vector3(1.28, 1.0, 1.28), 0.4)
		var wheel := target.get_node_or_null("Spokes")
		if wheel != null:
			wheel.create_tween().tween_property(wheel, "rotation:y", PI * 0.5, 0.5).as_relative()


func fit_scooter(scooter: Node3D, craft) -> AnimationPlayer:
	var body := MeshInstance3D.new()
	body.name = "ScooterHullCraft"
	body.mesh = craft.brindle_scooter_hull(Vector3(2.0, 1.0, 2.8))
	body.material_override = craft.craft_shader_material("brindle_scooter_brass", "oxidized_hull_plating", Palette.BRASS, Palette.AMBER, 0.44, 0.68, Palette.AMBER, 0.8)
	scooter.add_child(body)
	var anim := Requisition.dress_scooter(scooter)
	if anim != null:
		BossModel.hide_primitive(body)
		BossModel.play(anim, "eject")
	for child in scooter.get_children():
		if child is Node3D and not child is CollisionShape3D:
			child.scale *= 1.5
	var stool := MeshInstance3D.new()
	var seat := BoxMesh.new()
	seat.size = Vector3(3.26, 0.46, 2.0)
	stool.mesh = seat
	stool.position = Vector3(-2.75, 3.03, 1.2)
	stool.material_override = Palette.solid(Palette.BRASS)
	scooter.add_child(stool)
	_stool = stool
	var brace := MeshInstance3D.new()
	var spar := BoxMesh.new()
	spar.size = Vector3(0.86, 3.75, 0.89)
	brace.mesh = spar
	brace.position = Vector3(-1.56, 1.6, 1.2)
	brace.rotation.z = 0.68
	brace.material_override = Palette.solid(Palette.CHARCOAL)
	scooter.add_child(brace)
	_spar = brace
	# Keep the pennant above the shell but below the rider's face.
	var mast := MeshInstance3D.new()
	var pole := CylinderMesh.new()
	pole.top_radius = 0.055
	pole.bottom_radius = 0.105
	pole.height = 3.6
	mast.mesh = pole
	mast.material_override = Palette.solid(Palette.BRASS)
	mast.position = Vector3(1.55, 1.65, 1.2)
	scooter.add_child(mast)
	for side in [-1.0, 1.0]:
		var flag := MeshInstance3D.new()
		var tail := BoxMesh.new()
		tail.size = Vector3(0.12, 0.49, 2.7)
		flag.mesh = tail
		flag.material_override = Palette.unshaded(Palette.AMBER)
		flag.position = Vector3(0, 1.15 + side * 0.42, 1.25)
		flag.rotation.x = -side * 0.15
		mast.add_child(flag)
	for i in loads.size():
		if loads[i].stolen == 0:
			continue
		var cache := MeshInstance3D.new()
		cache.name = "SalvageCase%d" % i
		var drum := CylinderMesh.new()
		drum.top_radius = 0.76
		drum.bottom_radius = 0.66
		drum.height = 2.2
		cache.mesh = drum
		cache.material_override = Palette.solid(Palette.BRASS)
		cache.position = Vector3(-1.55 if i == 0 else 1.55, 0.45, 0.48)
		cache.rotation.x = PI * 0.5
		scooter.add_child(cache)
		_cases.append(cache)
	return anim


# The rider pitches forward on a sprung arm when the wheels land.
# Keep the deck and the collision body on their committed path.
func settle_seat(scooter: Node3D, elapsed: float) -> void:
	if elapsed > 2.5:
		return
	var rider = scooter.get_node_or_null("Admiral")
	if rider == null:
		return
	var travel := smoothstep(0.0, 0.22, elapsed) * (1.0 - smoothstep(1.15, 2.4, elapsed))
	rider.absorb_landing(travel)
	_stool.position = rider.position - Vector3.UP * 0.75
	var foot := Vector3(-0.38, 0.14, 1.2)
	var arm := _stool.position - foot
	_spar.position = foot + arm * 0.5
	_spar.basis = Basis(Quaternion(Vector3.UP, arm.normalized())).scaled_local(Vector3(1, arm.length() / 3.75, 1))


func shed_case(at: Vector3) -> bool:
	if _cases.is_empty():
		return false
	_idle = 0.0
	var cache: Node3D = _cases.pop_back()
	_burst.call(self, "brass_spark", at, 20)
	cache.reparent(self)
	var tween := cache.create_tween()
	tween.tween_property(cache, "global_position", at + Vector3.UP * 3.0, 0.25)
	tween.tween_property(cache, "scale", Vector3.ONE * 0.01, 0.34)
	tween.tween_callback(cache.queue_free)
	if _audio != null:
		_audio.play_at("slammed", at, -2.0, 1.12, "SFX", "smash_crack")
	return true


func cooling(dt: float, phase: int, ball: Vector3) -> void:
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
	_sight.focus = null
	_sight.rout = true
	if _lighting != null:
		_lighting.extinguish()
	for i in 4:
		_burst.call(self, "steam_puff", mouth() + Vector3.RIGHT.rotated(Vector3.UP, i * PI / 2.0) * 2.0, 16)
	if _audio != null:
		_audio.play_at("slammed", mouth(), -1.0, 0.64, "SFX", "womp")


func watch(focus: Node3D, phase: int) -> void:
	_sight.focus = _mouth if phase == 1 and returning() else focus


func signal_order(mark) -> void:
	if _river != null:
		_river.chair.warn(mark.warn_seconds)
	if _audio != null and mark.attack_id == "slag_ring_bank":
		_audio.play_at("boss_attack_telegraphed", mouth(), 0.0, 1.0, "SFX", "tele_slag_ring")


func board_scooter(fallback: Vector3) -> Vector3:
	if _river == null:
		return fallback
	# Launch the rider from the seat he occupied, not a second seat above it.
	return _river.chair.global_position - (_stool.position + Vector3.UP * 0.75)


static func flight(arena, origin: Vector3, to: Vector3, f: float) -> Vector3:
	# Boost out early, then coast down to the locked landing spot.
	var arc := 4.0 * f * (1.0 - f)
	var at := origin.lerp(to, f + 0.16 * arc)
	at.y = maxf(arena.ground(at) + 0.7, lerpf(origin.y, to.y, f) + 1.25 * arc)
	return at


func horn(at: Vector3) -> void:
	if _audio != null:
		_audio.play_at("boss_attack_telegraphed", at, 1.0, 0.72, "SFX", "tele_charge_wall")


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
		var original := ship.get_node("Boom%d" % i) as MeshInstance3D
		var jib := MeshInstance3D.new()
		jib.mesh = original.mesh
		jib.material_override = original.material_override
		add_child(jib)
		var at: Vector3 = ship.magnets[i].global_position
		var out := ship.global_position.direction_to(at).slide(Vector3.UP).normalized()
		jib.global_transform = Transform3D(Basis.looking_at(out), at)
		var bank := at + out * 3.0
		bank.y = get_parent().ground(bank) + 1.04
		var fall := jib.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.tween_property(jib, "global_position", bank, 0.75)
		_jibs.append(jib)
		_sight.guard(jib)


# Sweep the bow along the committed lane against each shoe and lattice.
# Choose the first contact before painting the lane, never retarget mid-run.
func obstacle(from: Vector3, heading: Vector3, bow: float, length: float, width: float) -> Dictionary:
	var first := {}
	for jib in _jibs:
		if not jib.visible:
			continue
		for n in 9:
			var p := jib.to_global(Vector3.FORWARD * n)
			var offset := p - from
			var distance := offset.dot(heading) - bow
			if distance < 4.0 or distance >= length or absf(offset.dot(heading.cross(Vector3.UP))) > width + 0.7:
				continue
			length = distance
			first = {"part": jib, "distance": distance, "at": p}
	return first


func crush(obstacle_hit: Dictionary) -> void:
	obstacle_hit.part.hide()
	_burst.call(self, "brass_spark", obstacle_hit.at, 28)


# The wreck has only two boils left once the admiral abandons ship.
static func bank_ready(phase: int, elapsed: float) -> bool:
	var since_launch := elapsed - Rules.EJECT_FLIGHT
	return since_launch >= 0.0 and (phase == 3 or (phase == 4 and since_launch < 2.0 * (Rules.SLAG_WARN + BANK_LIVE + BANK_GAP)))


# Follow the tangent around the bank rather than projecting straight
# through its wall. Lock the leading third of the bowl for the whole pour.
static func heat_bank(mark, arena, ball: Vector3, velocity: Vector3) -> void:
	var offset := (ball - arena.global_position).slide(Vector3.UP)
	var angle := atan2(offset.z, offset.x)
	var speed := Vector3(-sin(angle), 0.0, cos(angle)).dot(velocity)
	var radius := clampf(offset.length(), arena.FLOOR_R, arena.BANK_R)
	var ahead := angle + BANK_LEAD * speed / radius
	var side := -1.0 if speed < 0.0 else 1.0
	# A stationary ball has no leading side. Centre the pour over it.
	var start := ahead - side * BANK_SPAN * 0.5 * (1.0 - smoothstep(0.0, 8.0, absf(speed)))
	mark.commit_sector("slag_ring_bank", mark.Threat.Type.INSTANT, arena.global_position,
		Vector2(arena.FLOOR_R, arena.BANK_R - 3.0), start, start + side * BANK_SPAN,
		Rules.SLAG_REACH, Rules.SLAG_WARN, BANK_LIVE)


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


static func sweep_band(distance: float) -> Vector2:
	# Run the carriage out along the jib before the tell. The marked
	# strip stays the same width and remains fixed once committed.
	var extension := clampf(distance - 12.0, 0.0, 21.0)
	return Rules.CRANE_BAND + Vector2.ONE * extension


static func landing(arena, ball: Vector3, velocity: Vector3) -> float:
	var angle: float = arena.angle_of(ball)
	var side := 1.0 if arena.tangent(angle).dot(velocity) >= 0.0 else -1.0
	return angle + side * 0.34


static func pace(eject: Dictionary, clock: float, phase_clock: float, gap: float) -> float:
	var burn: float = float(eject.get("boost_until", -1.0)) - clock
	if burn > 0.0:
		return lerpf(21.0, 26.0, smoothstep(0.0, 0.75, burn))
	var speed := lerpf(22.0, Rules.SCOOTER_SPEED, maxf(smoothstep(9.0, 18.0, gap), smoothstep(18.0, 36.0, phase_clock)))
	if clock < eject.get("slow_until", -1.0):
		speed = maxf(Rules.SCOOTER_MIN_SPEED, speed * Rules.SCOOTER_SLOW)
	return speed
