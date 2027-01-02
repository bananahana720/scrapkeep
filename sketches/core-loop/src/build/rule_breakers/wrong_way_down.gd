extends "res://src/build/rule_breakers/effect.gd"

# Hit a wall hard and the spot you hit is the floor: light machines in front of that wall fall onto it. Hit another
# wall while they still fall and they swing across to that one, faster and harder, up to three walls. Then it rests.
# The boulder of The Pot falls to it too, once. Rammed at a wall it makes that wall the ground, and each ram that sends it
# back in time shakes the machines off, drops them again harder, and keeps the wall down a little longer.
# With No Floor up is away from the wall while it is down: a jumped slam throws the pack off it, out over the park, and
# the slam up there drives it back, harder from further out. Too late and it has come back by itself.
# The ball keeps its own gravity. A falling machine passes through the ball and cannot strike.

const SIDEWAYS := 0.4
const SAME_WALL := 0.7
const OFF_FLOOR := 0.12
# First they all tip over, in this time, and only then they drop.
const TIP_S := 0.14
# A volley shakes them off the wall for this long.
const SHAKE_S := 0.28
const SHAKE_SPEED := 14.0
# Thrown off the wall they come back to it this fast, in m/s each second.
const RISE_FALL := 26.0
# So long the wall stays down for those that are driven back, and for those that come back by themselves.
const HOME_S := 1.0
# Each one's shadow on the wall it falls to: small and dark when it is near.
# Loose grit off the ground drops to the wall with them, each grain by itself and faster and faster: nothing that pulls
# does that, only a new down.
const GRAINS := 90
const GRIT_FALL := 42.0
const GRIT_WIDE := 13.0
const GRIT_DEEP := 15.0
const GRIT_S := 1.1
const SHADOW_FAR := 2.6
const SHADOW_NEAR := 1.1
const SHADOW_OFF := 0.12
const BOB_AT := Vector3(-1.3, 0.95, 0.15)
# A bob on a hand's breadth of string swings there and back in this time. A jerk of the ball leaves it behind.
const BOB_SWING_S := 0.85
const BOB_LOSS := 0.16
const BOB_LAG := 0.03
const BOB_MOST := 1.1

var _wall := Vector3.ZERO
var _at := Vector3.ZERO
var _left := 0.0
var _rest := 0.0
var _pull := 0.0
var _swings := 0
# How often the boulder has struck the wall in this game.
var _volleys := 0
# Thrown off the wall: how fast it began, how long ago, and how far out each one was when it was driven back.
var _rise := 0.0
var _rise_age := 0.0
var _driven := {}
var _falling: Array[Node3D] = []
var _hit := {}
var _mark: Node3D
var _grit: MultiMesh
var _grit_view: MultiMeshInstance3D
var _grit_age := GRIT_S
# How far along the wall from the blow the machines are.
var _grit_off := 0.0
# For each grain: along the wall, up, and how far from it, all in metres.
var _grains: Array[Vector3] = []
var _shadows: Array[MeshInstance3D] = []
var _mat: StandardMaterial3D
var _bob: Node3D
var _bob_way := Vector3.DOWN
var _bob_speed := Vector3.ZERO
var _ball_was := Vector3.ZERO
var _bob_ring: MeshInstance3D
var _bob_mat: StandardMaterial3D


func _ready() -> void:
	hear(ctx.events.bumped, _on_bumped)
	hear(ctx.events.enemy_walled, _on_walled)
	_mat = glow(Palette.ARC)
	_mark = Node3D.new()
	_mark.top_level = true
	_mark.visible = false
	add_child(_mark)
	fix(_mark, hoop(1.6, 1.48), _mat)
	# The wall is the ground now: under each machine that falls lies its shadow, as on any ground.
	var spot := CylinderMesh.new()
	spot.top_radius = 1.0
	spot.bottom_radius = 1.0
	spot.height = 0.04
	spot.rings = 0
	for i in int(p("most")):
		var shadow := piece(self, spot, Palette.unshaded(Color(Palette.CHARCOAL, 0.4)))
		shadow.top_level = true
		shadow.visible = false
		_shadows.append(shadow)
	_gather_grit()
	_hang_bob()


func _gather_grit() -> void:
	var grain := BoxMesh.new()
	grain.size = Vector3(0.16, 1.0, 0.16)
	_grit = MultiMesh.new()
	_grit.transform_format = MultiMesh.TRANSFORM_3D
	_grit.mesh = grain
	_grit.instance_count = GRAINS
	_grit_view = MultiMeshInstance3D.new()
	_grit_view.multimesh = _grit
	_grit_view.material_override = Palette.solid(Palette.LEDGER_CREAM.darkened(0.25))
	_grit_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grit_view.top_level = true
	_grit_view.visible = false
	add_child(_grit_view)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in GRAINS:
		_grains.append(Vector3(rng.randf_range(-GRIT_WIDE, GRIT_WIDE), rng.randf_range(0.1, 1.4), rng.randf_range(2.0, GRIT_DEEP)))


func _stir_grit() -> void:
	_grit_age = 0.0
	_grit_off = 0.0
	for enemy in _falling:
		_grit_off += (enemy.global_position - _at).dot(_wall.cross(Vector3.UP)) / _falling.size()


func _drop_grit(delta: float) -> void:
	_grit_age += delta
	_grit_view.visible = _grit_age < GRIT_S and _left > 0.0
	if not _grit_view.visible:
		return
	var along := _wall.cross(Vector3.UP)
	var foot := Vector3(_at.x, ground_below(_at + _wall), _at.z) + along * _grit_off
	var turn := Basis(Quaternion(Vector3.UP, _wall))
	var fell := maxf(0.0, _grit_age - TIP_S)
	for i in GRAINS:
		var grain := _grains[i]
		var high := maxf(0.1, grain.z - 0.5 * GRIT_FALL * fell * fell)
		# A streak while it falls, a crumb before and after.
		var long := clampf(GRIT_FALL * fell * 0.05, 0.16, 1.6) if high > 0.1 else 0.16
		var size := 1.0 - smoothstep(GRIT_S * 0.75, GRIT_S, _grit_age)
		_grit.set_instance_transform(i, Transform3D(turn.scaled_local(Vector3(size, long * size + 0.001, size)), foot + along * grain.x + Vector3.UP * grain.y + _wall * high))


# A plumb line on the ball: it points at what is down now. Its ring is whole when the next wall counts.
func _hang_bob() -> void:
	_bob = Node3D.new()
	_bob.name = "PlumbLine"
	ctx.player.pod_mount().add_child(_bob)
	var line := CylinderMesh.new()
	line.top_radius = 0.02
	line.bottom_radius = 0.02
	line.height = 0.3
	fix(_bob, line, Palette.solid(Palette.LEDGER_CREAM), Vector3.DOWN * 0.15)
	var lead := CylinderMesh.new()
	lead.top_radius = 0.11
	lead.bottom_radius = 0.0
	lead.height = 0.3
	fix(_bob, lead, Palette.solid(Palette.BRASS), Vector3.DOWN * 0.42)
	_bob_mat = glow(Palette.ARC, 1.0)
	_bob_ring = piece(_bob, hoop(0.17, 0.13), _bob_mat)


func _exit_tree() -> void:
	super()
	if is_instance_valid(_bob):
		_bob.queue_free()


func forget() -> void:
	_let_go()
	_rest = 0.0


func _on_bumped(at: Vector3, normal: Vector3, speed: float) -> void:
	if live() and absf(normal.y) <= SIDEWAYS and speed >= p("min_speed"):
		turn_down(at, flat(normal).normalized())


# The wall at `at`, whose face looks along `normal`, is down from now on.
func turn_down(at: Vector3, normal: Vector3) -> void:
	var swing := _left > 0.0
	if _rest > 0.0 or swing and (normal.dot(_wall) > SAME_WALL or _swings >= int(p("walls"))):
		return
	_swings = _swings + 1 if swing else 1
	_rise = 0.0
	_driven.clear()
	_wall = normal
	_at = at
	_left = p("seconds")
	_pull = TIP_S
	_hit.clear()
	_take_hold()
	_stir_grit()
	_mark.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)), at + normal * 0.15)
	_mark.visible = true
	sound("core_slam", 0.0, 0.6 + 0.12 * _swings)


func _take_hold() -> void:
	drop_beaten(_falling)
	var reach := p("radius")
	for enemy: Node3D in near(_at + _wall * reach * 0.5, reach, 99):
		if _falling.size() >= int(p("most")):
			break
		if not enemy in _falling and throwable(enemy, p("most_weight")) and (enemy.global_position - _at).dot(_wall) > 0.0:
			_falling.append(enemy)
			rules.hold(enemy, part_id)
			enemy.call("break_attack")


# The boulder strikes a wall. True when it is in the game: then it flies back free.
func meet_boulder(at: Vector3, normal: Vector3, speed: float, sent: bool) -> bool:
	if not live() or speed < p("min_speed") or not sent and (_left <= 0.0 or _volleys > 0 or _thrown()):
		return false
	var again := _left > 0.0 and normal.dot(_wall) > SAME_WALL
	if not again:
		var had := _swings
		turn_down(at, normal)
		if _left <= 0.0 or _swings == had:
			return false
	_volleys += 1
	_rise = 0.0
	_driven.clear()
	_left = p("volley_seconds")
	if again:
		_at = at
		_hit.clear()
		_take_hold()
		_pull = SHAKE_S
		_stir_grit()
		for enemy in _falling:
			enemy.call("knock", _wall + Vector3.UP * 0.4, SHAKE_SPEED * weight(enemy))
	effects().call("ring", at, 1.5 + 0.7 * _volleys, Palette.ARC)
	sound("slam_boom", 0.0, 0.9 + 0.15 * _volleys)
	return true


# The whole pack is thrown off the wall. False while no wall is down or nobody falls to it.
func lift(speed: float) -> bool:
	drop_beaten(_falling)
	if _left <= 0.0 or _falling.is_empty():
		return false
	_rise = speed
	_rise_age = 0.0
	_driven.clear()
	_hit.clear()
	_pull = 0.0
	_left = 2.0 * speed / RISE_FALL + HOME_S
	_turn_round(_wall * speed)
	return true


# A knock only counts if it is the stronger one, so what they have from their fall is taken off them first.
func _turn_round(to: Vector3) -> void:
	for enemy in _falling:
		if throwable(enemy, p("most_weight")):
			enemy.call("redirect_knock", to, to.length())


func lifted() -> bool:
	return _rise > 0.0


# From the throw off the wall until they are home again the boulder stays out of it, unless the ball sends it.
func _thrown() -> bool:
	return _rise > 0.0 or not _driven.is_empty()


# Back into the wall, all of it: how many that were. Each one strikes the harder the further out it was.
func drive() -> int:
	drop_beaten(_falling)
	for enemy in _falling:
		if not _hit.has(enemy.get_instance_id()):
			_driven[enemy.get_instance_id()] = maxf(0.0, (enemy.global_position - _at).dot(_wall))
	_rise = 0.0
	_pull = 0.0
	var furthest: float = _driven.values().max() if not _driven.is_empty() else 0.0
	_left = HOME_S + furthest / p("drive_speed")
	_turn_round(-_wall * p("drive_speed"))
	return _driven.size()


func volleys() -> int:
	return _volleys


func falling() -> Array[Node3D]:
	return _falling


func swings() -> int:
	return _swings if _left > 0.0 else 0


func resting() -> bool:
	return _rest > 0.0


func _physics_process(delta: float) -> void:
	_show_bob(delta)
	if _rest > 0.0:
		_rest = maxf(0.0, _rest - delta)
		if _rest == 0.0 and live():
			sound("scrap_tick", 0.0, 1.5)
	if _left <= 0.0:
		return
	_left -= delta
	_pull -= delta
	_rise_age += delta
	drop_beaten(_falling)
	rules.keep_hold(_falling)
	var share := clampf(_left / p("seconds"), 0.0, 1.0)
	_mat.albedo_color.a = 0.25 + 0.6 * share
	_mark.scale = Vector3.ONE * (1.8 - 0.8 * share)
	for enemy in _falling:
		enemy.call("tip_over", -_wall, delta * 3.0)
	_lay_shadows()
	_drop_grit(delta)
	if _pull <= 0.0:
		_pull = p("pull_every")
		if _rise > 0.0:
			_fall(RISE_FALL * _rise_age - _rise)
		elif not _driven.is_empty():
			_fall(p("drive_speed"))
		else:
			_fall(p("fall_speed") * (1.0 + (1.0 - share) * p("speed_up")) * (1.0 + p("swing_speed") * (_swings - 1)))
	if _left <= 0.0:
		_let_go()


func _fall(speed: float) -> void:
	for enemy in _falling:
		if throwable(enemy, p("most_weight")) and not _hit.has(enemy.get_instance_id()):
			var way := _down_from(enemy.global_position) if speed > 0.0 else _wall
			enemy.call("knock", way + Vector3.UP * OFF_FLOOR, absf(speed) * weight(enemy))
	var boulder := rules.boulder()
	if boulder != null and _volleys == 0 and not _thrown() and (boulder.global_position - _at).dot(_wall) > 0.0 and boulder.global_position.distance_to(_at) < p("radius") * 1.5:
		boulder.call("fling", _down_from(boulder.global_position) * speed)


# Side by side, as rain does. Only one that would miss the wall falls to where the ball struck it.
func _down_from(here: Vector3) -> Vector3:
	var far := p("radius") * 2.0
	var under := PhysicsRayQueryParameters3D.create(here, here - _wall * far, 1)
	if not get_world_3d().direct_space_state.intersect_ray(under).is_empty():
		return -_wall
	return flat(_at - here).normalized()


func _lay_shadows() -> void:
	# An eye behind the wall looks through it: there the marks on it would hang before the picture.
	var lens := get_viewport().get_camera_3d() if is_inside_tree() else null
	var seen := _left > 0.0 and lens != null and (lens.global_position - _at).dot(_wall) > 0.0
	_mark.visible = seen
	for i in _shadows.size():
		var shadow := _shadows[i]
		shadow.visible = seen and i < _falling.size() and not _hit.has(_falling[i].get_instance_id())
		if shadow.visible:
			var here := _falling[i].global_position
			var high := maxf(0.0, (here - _at).dot(_wall))
			var wide := lerpf(SHADOW_NEAR, SHADOW_FAR, clampf(high / p("radius"), 0.0, 1.0))
			shadow.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, _wall)).scaled_local(Vector3(wide, 1.0, wide)), here - _wall * (high - SHADOW_OFF))


func _on_walled(enemy: Node3D, at: Vector3, normal: Vector3, speed: float) -> void:
	if _left <= 0.0 or not enemy in _falling or normal.dot(_wall) < SAME_WALL or _hit.has(enemy.get_instance_id()):
		return
	_hit[enemy.get_instance_id()] = true
	sound("chain_crash", -4.0, 0.9 + 0.06 * _hit.size())
	effects().call("spark", at, Palette.ARC)
	var out: float = _driven.get(enemy.get_instance_id(), 0.0)
	hit(enemy, (1.0 + out * p("drive_blow")) * (p("blow") + p("blow_per_speed") * speed) * (1.0 + p("swing_blow") * (_swings - 1) + p("volley_blow") * maxi(0, _volleys - 1)))


func _let_go() -> void:
	if _left > 0.0 or not _falling.is_empty() or _swings > 0:
		_rest = p("rest")
	_left = 0.0
	_swings = 0
	_volleys = 0
	_rise = 0.0
	_driven.clear()
	drop_all(_falling)
	if _mark != null:
		_mark.visible = false
		_grit_view.visible = false
	_lay_shadows()


func _show_bob(delta: float) -> void:
	var down := -_wall if _left > 0.0 else Vector3.DOWN
	seat(_bob, BOB_AT)
	var ball: Vector3 = ctx.player.state.velocity
	var pulled := (down - ((ball - _ball_was) / delta * BOB_LAG).limit_length(BOB_MOST)).normalized()
	_ball_was = ball
	var swing := TAU / BOB_SWING_S
	_bob_speed += ((pulled - _bob_way) * swing * swing - _bob_speed * 2.0 * BOB_LOSS * swing) * delta
	_bob_way = (_bob_way + _bob_speed * delta).normalized()
	if _bob_way.y < 0.999:
		_bob.global_basis = Basis(Quaternion(Vector3.DOWN, _bob_way))
	var whole := 1.0 - _rest / p("rest")
	_bob_ring.scale = Vector3.ONE * (0.35 + 0.65 * whole)
	_bob_mat.albedo_color = Palette.ARC if whole >= 1.0 else Palette.STEEL
