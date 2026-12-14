extends SceneTree

# PLANT --plant-short-sweep -> [60 Hz live arcs join the moving mast to the committed floor endpoints]
# PLANT --plant-parking-snap -> [60 Hz arm 0 follows through before parking]
# PLANT --plant-spent-floor -> [60 Hz arm 0 clears the spent floor up to the live edge]
# PLANT --plant-cross-deck -> [60 Hz a sweep straight across the deck carries the drum around it]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Ship := preload("res://src/boss/requisition.gd")
const WardenRing := preload("res://src/presentation/warden_ring.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_crane_field_test")
var _game
var _boss
var _started := false


class Stroke:
	var arm: int
	var socket: Node3D
	var mast: Node3D
	var roller: Node3D
	var boom: Node3D
	var cable: Node3D
	var last_high := Vector3.ZERO
	var held := 0.0
	var drove := false
	var attached := true
	var clear_of_hull := true
	var released := Vector3.ZERO
	var tangent := Vector3.ZERO
	var recovery := 0.0
	var carry := 0.0
	var rebound := 0.0
	var continuous := true
	var settled := false

	func _init(ship, i: int) -> void:
		arm = i
		var side := "Port" if i == 0 else "Starboard"
		socket = ship.model.find_child("MagnetSocket" + side, true, false)
		mast = ship.model.find_child("CranePivot" + side, true, false)
		roller = ship.model.find_child("DrumL0" if i == 0 else "DrumR3", true, false)
		boom = ship.get_node("Boom%d" % i)
		cable = ship.get_node("CableSpan%d" % i)

	func observe(ship, h, hz: int, snap: bool) -> void:
		if settled:
			return
		var at: Vector3 = ship.magnets[arm].global_position
		var deck: Basis = ship.global_basis.inverse() * ship.model.global_basis
		var lean := deck.z.y * (-1.0 if arm == 0 else 1.0)
		attached = attached and socket.global_position.distance_to(at) < 0.002 and mast.global_position.distance_to(ship.pivot(arm)) < 0.002
		attached = attached and ship.hull.position.is_equal_approx(Vector3.UP * 2.5) and ship.hull.basis.is_equal_approx(Basis.IDENTITY)
		attached = attached and absf(ship.to_local(roller.global_position).y - 0.8) < 0.04
		attached = attached and cable.to_global(Vector3.FORWARD * 0.5).distance_to(at) < 0.002
		if boom.visible:
			attached = attached and mast.global_position.distance_to(boom.global_position) < 0.002
			attached = attached and boom.to_global(Vector3.FORWARD * Ship.CraneBoom.LENGTH).distance_to(cable.to_global(Vector3.BACK * 0.5)) < 0.002
		if MotionPrefs.reduced_motion:
			attached = attached and deck.is_equal_approx(Basis.IDENTITY)
		if h != null:
			if h.is_live() or h.warn_fraction() > 0.78:
				var p: Vector3 = ship.model.to_local(at)
				clear_of_hull = clear_of_hull and (absf(p.x) > 5.9 or absf(p.z) > 8.4 or p.y > 5.45)
			if h.age == 0.0:
				var origin: Vector3 = ship.to_global(Ship.CRANE_PIVOTS[arm])
				attached = attached and Vector2(origin.x, origin.z).distance_to(Vector2(h.centre.x, h.centre.z)) < 0.002
			if not h.is_live():
				var local: Vector3 = ship.to_local(at)
				if local.y > 9.0 and absf(local.z) > 8.0 and local.distance_to(last_high) < 0.002 and (MotionPrefs.reduced_motion or lean > 0.12):
					held += 1.0 / hz
				last_high = local
				return
			drove = drove or (h.live_fraction() < 0.15 and (MotionPrefs.reduced_motion or lean < -0.08))
			tangent = (at - released).normalized()
			released = at
		elif tangent != Vector3.ZERO:
			var rest: Vector3 = ship.magnet_rest(arm)
			if recovery == 0.0:
				if snap:
					at = rest
				continuous = at.distance_to(released) < 0.5
			recovery += 1.0 / hz
			if recovery < 0.12:
				carry = maxf(carry, (at - released).dot(tangent))
			if recovery > 0.35:
				rebound = maxf(rebound, (at - rest).dot((rest - released).normalized()))
			settled = recovery >= 0.63 and at.distance_to(rest) < 0.002


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null or _started:
		return false
	_started = true
	Harness.install(_game)
	_game.ctx.calm = false
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	_boss = _game.boss
	# The spawner double skips the presentation listener that binds the hull's ring.
	var ring := WardenRing.new()
	_boss.ship.hull.add_child(ring)
	ring.bind(_boss.ship.hull)
	Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 30.0)
	var motion := MotionPrefs.reduced_motion
	var guard := FlashGuard.on
	for hz in [60, 90, 120]:
		MotionPrefs.reduced_motion = hz == 90
		FlashGuard.on = hz == 120
		_check_sweeps(hz)
	MotionPrefs.reduced_motion = motion
	FlashGuard.on = guard
	_game.free()
	quit(_t.verdict())
	return false


func _check_sweeps(hz: int) -> void:
	_boss.jump_to_phase(1)
	_check_crossing(hz)
	var strokes := [Stroke.new(_boss.ship, 0), Stroke.new(_boss.ship, 1)]
	var fields := [_boss.ship.magnets[0].get_node("CraneField"), _boss.ship.magnets[1].get_node("CraneField")]
	var warned := [false, false]
	var struck := [false, false]
	var passed := [false, false]
	var ended := [false, false]
	var ring = _boss.ship.hull.get_node("WardenRing")
	var quiet_ring := true
	var aligned := true
	var timed := true
	var peak_error := 0.0
	var shorten := T.plant_active("--plant-short-sweep") and hz == 60
	var snap := T.plant_active("--plant-parking-snap") and hz == 60
	for _tick in 14 * hz:
		_boss.advance(1.0 / hz)
		var active := [null, null]
		for h in _boss.active_hazards():
			if not h.attack_id.begins_with("crane_"):
				continue
			var i := int(h.attack_id.right(1))
			var field: MeshInstance3D = fields[i]
			active[i] = h
			var pulse: Vector4 = field.get_instance_shader_parameter("pulse")
			var mast: Vector3 = field.get_instance_shader_parameter("mast")
			var drum: Vector3 = field.get_instance_shader_parameter("drum")
			aligned = aligned and field.to_global(drum).distance_to(_boss.ship.magnets[i].global_position) < 0.002
			aligned = aligned and field.to_global(mast).distance_to(_boss.ship.pivot(i)) < 0.002
			timed = timed and (pulse.y >= 0.0) == h.is_live() and is_equal_approx(pulse.x, minf(h.age / h.warn_seconds, 1.0))
			timed = timed and (pulse.w < 1.0) == FlashGuard.on and (not MotionPrefs.reduced_motion or pulse.z == 0.0)
			if not h.is_live():
				if not warned[i]:
					_check_floor(h.descriptor(), hz, i)
				warned[i] = true
				continue
			struck[i] = true
			quiet_ring = quiet_ring and ring.arc_color(0).a < 0.3
			if not passed[i] and h.live_fraction() >= 0.5:
				passed[i] = true
				_check_floor(h.descriptor(), hz, i)
			if shorten and i == 1:
				field.set_instance_shader_parameter("sweep", Vector3(7.5, -3.5, -1.0))
			var sweep: Vector3 = field.get_instance_shader_parameter("sweep")
			var angle := lerpf(h.a_from, h.a_to, (h.age - h.warn_seconds) / h.live_seconds)
			aligned = aligned and is_equal_approx(Threat.front_angle(h.descriptor()), angle) and sweep.z == signf(h.a_to - h.a_from)
			var ray := Vector3(cos(angle), 0.0, sin(angle))
			for sign_x in [-1.0, 1.0]:
				var tip := field.to_global(Vector3(sign_x * sweep.x, sweep.y, 0.0))
				var expected: Vector3 = h.centre + ray * (h.r_in if sign_x < 0.0 else h.r_out)
				peak_error = maxf(peak_error, tip.distance_to(expected))
		for i in 2:
			strokes[i].observe(_boss.ship, active[i], hz, snap and i == 0)
			timed = timed and fields[i].is_visible_in_tree() == (active[i] != null)
			ended[i] = ended[i] or (struck[i] and active[i] == null)
		if strokes[0].settled and strokes[1].settled and active != [null, null]:
			break
	for stroke in strokes:
		_t.check("%d Hz arm %d clears the banked hull through impact" % [hz, stroke.arm], stroke.clear_of_hull)
		_t.check("%d Hz arm %d holds above the roof and drives the deck without moving the hull or losing its target" % [hz, stroke.arm],
			stroke.held >= 0.2 and stroke.drove and stroke.attached, "held %.3f s, drove %s, attached %s" % [stroke.held, stroke.drove, stroke.attached])
		_t.check("%d Hz arm %d follows through before parking" % [hz, stroke.arm],
			stroke.continuous and stroke.settled and (MotionPrefs.reduced_motion or (stroke.carry > 0.5 and stroke.rebound > 0.1)),
			"carry %.3f m, rebound %.3f m, settled %s" % [stroke.carry, stroke.rebound, stroke.settled])
	_t.check("%d Hz both arms charge, strike and go dark with the hazard" % hz,
		warned == [true, true] and passed == [true, true] and ended == [true, true] and timed, "warned %s ended %s" % [warned, ended])
	_t.check("%d Hz live arcs join the moving mast to the committed floor endpoints" % hz,
		aligned and peak_error < 0.002, "max offset %.5f m" % peak_error)
	var lit: bool = fields.any(func(f): return f.visible)
	_boss.jump_to_phase(2)
	_t.check("%d Hz the base ring recedes under the sweep and returns for the vents" % hz, quiet_ring and ring.arc_color(0).a > 0.7)
	_t.check("%d Hz changing phase cancels an in-flight charge" % hz, lit and not fields.any(func(f): return f.visible)
		and _boss.ship.model.global_basis.is_equal_approx(_boss.ship.global_basis) and not _boss.ship.get_node("Boom0").visible
		and not _boss.ship.get_node("Boom1").visible)
	_check_radiators(hz)


func _check_radiators(hz: int) -> void:
	var ship = _boss.ship
	var left: Node3D = ship.get_node("Suspension/PortRadiator")
	var right: Node3D = ship.get_node("Suspension/StarboardRadiator")
	var tubes: MeshInstance3D = left.get_node("HotTubes")
	var tip := Vector3(0.0, 4.0, 1.3)
	var halfway := 0.0
	var held := true
	for tick in hz:
		ship.step_radiators(1.0 / hz)
		if tick == roundi(hz * 0.27):
			halfway = left.rotation.z
		if tick > hz * 0.6:
			var a: Vector3 = ship.to_local(left.to_global(tip))
			var b: Vector3 = ship.to_local(right.to_global(tip))
			held = held and a.x < -6.5 and b.x > 6.5 and minf(a.y, b.y) > 7.0
	_t.check("%d Hz lit radiators hold clear of the vent caps in Furnace" % hz,
		held and left.is_visible_in_tree() and right.is_visible_in_tree() and tubes.material_override.emission_energy_multiplier > 0.8
		and (is_equal_approx(halfway, left.rotation.z) if MotionPrefs.reduced_motion else halfway < 0.0))
	_boss.jump_to_phase(3)
	for tick in hz:
		ship.step_radiators(1.0 / hz)
	_t.check("%d Hz the radiators fold away for the charge" % hz, not left.visible and not right.visible)


func _check_crossing(hz: int) -> void:
	# The bearing flips through 180 degrees when the sweep crosses the centre of the ship.
	var ship = _boss.ship
	var last := Vector3(-8.0, 3.5, 0.0)
	var finish := Vector3(8.0, 3.5, 0.0)
	ship.set_magnet(0, ship.to_global(last), 0.0)
	var clear := true
	var peak_step := 0.0
	var cross_deck := hz == 60 and T.plant_active("--plant-cross-deck")
	for tick in ceili(hz * 1.25):
		var aim := Vector3(lerpf(-8.0, 8.0, minf(1.0, float(tick) / hz)), 3.5, 0.0)
		var next: Vector3 = ship.to_global(aim)
		if not cross_deck:
			next = ship.guide_magnet(0, next, 1.0 / hz)
		ship.set_magnet(0, next, 0.0)
		var p: Vector3 = ship.to_local(next)
		clear = clear and (absf(p.x) > 5.9 or absf(p.z) > 8.4)
		peak_step = maxf(peak_step, p.distance_to(last))
		last = p
	ship.set_magnet(0, ship.magnet_rest(0), 0.0)
	_t.check("%d Hz a sweep straight across the deck carries the drum around it" % hz,
		clear and peak_step * hz < 84.0 and last.distance_to(finish) < 0.002,
		"clear %s, largest step %.3f m, finished at %s" % [clear, peak_step, last])


func _check_floor(d: Dictionary, hz: int, i: int) -> void:
	var angle := Threat.front_angle(d)
	var marks := {}
	for m in Threat.marks(d, true):
		marks[m.role] = m
	var half := 0.0
	var tangent := Vector3(-sin(angle), 0.0, cos(angle))
	for p in marks.get("margin", {}).get("tris", []):
		half = maxf(half, absf(tangent.dot(p - d.centre)))
	_t.check("%d Hz arm %d keeps the full contact margin and jump height under a fine warning" % [hz, i],
		is_equal_approx(half, Threat.WAVE_EDGE) and marks.margin.tone.a < 0.2 and marks.band.height == d.reach
		and marks.band.tone.a < Threat.BAND_ALPHA and is_equal_approx(marks.front.angle, angle))
	var veil: PackedVector3Array = marks.get("ahead", {}).get("tris", PackedVector3Array())
	if d.live and hz == 60 and i == 0 and T.plant_active("--plant-spent-floor"):
		var start := Vector3(cos(d.a0), 0.0, sin(d.a0))
		var centre := Vector3(d.centre.x, 0.0, d.centre.z)
		veil.append_array([centre + start * d.r_in, centre + start * d.r_out, veil[0]])
	var span: float = d.a1 - angle
	var area := 0.0
	var ahead := true
	for j in veil.size():
		var p: Vector3 = veil[j] - d.centre
		var offset := angle_difference(angle, atan2(p.z, p.x)) * signf(span)
		ahead = ahead and offset >= -0.001 and offset <= absf(span) + 0.001
		if j % 3 == 2:
			area += 0.5 * (veil[j - 1] - veil[j]).cross(veil[j - 2] - veil[j]).length()
	var expected: float = absf(span) * (d.r_out * d.r_out - d.r_in * d.r_in) * 0.5
	var stop: Vector3 = d.centre + Vector3(cos(d.a1), 0.0, sin(d.a1)) * d.r_out
	for mark in Threat.static_marks(d):
		for at in mark.tris:
			ahead = ahead and mark.has("owner") and Vector2(at.x - stop.x, at.z - stop.z).length() < 1.5
	var shape := "clears the spent floor up to the live edge" if d.live else "warns with one continuous sector"
	_t.check("%d Hz arm %d %s" % [hz, i, shape], ahead and absf(area - expected) < expected * 0.005
		and not marks.has("swept") and not marks.outline.has("period")
		and marks.has("chevrons") != d.live, "painted %.2f of %.2f m², parts %s" % [area, expected, marks.keys()])
