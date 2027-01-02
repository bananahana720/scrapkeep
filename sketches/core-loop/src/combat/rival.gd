extends "res://src/combat/rogue.gd"

# A rogue that is met twice. In the first meeting half its health is as far as it goes:
# then it leaves. What hurt it most is kept, because the second meeting is dressed by it.
#
# What all of them share: it opens only for a ball in reach and stays open for one run-up,
# every good ram staggers it and tears a piece off, and while it fights the rest look on.

signal beaten_off(at: Vector3, scrap: int)

const Ground := preload("res://src/combat/rival_ground.gd")
const Scrap := preload("res://src/combat/rival_scrap.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")

const LEAVE_AT := 0.5
const SLIDE_TOP_MPS := 25.0
const TURN_TOP_RAD := 3.0
const MEETING_S := 120.0
const HARDER_HALF := 0.5
const SLAMMED := "slammed"
const HOOKED := "hooked"
const RAMMED := "rammed"
const WOUND_OF := {"slam": SLAMMED, "stomp": SLAMMED, "ram": RAMMED, "flail": HOOKED}

const REACH := 45.0
const RUN_UP_S := 3.0
const LOST_S := 1.5

const GOOD_RAM := 14.0
const RAM_APART_S := 0.4
# So long after a ram the player is still at it, wherever the two have rolled.
const AT_IT_S := 6.0
const RUSH_FADE := 120.0
const SHARE_SHUT := 0.7
const SHARE_OPEN := 1.4
# Under 1 the ball ploughs on through it instead of being thrown back.
const WEIGHT_OPEN := 0.9
const LEAN_S := 0.7

const STAGE := 60.0
const HOLD_EVERY_S := 0.25
const HOLD_S := 0.6
const KEEPS_BACK := 40.0
# Nobody else stands nearer than this to it, or to where it comes down next, while it fights.
const ELBOW_ROOM := 25.0
const HIDES_IT := 12.0
const GOES_TO := 32.0
const GOES_AT := 9.0
const GOES_STEP := 4.0
const ROLLING := 6.0
# This far behind a ball that drives away it is out of the picture: the camera rides 12 m behind the
# ball. It has to come much nearer again before that ends, or the ball has to turn or slow down.
const LEFT_AT := 16.0
const BACK_AT := 8.0
const ROLLS_ON := 4.0

var meeting := 1
var _beside := Callable()
var started := false
var good_rams := 0
var has_arrived := false
# Where it comes down next while it is in the air.
var goes_to := Vector3.INF

var _hurt := {}
var _hurt_by := RAMMED
var _rush := 0.0
var _since_ram := INF
var _lean := 0.0
var _lean_way := Vector3.FORWARD
var _in_reach := 0.0
var _out_of_reach := 0.0
# Seconds of this meeting since the two are at it.
var met_for := 0.0
var _on_ground_for := 0.0
var _rolled_for := 0.0
var _hold_left := 0.0
var _left_behind := false
var _held := {}
var _loose: Array[MeshInstance3D] = []


func meet(which: int) -> void:
	meeting = which


# `beside` takes a place and a body's radius, and answers with the nearest place that leaves the ball's rides free.
func keep_beside(beside: Callable) -> void:
	_beside = beside


# Whether the ball has come far enough, and rolled for long enough, for it to begin.
func _may_start() -> bool:
	return (not place.has("starts_past_z") or _ball().z > float(place.starts_past_z)) \
		and _on_ground_for >= float(place.get("starts_after_ground_s", 0.0)) \
		and _rolled_for >= float(place.get("starts_after_rolling_s", 0.0))


func in_the_fight() -> bool:
	return has_arrived and not leaving and not is_dead()


# It has come down where it can be fought: now it gets its plate and its mark.
func _arrive() -> void:
	if has_arrived:
		return
	has_arrived = true
	arrived.emit()


# Called first in every tick of a rogue of this kind.
func _watch(delta: float) -> void:
	var speed: float = (target.state.velocity as Vector3).length()
	_rush = maxf(speed, _rush - RUSH_FADE * delta)
	_since_ram += delta
	_lean = maxf(0.0, _lean - delta / LEAN_S)
	_on_ground_for = _on_ground_for + delta if target.state.grounded else 0.0
	_rolled_for += delta if target.planar_velocity().length() >= ROLLING else 0.0
	look_who_leads()
	started = started or _may_start()
	if leaving or not started:
		return
	met_for += delta
	_hold_the_rest(delta)
	if (meeting == 1 and met_for >= MEETING_S) or (place.has("ends_past_z") and _ball().z > float(place.ends_past_z)):
		break_off()


# The ball drives away from it and it is no longer seen: from there no rogue begins a throw or a blow.
func is_left_behind() -> bool:
	return _left_behind


func look_who_leads() -> void:
	var v: Vector3 = target.planar_velocity()
	var behind := _flat_to_ball().dot(v.normalized())
	_left_behind = v.length() >= (ROLLS_ON if _left_behind else ROLLING) and behind > (BACK_AT if _left_behind else LEFT_AT)


# --- its hull stays slow enough to be rolled against ---

# It can land half inside a slope or beside the ball. It climbs out and turns at these speeds
# at most: together, at the end of its arm, they stay under SolidWatch.LIMIT_MPS.
func _slide_body() -> void:
	var before := global_position
	move_and_slide()
	global_position = before + (global_position - before).limit_length(SLIDE_TOP_MPS * get_physics_process_delta_time())


func _pose(delta: float) -> void:
	var before := rotation.y
	super._pose(delta)
	rotation.y = before + clampf(angle_difference(before, rotation.y), -TURN_TOP_RAD * delta, TURN_TOP_RAD * delta)


# --- it is there when it opens ---

func ball_in_reach() -> bool:
	return _flat_to_ball().length() <= REACH


# A place the ball can roll to from where it is, or will be. It opens nowhere else.
func ball_can_come(spot: Vector3, ball: Vector3) -> bool:
	return Ground.can_roll(terrain, get_world_3d().direct_space_state, ball, spot)


func _open_up() -> void:
	_in_reach = 0.0
	_out_of_reach = 0.0


# True once the ball has had its run-up, or has gone.
func _had_its_chance(delta: float, least := RUN_UP_S) -> bool:
	if ball_in_reach():
		_in_reach += delta
		_out_of_reach = 0.0
	else:
		_out_of_reach += delta
	return _in_reach >= maxf(RUN_UP_S, least) or _out_of_reach >= LOST_S


# --- every good ram shows ---

func plating_for(hit_kind: String, part: String) -> float:
	return 0.0 if _is_good_ram(hit_kind) else super.plating_for(hit_kind, part)


func hit_mult(hit_kind: String, _part: String) -> float:
	if not _is_good_ram(hit_kind):
		return 1.0
	return SHARE_OPEN if is_weak() else SHARE_SHUT


# The next hit is judged by the speed the ball has now, whatever hit before.
func judge_afresh() -> void:
	_rush = 0.0
	_since_ram = INF
	_watch(0.0)


func _is_good_ram(hit_kind: String) -> bool:
	return hit_kind in ["ram", "slam", "stomp"] and _rush >= GOOD_RAM


func on_struck(hit_kind: String, part: String, result: Dictionary) -> void:
	super.on_struck(hit_kind, part, result)
	_hurt_by = HOOKED if target != null and target.get("smash_landing") == self else String(WOUND_OF.get(hit_kind, RAMMED))
	if leaving or not _is_good_ram(hit_kind) or _since_ram < RAM_APART_S:
		return
	_since_ram = 0.0
	good_rams += 1
	var way := -_flat_to_ball()
	_lean_way = way.normalized() if way.length() > 0.1 else Vector3.FORWARD
	_lean = 1.0
	tear_off(_lean_way * _rush * 0.6 + Vector3.UP * 9.0)
	_rammed_well()


func _rammed_well() -> void:
	pass


# A piece in the paint it flies in. On the machine it wears another one.
static func torn_view() -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = _box_mesh(Vector3.ONE)
	view.material_override = _dress_painted(Palette.solid(Palette.RUST), 1.6)
	LoosePaint.wear_view(view, 1.0)
	BodyPixels.mark_part(view)
	return view


# A piece that comes off: the one nearest to where the ball hit.
func tear_off(way: Vector3) -> void:
	var best: MeshInstance3D = null
	for piece in _loose:
		if best == null or piece.global_position.distance_to(_ball()) < best.global_position.distance_to(_ball()):
			best = piece
	if best == null:
		return
	_loose.erase(best)
	Scrap.throw_off(world_root, terrain, best.mesh, best.material_override, best.global_transform, way)
	best.queue_free()


func pieces_left() -> int:
	return _loose.size()


func wears(piece: MeshInstance3D) -> bool:
	return piece in _loose


# --- the stage is its own ---

func _hold_the_rest(delta: float) -> void:
	_hold_left -= delta
	if _hold_left > 0.0:
		return
	_hold_left = HOLD_EVERY_S
	_hold_near(_ball(), STAGE)
	if is_on_floor():
		_make_room(global_position)
	if goes_to.is_finite():
		_make_room(goes_to)
	for at in place.get("keeps_back", []):
		_hold_near(Vector3(float(at[0]), 0.0, float(at[1])), KEEPS_BACK)


func _make_room(at: Vector3) -> void:
	for other in AttackBudget.nearby_units(at, ELBOW_ROOM, get_tree()):
		if other == self or not is_ordinary_kind(String(other.get("kind"))) or not other.has_method("rally_to") or other.is_rallying():
			continue
		var spot := way_out(other.global_position, at)
		if spot.is_finite():
			other.rally_to(spot, Vector2(spot.x - other.global_position.x, spot.z - other.global_position.z).length() / GOES_AT)


# Somebody else already stands so close to this place that they would hide it there.
func is_crowded(spot: Vector3) -> bool:
	for other in AttackBudget.nearby_units(spot, HIDES_IT, get_tree()):
		if other != self and is_ordinary_kind(String(other.get("kind"))) and not other.is_dead():
			return true
	return false


# Straight away from `middle`, or as near to that as the ground stays level.
func way_out(from: Vector3, middle: Vector3) -> Vector3:
	var out := from - middle
	out.y = 0.0
	out = out.normalized() if out.length() > 0.5 else Vector3.BACK
	for degrees in [0.0, 40.0, -40.0, 80.0, -80.0]:
		var spot := middle + out.rotated(Vector3.UP, deg_to_rad(degrees)) * GOES_TO
		var level := true
		for k in range(1, 5):
			var at := from.lerp(spot, k / 4.0)
			level = level and absf(terrain.height(at.x, at.z) - terrain.height(from.x, from.z)) <= GOES_STEP
		if level:
			return Vector3(spot.x, terrain.height(spot.x, spot.z), spot.z)
	return Vector3.INF


func _hold_near(at: Vector3, within: float) -> void:
	for other in AttackBudget.nearby_units(at, within, get_tree()):
		if other == self or not is_ordinary_kind(String(other.get("kind"))):
			continue
		if not _held.has(other.get_instance_id()):
			_held[other.get_instance_id()] = true
			if other.has_method("break_attack"):
				other.break_attack()
		AttackBudget.clock_out(other, HOLD_S)


# --- how it was hurt, and how it goes ---

# How it was hurt most so far. Even shares go to the later one.
func wound() -> String:
	var most := 0.0
	var found := RAMMED
	for name in _hurt:
		if float(_hurt[name]) > most or (is_equal_approx(float(_hurt[name]), most) and name == _hurt_by):
			most = float(_hurt[name])
			found = name
	return found


func take_damage(amount: float) -> float:
	if leaving or _dead:
		return 0.0
	var floor_hp := max_hp * LEAVE_AT if meeting == 1 else 0.0
	var removed := minf(amount, hp - floor_hp)
	hp -= removed
	soa_dirty = true
	_hurt[_hurt_by] = float(_hurt.get(_hurt_by, 0.0)) + removed
	if meeting != 1:
		if hp <= 0.0:
			_die()
	elif hp <= floor_hp + 0.01:
		break_off()
		beaten_off.emit(global_position, pays())
	return removed


# How much of this fight is left: in the first meeting it gives up long before it breaks.
func fight_left() -> float:
	var least := max_hp * LEAVE_AT if meeting == 1 else 0.0
	return clampf((hp - least) / maxf(max_hp - least, 1.0), 0.0, 1.0)


# Half of what this fight asks is done, or half the time of a meeting has gone: a slow fight gets its harder half too.
func in_harder_half() -> bool:
	return fight_left() <= HARDER_HALF or met_for >= MEETING_S * HARDER_HALF


# It is met twice, so the harder half of the second fight may have a tune of its own.
func harder_anthem() -> String:
	return String(row.get("anthem_again", row.anthem_heavy)) if meeting > 1 else super.harder_anthem()


func gave_up() -> bool:
	return leaving and not sent_home


# Beaten off in the first meeting it leaves its share of the scrap, as much as it lost of its health.
func pays() -> int:
	if leaving and fight_left() > 0.0:
		return 0
	return ceili(scrap_value * (1.0 - LEAVE_AT)) if meeting == 1 else scrap_value


func at_grips() -> bool:
	return _since_ram < AT_IT_S


# It has had enough, or something bigger begins: it leaves.
func break_off() -> void:
	if leaving or _dead:
		return
	leaving = true
	_start_leaving()


func keeps() -> Dictionary:
	return super.keeps().merged({"hurt": _hurt, "hurt_by": _hurt_by, "pieces": _loose.size()})


func take_up(kept: Dictionary) -> void:
	super.take_up(kept)
	_hurt = kept.get("hurt", {})
	_hurt_by = String(kept.get("hurt_by", ""))
	while _loose.size() > int(kept.get("pieces", _loose.size())):
		_loose.pop_back().queue_free()
