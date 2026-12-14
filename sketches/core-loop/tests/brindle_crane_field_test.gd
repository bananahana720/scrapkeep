extends SceneTree

# PLANT --plant-short-sweep -> [60 Hz live arcs join the moving mast to the committed floor endpoints]
# PLANT --plant-parking-snap -> [60 Hz arm 0 follows through before parking]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Ship := preload("res://src/boss/requisition.gd")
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
	var strokes := [Stroke.new(_boss.ship, 0), Stroke.new(_boss.ship, 1)]
	var fields := [_boss.ship.magnets[0].get_node("CraneField"), _boss.ship.magnets[1].get_node("CraneField")]
	var warned := [false, false]
	var struck := [false, false]
	var ended := [false, false]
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
			aligned = aligned and field.to_global(mast).distance_to(_boss.ship.pivot(i)) < 0.002
			timed = timed and (pulse.y >= 0.0) == h.is_live() and is_equal_approx(pulse.x, minf(h.age / h.warn_seconds, 1.0))
			timed = timed and (pulse.w < 1.0) == FlashGuard.on and (not MotionPrefs.reduced_motion or pulse.z == 0.0)
			if not h.is_live():
				if not warned[i]:
					_check_floor(h.descriptor(), hz, i)
				warned[i] = true
				continue
			struck[i] = true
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
		_t.check("%d Hz arm %d holds above the roof and drives the deck without moving the hull or losing its target" % [hz, stroke.arm],
			stroke.held >= 0.2 and stroke.drove and stroke.attached, "held %.3f s, drove %s, attached %s" % [stroke.held, stroke.drove, stroke.attached])
		_t.check("%d Hz arm %d follows through before parking" % [hz, stroke.arm],
			stroke.continuous and stroke.settled and (MotionPrefs.reduced_motion or (stroke.carry > 0.5 and stroke.rebound > 0.1)),
			"carry %.3f m, rebound %.3f m, settled %s" % [stroke.carry, stroke.rebound, stroke.settled])
	_t.check("%d Hz both arms charge, strike and go dark with the hazard" % hz,
		warned == [true, true] and ended == [true, true] and timed, "warned %s ended %s" % [warned, ended])
	_t.check("%d Hz live arcs join the moving mast to the committed floor endpoints" % hz,
		aligned and peak_error < 0.002, "max offset %.5f m" % peak_error)
	var lit: bool = fields.any(func(f): return f.visible)
	_boss.jump_to_phase(2)
	_t.check("%d Hz changing phase cancels an in-flight charge" % hz, lit and not fields.any(func(f): return f.visible)
		and _boss.ship.model.global_basis.is_equal_approx(_boss.ship.global_basis) and not _boss.ship.get_node("Boom0").visible
		and not _boss.ship.get_node("Boom1").visible)


func _check_floor(d: Dictionary, hz: int, i: int) -> void:
	var marks := {}
	for m in Threat.marks(d, true):
		marks[m.role] = m
	var half := 0.0
	var tangent := Vector3(-sin(d.a0), 0.0, cos(d.a0))
	for p in marks.get("margin", {}).get("tris", []):
		half = maxf(half, absf(tangent.dot(p - d.centre)))
	_t.check("%d Hz arm %d keeps the full contact margin and jump height under a fine warning" % [hz, i],
		is_equal_approx(half, Threat.WAVE_EDGE) and marks.margin.tone.a < 0.2 and marks.band.height == d.reach
		and marks.band.tone.a < Threat.BAND_ALPHA and is_equal_approx(marks.front.angle, d.a0))
