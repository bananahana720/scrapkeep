extends Node

const DamageDoor := preload("res://src/combat/damage_door.gd")
const Palette := preload("res://src/core/palette.gd")
const Weapons := preload("res://src/combat/weapons.gd")

# Sable's later turns. A place is where the pilot last launched from, or a pole that stands.
# - "live_fence": a wire runs between the last two places the pilot launched from or stood a pole.
#   Machines that touch it are shocked, again and again while they stay.
# - "storm_drum": rolling charges the ball, and the first hard hit lets all of it go. It runs out
#   when the ball is slow, so it cannot be saved up.
# - "ride_wire": the same wire is a road. Rolling along it pushes the ball on its own way and a jump off
#   it goes far. A live wire does not shock while it is ridden.
# - "call_home": a slam calls lightning from every place to where it lands, and spends them.
# - "yard_poles": every hook into the park leaves a pole there. None are carried or left at a kick.
# - "be_storm": at top speed each machine run through lets a discharge go.

const PLACES := 6
const WIRE_RADIUS := 0.1
const BOLT_WIDTH := 0.5
const FORK_WIDTH := 0.22
const SPARK_WIDTH := 0.09
const BOLT_HEIGHT := 26.0

var ctx
var combat
var _walls: Array[Vector3] = []
var _shocked := {}
var _flicker := 0.0
var _wire: MeshInstance3D
var _drum := 0.0
var _ridden := 0.0
var _storm_rest := 0.0
var _spark := 0.0
var _spark_turn := 0.0


func setup(ctx_ref, combat_ref) -> void:
	name = "SableKit"
	ctx = ctx_ref
	combat = combat_ref
	ctx.events.enemy_struck.connect(func(enemy: Node3D, kind: String, _force: float):
		if kind == "ram" and is_instance_valid(enemy):
			_let_go(enemy.global_position)
			_storm_hit(enemy.global_position))
	ctx.events.grapple_fired.connect(func(_point: Vector3): _yard_hook.call_deferred())
	ctx.events.harpoon_smashed.connect(func(_enemy: Node3D, at: Vector3, _speed: float): _let_go(at))
	ctx.events.slammed.connect(func(at: Vector3, _strength: float, _flatness: float):
		_call_home(at)
		_let_go(at))
	ctx.events.jumped.connect(func(_air: bool): _jump_off())
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): reset())
	ctx.events.stage_content_cleared.connect(func(_reason: String): reset())
	ctx.events.player_died.connect(reset)


func reset() -> void:
	_walls.clear()
	_shocked.clear()
	_drum = 0.0
	_ridden = 0.0
	_hang_wire([])
	if ctx != null and ctx.player.indicator != null:
		ctx.player.indicator.clear("sable_fence")


# How full the drum is, 0 to 1.
func charge() -> float:
	return _drum


# What the button for the discharge is worth beside the turn.
func by_hand() -> float:
	return Weapons.TURN_BY_HAND if ctx.player.tree.knob("live_fence") or ctx.player.tree.knob("storm_drum") else 1.0


func launched_from(at: Vector3) -> void:
	_walls.append(at)
	if _walls.size() > PLACES:
		_walls.pop_front()


func places() -> Array[Vector3]:
	if not ctx.player.tree.knob("throw_poles") and not ctx.player.tree.knob("yard_poles"):
		return _walls.duplicate()
	var out: Array[Vector3] = []
	for pole in combat.poles.nodes:
		out.append(pole.global_position)
	return out


func riding() -> bool:
	return _ridden > 0.0


# The two ends of the wire, or nothing.
func fence() -> Array[Vector3]:
	if not ctx.player.tree.knob("live_fence") and not ctx.player.tree.knob("ride_wire"):
		return []
	var ends := places().slice(-2)
	return ends if ends.size() == 2 else ([] as Array[Vector3])


func step(delta: float) -> void:
	_step_fence(delta)
	_step_storm(delta)
	if not ctx.player.tree.knob("storm_drum"):
		return
	var speed: float = ctx.player.planar_velocity().length()
	if speed < Weapons.DRUM_SLOW:
		_drum = maxf(0.0, _drum - delta / Weapons.DRUM_RUNS_OUT)
	else:
		_drum = minf(1.0, _drum + speed * delta / Weapons.DRUM_METRES)


func _step_fence(delta: float) -> void:
	_ridden = maxf(0.0, _ridden - delta)
	var ends := fence()
	_hang_wire(ends)
	if ends.is_empty():
		ctx.player.indicator.clear("sable_fence")
		return
	var from: Vector3 = combat.floor_at(ends[0])
	var to: Vector3 = combat.floor_at(ends[1])
	ctx.player.indicator.set_shape("sable_fence", ctx.player.yours({"kind": "line", "from": from, "to": to, "width": Weapons.FENCE_WIDTH}))
	_flicker -= delta
	if _flicker <= 0.0:
		_flicker = Weapons.FENCE_TICK
		combat.effects.arc(ends[0], ends[1], Palette.ARC)
	if ctx.player.tree.knob("ride_wire"):
		_step_ride(from, to)
	if riding() or not ctx.player.tree.knob("live_fence"):
		return
	var now: float = combat.sim_clock()
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var damage: float = Weapons.FENCE_DAMAGE * combat.damage_mod(Weapons.PYLON_TURRET)
	for enemy in combat.nearest_enemies((from + to) * 0.5, from.distance_to(to) * 0.5 + 6.0, 24):
		var at := Vector2(enemy.global_position.x, enemy.global_position.z)
		var gap := at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b))
		if DamageDoor.dead(enemy) or gap > Weapons.FENCE_WIDTH * 0.5 + combat.enemy_hull(enemy) or now < float(_shocked.get(enemy.get_instance_id(), -INF)):
			continue
		_shocked[enemy.get_instance_id()] = now + Weapons.FENCE_TICK
		combat.effects.arc(enemy.global_position + Vector3.UP * 2.0, enemy.global_position, Palette.ARC)
		combat.apply_kit_hit(enemy, "arc", damage, Vector3.UP, {"knock": 0.0, "source": "special", "impact": "arc"})
		ctx.player.keep_chain()


# The wire itself, from head to head. The strip on the ground under it shows how far it reaches.
func _hang_wire(ends: Array) -> void:
	var span: Vector3 = ends[1] - ends[0] if ends.size() == 2 else Vector3.ZERO
	if _wire == null:
		if span.is_zero_approx():
			return
		_wire = MeshInstance3D.new()
		var line := CylinderMesh.new()
		line.top_radius = WIRE_RADIUS
		line.bottom_radius = WIRE_RADIUS
		line.height = 1.0
		line.radial_segments = 6
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = Palette.ARC
		line.material = glow
		_wire.mesh = line
		_wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_wire)
	_wire.visible = not span.is_zero_approx()
	if _wire.visible:
		var along := Basis(Quaternion(Vector3.UP, span.normalized()))
		_wire.global_transform = Transform3D(along.scaled_local(Vector3(1.0, span.length(), 1.0)), (ends[0] + ends[1]) * 0.5)


func wire_shown() -> bool:
	return _wire != null and _wire.visible


# A hook that sits in the park, not in a machine or in a pole that already stands.
func _yard_hook() -> void:
	var kit = ctx.player.kit
	if not ctx.player.tree.knob("yard_poles") or not ctx.flow.in_play() or not kit.hooked:
		return
	if is_instance_valid(kit.anchor_body) and (kit.anchor_body.is_in_group("enemy") or combat.poles.owns(kit.anchor_body)):
		return
	var at: Vector3 = kit.anchor
	combat.wake_place(at)
	if places().any(func(place): return place.distance_to(at) < Weapons.YARD_GAP):
		return
	var out: Vector3 = kit.anchor_normal
	if out == Vector3.ZERO:
		out = ctx.player.ball_position() - at
	combat.poles.stand(at, out)
	combat.effects.ring(at, 2.2, Palette.ARC)


func _step_storm(delta: float) -> void:
	_storm_rest = maxf(0.0, _storm_rest - delta)
	_spark -= delta
	var full: bool = _drum >= 1.0 and ctx.player.tree.knob("storm_drum")
	if (not ctx.player.storming() and not full) or _spark > 0.0:
		return
	_spark = Weapons.STORM_SPARK_S
	_spark_turn += 2.4
	var ball: Vector3 = ctx.player.ball_position()
	var side := Vector3(cos(_spark_turn), 0.3, sin(_spark_turn))
	combat.effects.bolt(ball + side * 1.2, ball + side.rotated(Vector3.UP, 1.2) * 2.4, Palette.ARC, SPARK_WIDTH)


func _storm_hit(at: Vector3) -> void:
	if not ctx.player.storming() or _storm_rest > 0.0:
		return
	_storm_rest = Weapons.STORM_REST
	_strike(at, Weapons.DISCHARGE_FULL_SPEED * Weapons.STORM_FORCE, 0.5)


func _step_ride(from: Vector3, to: Vector3) -> void:
	var ball: Vector3 = ctx.player.ball_position()
	var flat: Vector3 = ctx.player.planar_velocity()
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var at := Vector2(ball.x, ball.z)
	var way := (b - a).normalized()
	if not ctx.player.state.grounded or flat.length() < 1.0 or absf(Vector2(flat.x, flat.z).normalized().dot(way)) < Weapons.WIRE_ALONG:
		return
	if at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)) > Weapons.WIRE_REACH:
		return
	_ridden = Weapons.WIRE_LEAVE_S
	if flat.length() < Weapons.WIRE_TOP:
		ctx.player.add_external_accel(flat.normalized() * Weapons.WIRE_PUSH)
	ctx.player.keep_chain()


func _jump_off() -> void:
	if not riding():
		return
	_ridden = 0.0
	ctx.player.push_on(Weapons.WIRE_JUMP_ON)
	ctx.player.add_external_accel(Vector3.UP * Weapons.WIRE_JUMP_UP / get_physics_process_delta_time())


func _call_home(at: Vector3) -> void:
	var from := places()
	if not ctx.player.tree.knob("call_home") or from.is_empty():
		return
	var struck := {}
	var foot := Vector2(at.x, at.z)
	var damage: float = Weapons.CALL_DAMAGE * combat.damage_mod(Weapons.PYLON_TURRET)
	for place in from:
		combat.effects.bolt(place, at, Palette.ARC, FORK_WIDTH)
		var start := Vector2(place.x, place.z)
		for enemy in combat.nearest_enemies((place + at) * 0.5, place.distance_to(at) * 0.5 + 6.0, 24):
			var spot := Vector2(enemy.global_position.x, enemy.global_position.z)
			var gap := spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, start, foot))
			if DamageDoor.dead(enemy) or struck.has(enemy) or gap > Weapons.CALL_WIDTH * 0.5 + combat.enemy_hull(enemy):
				continue
			struck[enemy] = true
			combat.effects.arc(at, enemy.global_position, Palette.ARC)
			combat.apply_kit_hit(enemy, "arc", damage, Vector3.UP, {"knock": 0.0, "source": "special", "impact": "arc"})
	_strike(at, Weapons.DISCHARGE_FULL_SPEED * Weapons.CALL_FORCE * from.size(), 1.0)
	_walls.clear()
	combat.poles.use_up()
	ctx.player.keep_chain()


# A discharge that comes down as lightning, with a fork to every machine it reaches.
func _strike(at: Vector3, speed: float, size: float) -> void:
	var burst: Dictionary = combat.discharge_preview(speed)
	combat.effects.bolt(at + Vector3.UP * BOLT_HEIGHT, at, Palette.ARC, BOLT_WIDTH * size)
	for enemy in combat.nearest_enemies(at, burst["radius"], burst["targets"]):
		combat.effects.bolt(at + Vector3.UP, enemy.global_position, Palette.ARC, FORK_WIDTH)
	combat.effects.shockwave(at, burst["radius"], Palette.ARC)
	combat.discharge_at(at, speed)


func _let_go(at: Vector3) -> void:
	if not ctx.player.tree.knob("storm_drum") or _drum < Weapons.DRUM_LEAST:
		return
	var full := _drum
	_drum = 0.0
	_strike(at, full * Weapons.DRUM_FORCE * Weapons.DISCHARGE_FULL_SPEED, full)
	ctx.player.keep_chain()
