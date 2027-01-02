extends Node3D

# One entry of guard_rows.gd: an enemy that keeps its post and wears a part in the open.
# `wears` names a part, or "missing_half" for the half a hole on the ball asks for; without a hole it is
# an ordinary part. The part comes off when it is hooked, or the guard is beaten or rammed from behind,
# and flies to the ball.
# A row with `braced` names the way to fight its steel stops (combat/brace.gd).
# A row with `yours` holds what the last run left (left_post.gd): it is lined in teal, and no rack sells it for that.

const EventKinds := preload("res://src/core/event_kinds.gd")
const Brace := preload("res://src/combat/brace.gd")
const GuardRows := preload("res://src/world/guard_rows.gd")
const Hunts := preload("res://src/build/hunts.gd")
const Parts := preload("res://src/build/parts.gd")
const Palette := preload("res://src/core/palette.gd")
const PairSeat := preload("res://src/build/pair_seat.gd")
const PairLoop := preload("res://src/world/pair_loop.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const Augments := preload("res://src/movement/augments.gd")

const WAKE_M := 260.0
# The ball starts the fight inside the first and ends it outside the second, both measured from the post.
const POST_WAKE_M := 48.0
const POST_LEASH_M := 54.0
const POST_RETURN := 9.0
const DROP_M := 3.0
# Upright on the shoulders, so its outline stands clear of the body from both sides.
const WORN_AT := Vector3(0.0, 1.9, -0.5)
# Upright and facing ahead. The guard turns to the ball even asleep, so whoever comes sees the counterpart of the
# hole on the ball and not its mirror image.
const WORN_FACE := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
# An ordinary part is long upwards, and stands on the shoulders like a flag.
const SIDE_ON := Basis.IDENTITY
const WORN_SIZE := 3.2
# Beyond TRUE_M the part is drawn larger the farther it is, so that its outline can be told from the far
# end of a straight. The hook reaches nowhere near that far.
const TRUE_M := 60.0
const FAR_SIZE := 2.2
const FAR_RISE := 0.5
const LOOSE_SIZE := 1.8
const SHRINK := 8.0
const BEHIND := -0.25
# After a charge that missed it shows its back this long, as after one into rock.
const OPEN_BACK_S := 1.25
const NEAR_M := 60.0
const PASSED_M := 90.0
const REACH_M := 26.0
const FLY_S := 0.55
const FLY_RISE := 2.5
const FALL := 24.0
const SOURCE := "guard"
const GIVEN := "guard:"
const YOURS_GLOW := 0.9
const YOURS_SHARE := 0.7
# An ordinary part is far smaller than a half. Yours is worn as long as this, whatever its shape.
const YOURS_LONG_M := 2.0

# The part is on the ball.
signal taken

enum { WAITING, WORN, FALLEN, FLYING, TAKEN }

var state := WAITING
var part_id := ""
var guard: Node3D

var _ctx
var _row := {}
var _post := Vector3.ZERO
var _draw := false
var _view: MeshInstance3D
var _loop: PairLoop
var _from := Transform3D.IDENTITY
var _fall_speed := 0.0
var _flown := 0.0
var _came_near := false
var _passed := false
var _charging := false
var _last := Transform3D.IDENTITY


static func rows_in(park: Dictionary) -> Array:
	return GuardRows.of(String(park.get("map", "")))


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "Guard_" + String(row.id)
	top_level = true
	_ctx = ctx_ref
	_row = row
	_draw = draw
	if _ctx.given.taken(GIVEN + String(row.id)):
		state = TAKEN
	_post = _ctx.terrain.drop_point(float(row.at[0]), float(row.at[1]), DROP_M)
	_ctx.events.enemy_struck.connect(_on_struck)
	_ctx.events.harpoon_bit.connect(_on_hooked)
	_ctx.events.hunt_opened.connect(func(_pair_id: String): _dress())


func _physics_process(delta: float) -> void:
	var ball: Vector3 = _ctx.player.shown_position()
	match state:
		WAITING:
			if ball.distance_to(_post) < WAKE_M and not _ctx.calm and _ctx.can_spawn():
				_stand()
		WORN:
			if not is_instance_valid(guard) or guard.is_dead():
				_come_off()
			else:
				_wear_at(ball)
				_last = _view.global_transform
				_show_its_trick()
				if _loop != null:
					_loop.follow(delta, ball.distance_to(guard.global_position), _ctx.player.state.velocity, _fighting(), _half_in_view)
		FALLEN:
			_fall(delta)
			if ball.distance_to(_view.global_position) < REACH_M:
				_fly()
		FLYING:
			_flown += delta
			var t := minf(_flown / FLY_S, 1.0)
			_view.global_transform = _from.interpolate_with(_ctx.build.arrival_pose(part_id), t * t).translated(Vector3.UP * sin(t * PI) * FLY_RISE)
			if t >= 1.0:
				_take()
		TAKEN:
			pass
	_note_passing(ball)


# Where a ball finds the guard and its part. INF once the part has come off.
func offer_at() -> Vector3:
	match state:
		WAITING:
			return _post
		WORN:
			return guard.global_position if is_instance_valid(guard) else _post
		FALLEN, FLYING, TAKEN:
			pass
	return Vector3.INF


# Whether the player has hurt it.
func is_begun() -> bool:
	return state == WORN and is_instance_valid(guard) and float(guard.get("hp")) < float(guard.get("max_hp"))


func _stand() -> void:
	guard = _ctx.spawner.spawn_enemy(String(_row.enemy), _post, "", Vector3.INF, float(_row.get("health", 1.0)))
	if guard == null:
		return
	state = WORN
	guard.died.connect(func(_at: Vector3, _scrap: int): _come_off(), CONNECT_ONE_SHOT)
	if _row.has("braced"):
		Brace.fit(guard, _ctx.spawner, _ctx.player, String(_row.braced), _draw)
	_dress()


func _dress() -> void:
	if state != WORN or not is_instance_valid(guard):
		return
	var wanted := _part_to_wear()
	if wanted == part_id:
		return
	part_id = wanted
	_end_line()
	if _view != null:
		# Out of the tree at once, or the next one cannot have its name.
		_view.get_parent().remove_child(_view)
		_view.queue_free()
	_view = _part_view()
	guard.stand_out(true)
	guard.look_on_after_miss(OPEN_BACK_S)
	guard.crowd_model_root().add_child(_view)
	guard.carry_bounty(_post, _view)
	guard.bounty_wake = POST_WAKE_M
	guard.bounty_leash = POST_LEASH_M
	guard.bounty_return_speed = POST_RETURN
	_view.name = "WornPart"
	_view.visible = _draw
	_wear_at(_ctx.player.shown_position())
	_view.add_to_group(Augments.WORN_GROUP)
	guard.set_meta(Augments.WORN, [_view])
	_last = _view.global_transform
	if _draw and Hunts.pair_of(part_id) != "":
		_loop = PairLoop.new()
		_view.add_child(_loop)
		_loop.trace(Hunts.outline(Hunts.pair_of(part_id)), Hunts.side_of(part_id))


# The guard can outlive this node: its line and its open back go with it.
func _exit_tree() -> void:
	_end_line()
	if state == WORN and is_instance_valid(guard):
		guard.look_on_after_miss(0.0)
		if _row.has("braced"):
			Brace.take_off(guard)


func _end_line() -> void:
	if is_instance_valid(_loop):
		_loop.end()
	_loop = null


func _fighting() -> bool:
	return _ctx.flow.big_fight_on() or _ctx.screen_busy.fighting()


# The half the ball has a hole for, on the screen and with no rock in between.
func _half_in_view() -> bool:
	var eye := get_viewport().get_camera_3d()
	if Hunts.missing(Hunts.pair_of(part_id), _ctx.run.parts) != part_id or eye == null or not eye.is_position_in_frustum(_last.origin):
		return false
	var ray := PhysicsRayQueryParameters3D.create(eye.global_position, _last.origin, Hitscan.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _wear_at(ball: Vector3) -> void:
	var larger := clampf(ball.distance_to(guard.global_position) / TRUE_M, 1.0, FAR_SIZE)
	_view.transform = Transform3D((SIDE_ON if _row.has("yours") else WORN_FACE) * WORN_SIZE * _grown() * larger, WORN_AT + Vector3.UP * FAR_RISE * (larger - 1.0))


func _grown() -> float:
	return YOURS_LONG_M / (WORN_SIZE * _view.mesh.get_aabb().get_longest_axis_size()) if _row.has("yours") else 1.0


func _part_view() -> MeshInstance3D:
	var view := PairSeat.loose_view(part_id)
	if _row.has("yours"):
		var teal := EventKinds.role_color("live")
		var light := Palette.solid(teal, YOURS_GLOW, false)
		light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		light.albedo_color.a = YOURS_SHARE
		view.material_overlay = light
	return view


func _part_to_wear() -> String:
	if String(_row.wears) != Hunts.MISSING_HALF:
		return String(_row.wears)
	var holes := Hunts.open(_ctx.run.parts)
	if not holes.is_empty():
		return Hunts.missing(holes[0], _ctx.run.parts)
	if part_id != "":
		return part_id
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_ctx.run.run_seed, _ctx.run.stage, _row.id])
	return Parts.roll(rng, ["common"], _ctx.run.class_id(), _ctx.run.parts, 1)[0]


# What the finished pair will do for the ball, the guard already does with its charges.
func _show_its_trick() -> void:
	var charging: bool = guard.has_method("is_charging") and guard.is_charging()
	if _charging and not charging and Hunts.pair_of(part_id) != "":
		_ctx.build.show_trick(Hunts.pair_of(part_id), guard.global_position)
	_charging = charging


func _on_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if state != WORN or enemy != guard or kind != "ram":
		return
	var to_ball: Vector3 = _ctx.player.ball_position() - guard.global_position
	to_ball.y = 0.0
	if to_ball.normalized().dot(_seen_front()) < BEHIND:
		_come_off()


# Where the player sees it look. The model turns to the ball while the body keeps the heading of its last attack.
func _seen_front() -> Vector3:
	var front: Vector3 = guard.crowd_model_root().global_basis.z
	return Vector3(front.x, 0.0, front.z).normalized()


func _on_hooked(bitten: Node3D, _at: Vector3) -> void:
	if state == WORN and bitten == _view:
		_come_off()
		_fly()


func _come_off() -> void:
	if state != WORN:
		return
	state = FALLEN
	_fall_speed = 0.0
	_end_line()
	if not is_instance_valid(_view):
		_view = _part_view()
		add_child(_view)
	elif _view.get_parent() != self:
		_view.get_parent().remove_child(_view)
		add_child(_view)
	_view.remove_from_group(Augments.WORN_GROUP)
	if is_instance_valid(guard):
		guard.remove_meta(Augments.WORN)
		guard.stand_out(false)
		guard.look_on_after_miss(0.0)
	_view.visible = _draw
	_view.global_transform = _last


func _fall(delta: float) -> void:
	var at := _view.global_position
	_fall_speed += FALL * delta
	at.y = maxf(at.y - _fall_speed * delta, _ctx.terrain.drop_point(at.x, at.z, 1.0).y)
	var size := move_toward(_view.scale.x, LOOSE_SIZE * _grown(), SHRINK * delta)
	_view.global_transform = Transform3D(_view.global_basis.orthonormalized() * size, at)


func _fly() -> void:
	state = FLYING
	_flown = 0.0
	_from = _view.global_transform


func _take() -> void:
	state = TAKEN
	_view.queue_free()
	_ctx.given.take(GIVEN + String(_row.id))
	_ctx.run.add_part(part_id, SOURCE)
	taken.emit()
	_meet()


# Rolling on is allowed: once the post is well behind, or its part is left lying, racks may sell it. A guard that
# found no room to stand is passed like any other.
func _note_passing(ball: Vector3) -> void:
	if _passed:
		return
	var away := ball.distance_to(_post)
	_came_near = _came_near or away < NEAR_M or state == FALLEN
	if _came_near and away > PASSED_M:
		_passed = true
		_meet()


func _meet() -> void:
	if _row.has("yours"):
		return
	var pair_id := Hunts.pair_of(part_id if part_id != "" else _part_to_wear())
	if pair_id != "":
		_ctx.run.meet_guard(pair_id)
