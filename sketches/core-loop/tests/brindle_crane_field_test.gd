extends SceneTree

# PLANT --plant-short-sweep -> [60 Hz live arcs join the moving mast to the committed floor endpoints]
# PLANT --plant-parking-snap -> [60 Hz arm 0 follows through before parking]
# PLANT --plant-spent-floor -> [60 Hz arm 0 clears the spent floor up to the live edge]
# PLANT --plant-cross-deck -> [60 Hz a sweep straight across the deck carries the drum around it]
# PLANT --plant-drag-scorch -> [60 Hz arm 0 burns only the struck arc and lets it cool in place]
# PLANT --plant-locked-struts -> [60 Hz arm 0 compresses the suspension, rebounds and settles on the wheels]
# PLANT --plant-double-fill -> [60 Hz the next cut shows only its rim until the live edge clears]
# PLANT --plant-open-ring -> [60 Hz arm 0 closes the charge ring on release]
# PLANT --plant-soft-landing -> [60 Hz arm 0 bottoms out on release and kicks the jib back up]
# PLANT --plant-stuck-rim -> [60 Hz the next cut shows only its rim until the live edge clears]
# PLANT --plant-early-hoist -> [60 Hz both magnets hang below the deck before the next lift]
# PLANT --plant-long-glow -> [60 Hz floor light stops at the last spoke and loose chips respect reduced motion]
# PLANT --plant-jammed-stacks -> [60 Hz the chimneys slide clear of the open heat shields]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Ship := preload("res://src/boss/requisition.gd")
const WardenRing := preload("res://src/presentation/warden_ring.gd")
const T := preload("res://tests/support/t.gd")

const OpeningBeat := preload("res://src/boss/opening_beat.gd")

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
	var winch: MeshInstance3D
	var track: MeshInstance3D
	var wound := false
	var aligned := true
	var cooled := false
	var cooling := 0.0
	var imprint := Transform3D.IDENTITY
	var compressed := 0.0
	var suspension_peak := 0.0
	var level := true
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
	var radius := 0.0
	var widest := 0.0
	var tightest := INF
	var closing := true
	var bottom := INF
	var rebound_height := 0.0
	var tip_low := INF
	var tip_high := 0.0

	func _init(ship, i: int) -> void:
		arm = i
		var side := "Port" if i == 0 else "Starboard"
		socket = ship.model.find_child("MagnetSocket" + side, true, false)
		mast = ship.model.find_child("CranePivot" + side, true, false)
		roller = ship.model.find_child("DrumL0" if i == 0 else "DrumR3", true, false)
		boom = ship.get_node("Boom%d" % i)
		cable = ship.get_node("CableSpan%d" % i)
		winch = ship.model.get_node("CraneDrive/Winch%d" % i)
		track = ship.get_node("Scorch%d" % i)

	func observe_release(ship, field: MeshInstance3D, h, jam: bool, soft: bool) -> void:
		if released != Vector3.ZERO and recovery > 0.0:
			return
		var rim: float = field.get_instance_shader_parameter("charge_radius")
		if not h.is_live():
			if jam:
				rim = 4.0
			closing = closing and rim > 1.4 and (radius == 0.0 or rim <= radius)
			widest = maxf(widest, rim)
			tightest = minf(tightest, rim)
			radius = rim
			return
		closing = closing and rim == 0.0
		var side := -1.0 if arm == 0 else 1.0
		var corner := Vector3(3.8 * side, 0.8, 4.8 * side)
		var height: float = 0.8 if soft else ship.to_local(ship.model.to_global(corner)).y
		var tip: float = ship.to_local(boom.to_global(Vector3.FORWARD * Ship.CraneBoom.LENGTH)).y
		var age: float = h.age - h.warn_seconds
		if age < 0.035:
			bottom = minf(bottom, height)
			tip_low = minf(tip_low, tip)
		elif age >= 0.12 and age < 0.18:
			rebound_height = maxf(rebound_height, height)
			tip_high = maxf(tip_high, tip)

	func observe_track(h, hz: int, drag: bool) -> void:
		if cooled:
			return
		if h != null and h.is_live():
			if not track.is_visible_in_tree():
				aligned = false
				return
			imprint = track.global_transform
			var sector: Vector4 = track.get_instance_shader_parameter("sector")
			var passage: Vector4 = track.get_instance_shader_parameter("passage")
			aligned = aligned and absf(passage.x - (h.age - h.warn_seconds)) < 0.001 and (passage.w < 1.0) == FlashGuard.on
			aligned = aligned and is_equal_approx(sector.w, h.live_seconds) and is_equal_approx(passage.y, h.live_fraction())
			var theta := sector.z * passage.y
			var ray := Vector3(cos(theta), 0.0, sin(theta))
			var aim := Vector3(cos(h.sweep_angle()), 0.0, sin(h.sweep_angle()))
			for end in 2:
				var tip: Vector3 = track.to_global(ray * sector[end])
				var expected: Vector3 = h.centre + aim * (h.r_in if end == 0 else h.r_out)
				aligned = aligned and tip.y > expected.y and tip.y - expected.y < h.DRAW_LIFT and tip.distance_to(expected) < h.DRAW_LIFT
		elif imprint != Transform3D.IDENTITY:
			if not track.visible:
				cooled = true
				return
			cooling += 1.0 / hz
			if drag:
				track.global_position += Vector3.RIGHT
			aligned = aligned and track.global_transform.is_equal_approx(imprint)
		else:
			aligned = aligned and not track.visible

	func observe(ship, h, hz: int, snap: bool, locked: bool) -> void:
		if settled:
			return
		var at: Vector3 = ship.magnets[arm].global_position
		var deck: Basis = ship.global_basis.inverse() * ship.model.global_basis
		var lean := deck.z.y * (-1.0 if arm == 0 else 1.0)
		attached = attached and winch.global_position.distance_to(mast.global_position) < 0.002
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
				if h.warn_fraction() > 0.68 and h.warn_fraction() < 0.75:
					var coil: MeshInstance3D = winch.get_node("Coil")
					wound = coil.material_override.emission_energy_multiplier > 0.6 and winch.get_aabb().size.x > 4.0
					wound = wound and ((absf(winch.basis.z.z) > 0.99) == MotionPrefs.reduced_motion)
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
			var left: Vector3 = ship.to_local(ship.model.to_global(Vector3(-3.8, 0.8, -4.8)))
			var right: Vector3 = ship.to_local(ship.model.to_global(Vector3(3.8, 0.8, 4.8)))
			var suspension := 0.8 if locked else minf(left.y, right.y)
			if recovery < 0.12 and suspension < 0.45:
				compressed += 1.0 / hz
			suspension_peak = maxf(suspension_peak, suspension)
			if MotionPrefs.reduced_motion or recovery > 0.5:
				level = level and absf(suspension - 0.8) < 0.01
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
	var drag := T.plant_active("--plant-drag-scorch") and hz == 60
	var locked := T.plant_active("--plant-locked-struts") and hz == 60
	var double_fill := T.plant_active("--plant-double-fill") and hz == 60
	var jam := T.plant_active("--plant-open-ring") and hz == 60
	var soft := T.plant_active("--plant-soft-landing") and hz == 60
	var rim_only := true
	var overlap := 0.0
	var hanging := 0.0
	var spill_limited := true
	var early := T.plant_active("--plant-early-hoist") and hz == 60
	var overrun := T.plant_active("--plant-long-glow") and hz == 60
	var rim_vertices := [0, 0]
	var revealed := [false, false]
	var spread := 0.0
	var clear_tags := true
	var markers = _game.hud.edge_markers
	markers.objective_id = "shoot_magnets"
	_check_winding_house(hz)
	# Take starboard first and port on the next pass, reversing the
	# order of the handover for the second pair of sweeps.
	var starboard_at := -1
	var together := false
	# The boss may hold its first attack this long for the player to see it (opening_beat.gd).
	for _tick in int(23.0 + OpeningBeat.CAP_SECONDS) * hz:
		var loads = _boss.works.loads
		if starboard_at < 0 and not loads[1].is_dead():
			together = not loads[0].is_dead()
			starboard_at = _tick
			Harness.put_ball(_game, loads[1].global_position, Vector3.RIGHT * 15.0)
		elif starboard_at >= 0 and _tick - starboard_at >= hz and not loads[0].is_dead():
			Harness.put_ball(_game, loads[0].global_position, Vector3.RIGHT * 15.0)
		else:
			Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 30.0)
		_boss.advance(1.0 / hz)
		var active := [null, null]
		var hazards: Array = _boss.active_hazards()
		var cutting := hazards.any(func(h): return h.is_live())
		for h in hazards:
			if not h.attack_id.begins_with("crane_"):
				continue
			var i := int(h.attack_id.right(1))
			var field: MeshInstance3D = fields[i]
			strokes[i].observe_release(_boss.ship, field, h, jam and i == 0, soft and i == 0)
			active[i] = h
			var pulse: Vector4 = field.get_instance_shader_parameter("pulse")
			var mast: Vector3 = field.get_instance_shader_parameter("mast")
			var drum: Vector3 = field.get_instance_shader_parameter("drum")
			aligned = aligned and field.to_global(drum).distance_to(_boss.ship.magnets[i].global_position) < 0.002
			aligned = aligned and field.to_global(mast).distance_to(_boss.ship.pivot(i)) < 0.002
			timed = timed and (pulse.y >= 0.0) == h.is_live() and is_equal_approx(pulse.x, minf(h.age / h.warn_seconds, 1.0))
			timed = timed and (pulse.w < 1.0) == FlashGuard.on and (not MotionPrefs.reduced_motion or pulse.z == 0.0)
			if not h.is_live():
				if cutting:
					overlap += 1.0 / hz
					var idle: float = _boss.ship.to_local(_boss.ship.magnets[i].global_position).y
					var active_y: float = _boss.ship.to_local(_boss.ship.magnets[1 - i].global_position).y
					if early:
						idle = 9.65
					if maxf(idle, active_y) < Ship.DECK - 0.4:
						hanging += 1.0 / hz
					rim_vertices[i] = h.painter().vertex_count("motion")
					rim_only = rim_only and _rim_only(h.descriptor(), double_fill)
					continue
				if not warned[i] or rim_vertices[i] > 0:
					_check_floor(h.descriptor(), hz, i)
					if rim_vertices[i] > 0:
						if hz == 60 and T.plant_active("--plant-stuck-rim"):
							var stale: Dictionary = h.descriptor()
							stale["outline_only"] = true
							h.painter().paint(Threat.marks(stale, true), Threat.MOTION_LAYERS)
						revealed[i] = h.painter().vertex_count("motion") > rim_vertices[i]
						rim_vertices[i] = 0
				warned[i] = true
				if i == 1 and h.warn_fraction() > 0.60 and h.warn_fraction() < 0.83 and strokes[0].boom.visible:
					var tip: Vector3 = _boss.ship.to_local(strokes[0].boom.to_global(Vector3.FORWARD * Ship.CraneBoom.LENGTH))
					if tip.z < -11.0:
						spread += 1.0 / hz
				continue
			if not struck[i]:
				var targets: Array = markers.targets()
				clear_tags = clear_tags and targets.size() <= 1 and targets.all(func(m): return m.at != _boss.ship.magnets[i].global_position and m.tag == "")
			struck[i] = true
			quiet_ring = quiet_ring and ring.arc_color(0).a < 0.3
			if not passed[i] and h.live_fraction() >= 0.5:
				passed[i] = true
				_check_floor(h.descriptor(), hz, i)
			if shorten and i == 1:
				field.set_instance_shader_parameter("sweep", Vector3(7.5, -3.5, -1.0))
			var sweep: Vector3 = field.get_instance_shader_parameter("sweep")
			var angle := lerpf(h.a_from, h.a_to, (h.age - h.warn_seconds) / h.live_seconds)
			var orbit: Vector3 = field.get_instance_shader_parameter("orbit")
			if overrun:
				orbit.z += 0.25
			var chips: bool = strokes[i].track.get_instance_shader_parameter("debris") == true
			spill_limited = spill_limited and absf(orbit.z - absf(h.a_to - angle)) < 0.001 and chips != MotionPrefs.reduced_motion
			aligned = aligned and is_equal_approx(Threat.front_angle(h.descriptor()), angle) and sweep.z == signf(h.a_to - h.a_from)
			var ray := Vector3(cos(angle), 0.0, sin(angle))
			for sign_x in [-1.0, 1.0]:
				var tip := field.to_global(Vector3(sign_x * sweep.x, sweep.y, 0.0))
				var expected: Vector3 = h.centre + ray * (h.r_in if sign_x < 0.0 else h.r_out)
				peak_error = maxf(peak_error, tip.distance_to(expected))
		for i in 2:
			strokes[i].observe_track(active[i], hz, drag and i == 0)
			strokes[i].observe(_boss.ship, active[i], hz, snap and i == 0, locked and i == 0)
			timed = timed and fields[i].is_visible_in_tree() == (active[i] != null)
			ended[i] = ended[i] or (struck[i] and active[i] == null)
		if strokes.all(func(s): return s.settled and s.cooled) and revealed == [true, true] and active != [null, null]:
			break
	_t.check("%d Hz both arms offer cargo together" % hz, together)
	for stroke in strokes:
		_t.check("%d Hz arm %d closes the charge ring on release" % [hz, stroke.arm],
			stroke.closing and stroke.widest > 4.0 and stroke.tightest < 1.5)
		_t.check("%d Hz arm %d bottoms out on release and kicks the jib back up" % [hz, stroke.arm],
			is_equal_approx(stroke.bottom, 0.8) if MotionPrefs.reduced_motion else
			(stroke.bottom < 0.25 and stroke.rebound_height > 1.55 and stroke.tip_high - stroke.tip_low > 3.0),
			"under load %.2f m, rebound %.2f m, tip rise %.2f m" % [stroke.bottom, stroke.rebound_height, stroke.tip_high - stroke.tip_low])
		_t.check("%d Hz arm %d winds the heavy coil before release" % [hz, stroke.arm], stroke.wound)
		_t.check("%d Hz arm %d burns only the struck arc and lets it cool in place" % [hz, stroke.arm],
			stroke.aligned and stroke.cooled and stroke.cooling > 1.2 and stroke.cooling < 1.6,
			"aligned %s, cooling %.3f s, gone %s" % [stroke.aligned, stroke.cooling, stroke.cooled])
		_t.check("%d Hz arm %d compresses the suspension, rebounds and settles on the wheels" % [hz, stroke.arm],
			stroke.level and (MotionPrefs.reduced_motion or (stroke.compressed > 0.06 and stroke.suspension_peak > 0.88)),
			"held %.3f s, rebound %.3f m, level %s" % [stroke.compressed, stroke.suspension_peak, stroke.level])
		_t.check("%d Hz arm %d clears the banked hull through impact" % [hz, stroke.arm], stroke.clear_of_hull)
		_t.check("%d Hz arm %d holds above the roof and drives the deck without moving the hull or losing its target" % [hz, stroke.arm],
			stroke.held >= 0.2 and stroke.drove and stroke.attached, "held %.3f s, drove %s, attached %s" % [stroke.held, stroke.drove, stroke.attached])
		_t.check("%d Hz arm %d follows through before parking" % [hz, stroke.arm],
			stroke.continuous and stroke.settled and (MotionPrefs.reduced_motion or (stroke.carry > 0.5 and stroke.rebound > 0.1)),
			"carry %.3f m, rebound %.3f m, settled %s" % [stroke.carry, stroke.rebound, stroke.settled])
	_t.check("%d Hz the next cut shows only its rim until the live edge clears" % hz,
		overlap > 0.4 and rim_only and revealed == [true, true], "overlap %.2f s, revealed %s" % [overlap, revealed])
	_t.check("%d Hz both magnets hang below the deck before the next lift" % hz, hanging > 0.20, "hanging %.2f s" % hanging)
	_t.check("%d Hz floor light stops at the last spoke and loose chips respect reduced motion" % hz, spill_limited)
	_t.check("%d Hz striking heads clear their targeting brackets" % hz, clear_tags)
	_t.check("%d Hz the port jib braces the second throw" % hz, spread == 0.0 if MotionPrefs.reduced_motion else spread > 0.18,
		"held wide for %.2f s" % spread)
	_t.check("%d Hz both arms charge, strike and go dark with the hazard" % hz,
		warned == [true, true] and passed == [true, true] and ended == [true, true] and timed, "warned %s ended %s" % [warned, ended])
	_t.check("%d Hz live arcs join the moving mast to the committed floor endpoints" % hz,
		aligned and peak_error < 0.002, "max offset %.5f m" % peak_error)
	var lit: bool = fields.any(func(f): return f.visible)
	_boss.jump_to_phase(2)
	_t.check("%d Hz the base ring recedes under the sweep and returns for the vents" % hz, quiet_ring and ring.arc_color(0).a > 0.7)
	_t.check("%d Hz changing phase cancels an in-flight charge" % hz, lit and not fields.any(func(f): return f.visible)
		and not strokes.any(func(s): return s.track.visible)
		and _boss.ship.model.global_basis.is_equal_approx(_boss.ship.global_basis) and not _boss.ship.get_node("Boom0").visible
		and not _boss.ship.get_node("Boom1").visible)
	_check_radiators(hz)


func _check_winding_house(hz: int) -> void:
	var drive = _boss.ship.model.get_node("CraneDrive")
	var cover: MeshInstance3D = drive.get_node("WindingHouse")
	var winch: Node3D = drive.get_node("Winch0")
	var top := cover.get_aabb().end
	var high := cover.to_global(top).y
	var calm := MotionPrefs.reduced_motion
	drive.expose_core(true, calm, 1.0 / hz)
	var moving := cover.is_visible_in_tree() and cover.to_global(top).y < high
	for tick in ceili(0.17 * hz):
		drive.expose_core(true, calm, 1.0 / hz)
	var clear := not cover.is_visible_in_tree() and winch.is_visible_in_tree() and winch.global_position.distance_to(_boss.ship.pivot(0)) < 0.002
	for tick in ceili(0.34 * hz):
		drive.expose_core(false, calm, 1.0 / hz)
	_t.check("%d Hz the tall winding house drops clear of the core on stagger and returns above the winches" % hz,
		high > winch.global_position.y + 2.0 and moving != calm and clear and cover.is_visible_in_tree() and is_equal_approx(cover.to_global(top).y, high))


func _check_radiators(hz: int) -> void:
	var ship = _boss.ship
	var left: Node3D = ship.get_node("Suspension/PortRadiator")
	var right: Node3D = ship.get_node("Suspension/StarboardRadiator")
	var tubes: MeshInstance3D = left.get_node("HotTubes")
	var stacks: MeshInstance3D = left.get_node("Stacks")
	var winch: MeshInstance3D = ship.model.get_node("CraneDrive/Winch0")
	var tucked := true
	var tip := Vector3(0.0, 4.0, 1.3)
	var halfway := 0.0
	var held := true
	for tick in hz:
		ship.step_radiators(1.0 / hz)
		var seat: Vector3 = ship.to_local(winch.global_position)
		if seat.y < 5.0:
			tucked = tucked and absf(seat.x) < 3.0 and seat.y > winch.get_aabb().size.x * 0.5
		if tick == roundi(hz * 0.27):
			halfway = left.rotation.z
		if tick > hz * 0.6:
			var a: Vector3 = ship.to_local(left.to_global(tip))
			var b: Vector3 = ship.to_local(right.to_global(tip))
			held = held and a.x < -6.5 and b.x > 6.5 and minf(a.y, b.y) > 7.0
	_t.check("%d Hz the winches retract between the rollers before the vents open" % hz, tucked and not winch.visible)
	if hz == 60 and T.plant_active("--plant-jammed-stacks"):
		stacks.position.y = 0.0
	var lip: Vector3 = ship.to_local(stacks.to_global(Vector3(0.0, stacks.get_aabb().end.y, 1.3)))
	_t.check("%d Hz the chimneys slide clear of the open heat shields" % hz, stacks.is_visible_in_tree() and lip.y > 9.2 and lip.x < -8.0)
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


func _rim_only(d: Dictionary, double_fill: bool) -> bool:
	if double_fill:
		d.erase("outline_only")
	var marks := Threat.marks(d, true)
	if marks.size() != 1 or marks[0].role != "outline" or marks[0].tone.a < 0.3:
		return false
	var rim: PackedVector3Array = marks[0].tris
	# A closed sector has two arcs and two spokes. Check their combined area and all four corners.
	var area := 0.0
	for i in range(0, rim.size(), 3):
		area += 0.5 * (rim[i] - rim[i + 1]).cross(rim[i] - rim[i + 2]).length()
	for angle in [d.a0, d.a1]:
		for radius in [d.r_in, d.r_out]:
			var corner := Vector3(d.centre.x, 0.0, d.centre.z) + Vector3(cos(angle), 0.0, sin(angle)) * float(radius)
			if not Array(rim).any(func(p: Vector3): return p.distance_squared_to(corner) < 0.0001):
				return false
	var length: float = (d.r_out + d.r_in) * absf(d.a1 - d.a0) + 2.0 * (d.r_out - d.r_in)
	return absf(area / length - Threat.FINE_EDGE) < 0.005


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
	var teeth := 0
	for p in marks.get("chevrons", {}).get("tris", []):
		if absf(Vector2(p.x - d.centre.x, p.z - d.centre.z).length() - d.r_out) < 0.01:
			teeth += 1
	_t.check("%d Hz arm %d keeps the toothed full warning distinct from the live pass" % [hz, i],
		(teeth == 0 and marks.ahead.tone.a < 0.1) if d.live else (teeth >= 6 and marks.ahead.tone.a > 0.12))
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
