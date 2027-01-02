extends RefCounted
# The glazed Warden of an open yard. Its phrase (glaze_phrase.gd) is hot or cold by turns, and only the other heat takes a
# plate off it: a cold ball while it burns, a glowing one while it is cold. A ball of its own heat slides off along its flank
# with all its speed. Four plates; under the last there is only clay.
#
# The ball goes through its solid body (target.exceptions), and what a touch means is said here. How it looks is
# presentation/glaze_view.gd, which follows the phrase and the signals below. The fight is the same without it.

# It was hit and nothing gives. When that is because of its heat, a sign says which one it takes. It rocks away from a hit
# that counts.
signal rang(ball_glows: bool, says_why: bool)
signal rocked(way: Vector3, hard: float)
# A plate comes off and lies down there.
signal plate_fell(part: StringName, at: Transform3D)
signal lid_struck
signal dusty(at: Vector3, count: int)
# A patch of fire on the ground, as built by the heat works, and how long it burns.
signal ember_laid(built: Dictionary, seconds: float)
signal ember_out(built: Dictionary)
signal gave_out

const BossPosture := preload("res://src/combat/boss_posture.gd")
const Phrase := preload("res://src/combat/glaze_phrase.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const Warden := preload("res://src/combat/warden.gd")

const FLUE := "flue"
# The order its plates go in, by the side the ball hits. The brow is always the last.
const FROM_LEFT: Array[StringName] = [&"PlateLeft", &"PlateBack", &"PlateRight", &"PlateBrow"]
const FROM_RIGHT: Array[StringName] = [&"PlateRight", &"PlateBack", &"PlateLeft", &"PlateBrow"]
# How fast a hit must be to count, and how long after one the same touch is still that hit.
const HIT_MPS := 12.0
const SAME_HIT_S := 0.6
# Under this a touch is only a touch.
const TOUCH_MPS := 4.0
const SKIN_M := 0.05
# The barrel of the standing body: half its length, its middle's height, how thick.
const BARREL_FROM_Z := -4.4
const BARREL_TO_Z := 6.0
const BARREL_Y := 2.3
const BARREL_M := 1.95
const WHEEL_HALF_M := 1.6
const WHEEL_M := 2.9
# How far from the yard's middle the ball wakes it.
const WAKES_M := 72.0
const WAKES_UP_M := 14.0
# A second right hit in the same window loads the guard by so much and takes no plate. Full, the guard drops one.
const AGAIN := 50.0
# Whatever is fired, so many seconds of its own fire into the flue turn the breath back. A shot is its share of that.
const CHOKES_S := 0.7
const FLUE_M := 1.3
# How near to the flue a shot has to pass. These two end on the ground: what passes under it counts for them.
const SHOT_NEAR_M := 2.0
const SHOT_UNDER_M := 3.0
const GROUND_WEAPONS := [Weapons.CANNON_LANE, Weapons.STICKY_CHARGE]
# For so long after a wrong hit the goal line says why it rang.
const SAYS_WHY_S := 4.0
const FLUE_UP := Vector3(0.0, 5.0, 0.86)
const WRONG_GAIN := 0.25
# What the fan leaves behind burns so long, and is so wide.
const EMBER_S := 4.0
const EMBER_M := 7.0
# So near the pool's middle the steam takes the ball along, and it comes down on the clay brow.
const STEAM_M := 13.0
const STEAM_UP := 20.0
const FAN_UP_M := 7.0
const LOW_UP_M := 3.0
const SHOVE_M := 3.5
# What each blow is called when it was the last one (core/event_kinds.gd).
const ATTACK_IDS := {"fan": "W10", "roll": "W11", "cross": "W11", "tail": "W12", "land": "W13"}
const STUCK_S := 40.0


class Glaze:
	extends "res://src/combat/boss_posture.gd"
	var mounted_warden: WeakRef
	var fight: WeakRef

	# A ram is judged by the fight itself, where it touches. A shot of the wrong heat only scratches.
	func judge(hit: Dictionary) -> Dictionary:
		var out := super(hit)
		var own: RefCounted = fight.get_ref()
		if bool(out.get("contact", false)):
			out.merge({"gain": 0.0, "glance": true, "full": false}, true)
		elif own != null and own.call(&"shot_takes") != &"right":
			out.merge({"gain": minf(WRONG_GAIN, float(out.get("gain", 0.0))), "glance": true, "full": false}, true)
		return out

	func apply(result: Dictionary, frame: int) -> void:
		if result.get("knot", false):
			if chunks > 0:
				chunks -= 1
				shatter_frame = frame
			posture = 0.0
			idle = 0.0
			return
		if chunks == 0:
			return
		posture = minf(HOLD_CAP, posture + float(result.get("gain", 0.0)))
		if float(result.get("gain", 0.0)) > 0.0:
			idle = 0.0


var phrase := Phrase.new()
# The body that is seen, once there is one.
var figure_node: Node3D
# Hits of the wrong heat, and how often each blow met the ball.
var wrong_hits := 0
var struck := {"fan": 0, "roll": 0, "cross": 0, "tail": 0, "land": 0}
var choked := 0
var _w: WeakRef
var _signs := {}
# The mark whose blow has met the ball last.
var _hurt := -1
var _since_hit := INF
var _since_wrong := INF
var _flue := 0.0
var _embers: Array[Dictionary] = []
var _middle := Vector3.ZERO
var _pool := Vector3.INF
var _fire := Vector3.INF
var _works: Object
# The plates it still wears.
var _worn: Array[StringName] = [&"PlateBack", &"PlateLeft", &"PlateRight", &"PlateBrow"]
var _idle := 0.0
var _over := false


func charge_allowed(_warden: Warden) -> bool:
	return false


func mount_offset(w: Warden, _clock: float) -> Vector3:
	var at: Vector3 = phrase.place().at
	return Vector3(at.x, _land(w, at) + at.y + float(w.HALF_HEIGHT), at.z) - w.home


func _land(w: Warden, at: Vector3) -> float:
	var ground: Object = w.terrain
	return ground.call(&"height", at.x, at.z)


func install(w: Warden) -> void:
	_w = weakref(w)
	var guard := Glaze.new()
	guard.fight = weakref(self)
	w.replace_posture(guard)
	guard.chunks = Phrase.PLATES
	guard.drain_rate = 0.0
	w.set_meta("warden_hint", "")
	# The light stands in the middle of the yard, where it rolls.
	w.set_meta("hides_beacon", true)
	w.set_meta("hides_goal_mast", true)
	w.set_meta("engage_radius", WAKES_M)
	var ball: Object = w.target
	var lets_through: Object = ball.get(&"exceptions")
	lets_through.call(&"hold", w)
	var yard: Dictionary = w.spec.get("yard", {})
	var mid: Array = yard.get("middle", [w.home.x, w.home.z])
	_middle = Vector3(mid[0], 0.0, mid[1])
	_works = _heat(w)
	_find_beds()
	var gate: Array = yard.get("gate", [_middle.x, 0.0, _middle.z])
	phrase.setup({"middle": _middle, "pool": _pool if _pool.is_finite() else _middle, "at": Vector3(w.home.x, 0.0, w.home.z),
		"gate": Vector3(gate[0], 0.0, gate[2]), "gate_up": float(gate[1])})
	var events := _of(_of(w.fleet, &"ctx"), &"events")
	if events != null:
		var fired: Signal = events.get(&"shot_fired")
		SignalLifetime.listen(w, fired, on_shot)
	var _a := phrase.began.connect(_on_state)
	var _b := phrase.marked.connect(_on_mark)
	var _c := phrase.struck.connect(_on_struck_time)
	var _d := phrase.spent.connect(_on_spent)
	var _e := phrase.embers.connect(_on_embers)
	w.hide_placeholder_body()
	w.goal = where


# The heat of the place. A yard without any has a cold ball and no water.
func _heat(w: Warden) -> Object:
	if w.spec.has("heat_works"):
		return w.spec.heat_works
	var world := _of(_root(w), &"world")
	return world.get(&"heat_works") if world != null else null


# What hangs under the running game, or nothing: a test and a grey yard have no such game around the fight.
static func _of(owner: Object, what: StringName) -> Object:
	return owner.get(what) if owner != null else null


static func _root(w: Warden) -> Object:
	return _of(_of(w.fleet, &"ctx"), &"root")


static func _ball_at(w: Warden) -> Vector3:
	var ball: Object = w.target
	return ball.call(&"shown_position")


# The water and the fire that lie nearest to the yard's middle.
func _find_beds() -> void:
	if _works == null:
		return
	var laid: Array = _works.get(&"rows")
	for row: Dictionary in laid:
		if row.kind != "pool" and row.kind != "fire":
			continue
		var at: Vector3 = row.frame.origin
		var best := _pool if row.kind == "pool" else _fire
		if not best.is_finite() or _flat(at - _middle) < _flat(best - _middle):
			if row.kind == "pool":
				_pool = at
			else:
				_fire = at


# Where its feet are.
func _foot() -> Vector3:
	var w: Warden = _w.get_ref()
	var at: Vector3 = phrase.place().at
	return Vector3(at.x, (_land(w, at) if w != null else 0.0) + at.y, at.z)


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func glows() -> bool:
	return _works != null and _of(_works, &"glow").call(&"hot")


func shot_takes() -> StringName:
	return phrase.takes(glows())


static func _ball_speed(w: Warden) -> Vector3:
	var ball: Object = w.target
	var state: Variant = ball.get(&"state")
	return state[&"velocity"]


# --- one step --------------------------------------------------------------------------------------

func step(w: Warden, delta: float) -> void:
	if _over:
		return
	var at: Vector3 = _ball_at(w)
	if _works == null:
		_works = _heat(w)
		_find_beds()
	if phrase.asleep():
		if _flat(at - _middle) < WAKES_M and at.y < _land(w, at) + WAKES_UP_M:
			phrase.wake()
			_sound("cave_in_rumble", 0.8, 3.0)
			var flow := _of(_of(w.fleet, &"ctx"), &"flow")
			if flow != null and flow.has_method(&"begin_fight"):
				var _begun: Variant = flow.call(&"begin_fight")
		_say(w)
		return
	_since_hit += delta
	_since_wrong += delta
	_idle += delta
	phrase.step(delta, at)
	_step_signs(w)
	_step_embers(delta)
	# The steam may have thrown the ball in this very step.
	_touch(w, at, _ball_speed(w))
	_loaded(w, at)
	_say(w)


# A guard that shots have filled drops a plate.
func _loaded(w: Warden, at: Vector3) -> void:
	if w.posture() >= BossPosture.HOLD_CAP - 0.01 and phrase.plates > 0 and shot_takes() == &"right":
		_pay(w, (w.global_position - at).slide(Vector3.UP).normalized())


func _say(w: Warden) -> void:
	if phrase.asleep():
		w.guard_words = ""
	elif phrase.state == &"stun":
		w.guard_words = "Hit it now, hot or cold"
	elif _since_wrong < SAYS_WHY_S and shot_takes() == &"wrong":
		w.guard_words = "Hot on hot slides off. Cool off in the pool" if glows() else "Cold on cold slides off. Roll through the fire"
	elif phrase.is_hot():
		w.guard_words = "Cool off in the pool, it burns" if glows() else "Hit it while you are cold"
	else:
		w.guard_words = "Hit it while you glow" if glows() else "Roll through the fire, it is cold"


# Where the ball goes now, from where it is: to the water, to the fire, or at the body.
func where(_ball: Vector3) -> Variant:
	if phrase.asleep() or phrase.state == &"stun":
		return null
	if phrase.is_hot() and glows() and _pool.is_finite():
		return _pool
	if not phrase.is_hot() and not glows() and _fire.is_finite():
		return _fire
	return null


# --- touching it -------------------------------------------------------------------------------------

# The point of the body nearest to `at`, from the same sums as its picture, so it is the same at every frame rate.
func nearest(at: Vector3) -> Vector3:
	var place := phrase.place()
	var frame := Transform3D(Basis(Vector3.UP, place.yaw), _foot())
	var local := frame.affine_inverse() * at
	if phrase.curled():
		var hub := Vector3(0.0, Phrase.WHEEL_M, 0.0)
		var off := Vector2(local.y - hub.y, local.z).limit_length(WHEEL_M)
		return frame * Vector3(clampf(local.x, -WHEEL_HALF_M, WHEEL_HALF_M), hub.y + off.x, off.y)
	var core := Vector3(0.0, BARREL_Y - (1.0 if phrase.state == &"stun" else 0.0), clampf(local.z, BARREL_FROM_Z, BARREL_TO_Z))
	return frame * (core + (local - core).limit_length(BARREL_M))


func _touch(w: Warden, at: Vector3, v: Vector3) -> void:
	var on := nearest(at)
	var away := at - on
	if away.length() > Tuning.RADIUS + SKIN_M:
		return
	var out := away.slide(Vector3.UP).normalized()
	if out == Vector3.ZERO:
		out = (at - w.global_position).slide(Vector3.UP).normalized()
	if out == Vector3.ZERO:
		out = Vector3.RIGHT
	var into := -v.dot(out)
	if phrase.curled() and _rolls():
		_run_over(w, out, v)
		return
	if into <= 0.0:
		return
	if v.length() >= HIT_MPS or into >= HIT_MPS * 0.7:
		_hit(w, at, on, out, v)
	_glance(w, out, v)


func _rolls() -> bool:
	return phrase.state in [&"roll", &"cross", &"run"]


func _hit(w: Warden, _at: Vector3, on: Vector3, out: Vector3, v: Vector3) -> void:
	if _since_hit < SAME_HIT_S:
		return
	_since_hit = 0.0
	var how := phrase.takes(glows())
	if how != &"right":
		if how == &"wrong":
			wrong_hits += 1
			_since_wrong = 0.0
			w.show_guard(minf(0.99, w.posture() / BossPosture.FULL + 0.01))
		# It rings like the thing it is, in the ball's own colour, and nothing of it gives.
		rang.emit(glows(), how == &"wrong")
		_sound("bay_bell_ring", 1.5 if how == &"wrong" else 1.1, 2.0, on)
		return
	_idle = 0.0
	var events := _of(_of(w.fleet, &"ctx"), &"events")
	if events != null:
		var told: Signal = events.get(&"enemy_struck")
		told.emit(w, "ram", v.length())
	rocked.emit(-out, SHOVE_M * minf(1.6, v.length() / 20.0))
	_sound("smash_crack", 0.8, 3.0, on)
	if phrase.paid == 0:
		_pay(w, -out)
		return
	phrase.hit_again()
	w.apply_posture_hit({"gain": minf(AGAIN, BossPosture.HOLD_CAP - w.posture())})


# It slides on along the flank with all the speed it had. Whoever comes head on goes round by the side it is nearer to.
func _glance(w: Warden, out: Vector3, v: Vector3) -> void:
	var flat := v.slide(Vector3.UP)
	var along := flat.slide(out)
	if along.length() < flat.length() * 0.35:
		var side := out.cross(Vector3.UP)
		along += side * flat.length() * (1.0 if along.dot(side) >= 0.0 else -1.0)
	var way := (along.normalized() + out * 0.35).normalized()
	_send(w, way * flat.length() + Vector3.UP * v.y, "glanced")


# The one door for a throw: off its flank, off its wheel, up on its steam. It turns the ball and may add to its speed. It takes
# none away, over the ground or up and down: a fast ball leaves as fast as it came.
func _send(w: Warden, velocity: Vector3, cause: String) -> void:
	var ball: Object = w.target
	var had := _ball_speed(w)
	var level := velocity.slide(Vector3.UP)
	level = level.normalized() * maxf(level.length(), _flat(had))
	velocity = level + Vector3.UP * (velocity.y if absf(velocity.y) >= absf(had.y) else absf(had.y) * (signf(velocity.y) if velocity.y != 0.0 else 1.0))
	var _sent: Variant = ball.call(&"set_velocity_now", velocity, cause)


# The wheel does not stop for a ball. It throws it aside.
func _run_over(w: Warden, out: Vector3, v: Vector3) -> void:
	var id := "cross" if phrase.state == &"cross" else "roll"
	var ahead: Vector3 = Phrase.ahead(phrase.place().yaw)
	var side := ahead.cross(Vector3.UP)
	var way := side * (1.0 if out.dot(side) >= 0.0 else -1.0)
	if v.dot(way) < Phrase.ROLL_MPS * 0.8:
		_send(w, way * Phrase.ROLL_MPS + ahead * 4.0 + Vector3.UP * 6.0, "run_over")
	for serial: int in _signs:
		if _signs[serial].mark.id == id and _signs[serial].mark.on:
			_blow(w, id, serial)
			return


# A plate comes off whole and lies down beside it, bulge up.
func _pay(w: Warden, push: Vector3) -> void:
	var side := -push if push != Vector3.ZERO else Vector3.RIGHT
	var left := Vector3(cos(phrase.place().yaw), 0.0, -sin(phrase.place().yaw))
	var part := _plate_for(side.dot(left))
	_worn.erase(part)
	var out := left * (1.0 if side.dot(left) >= 0.0 else -1.0)
	var place := phrase.place()
	var spot: Vector3 = place.at + out * 6.2 + Phrase.ahead(place.yaw) * (-2.6 if part in [&"PlateLeft", &"PlateRight"] else 3.6)
	var ground: Object = w.terrain
	var up: Vector3 = ground.call(&"normal", spot.x, spot.z) if ground.has_method(&"normal") else Vector3.UP
	var flat := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, float(place.yaw) + 0.5)
	# The two of the flanks hang upright: their outside is their own side, and it ends on top.
	if part == &"PlateLeft":
		flat *= Basis(Vector3.BACK, PI * 0.42)
	elif part == &"PlateRight":
		flat *= Basis(Vector3.BACK, -PI * 0.42)
	spot.y = _land(w, spot) + 0.25
	plate_fell.emit(part, Transform3D(flat, spot))
	dusty.emit(spot, 14)
	_sound("destructible_masonry", 0.9, 4.0, spot)
	phrase.lose_plate()
	var paid: float = w.hp - w.max_hp * phrase.plates / float(Phrase.PLATES)
	w.apply_posture_hit({"knot": true, "dealt": paid})
	if phrase.plates > 0:
		var _paid := w.take_damage(paid)
		return
	_end(w)


func _plate_for(side: float) -> StringName:
	for part: StringName in (FROM_LEFT if side >= 0.0 else FROM_RIGHT):
		if part in _worn:
			return part
	return &"PlateBrow"


# Nothing is wrecked. It has no glaze left, so it goes home by itself and sits there.
func _end(w: Warden) -> void:
	_over = true
	for serial: int in _signs.keys():
		_drop_sign(serial)
	for ember in _embers:
		_put_out(ember)
	_embers.clear()
	w.goal = Callable()
	w.guard_words = ""
	gave_out.emit()
	w.give_out()


# --- its blows ----------------------------------------------------------------------------------------

func _on_state(state: StringName) -> void:
	match state:
		&"warm", &"cool":
			_flue = 0.0
			_sound("heat_rise", 1.0 if state == &"warm" else 0.7, 3.0)
		&"breath":
			_flue = 0.0
			_sound("steam_whistle_rise", 0.45, 4.0)
		&"fan":
			_sound("launch_roar", 0.9, 6.0)
		&"backfire":
			_sound("evolution_fired", 0.6, 5.0)
			dusty.emit(_foot() + Vector3.UP * 5.0, 26)
		&"roll", &"cross", &"run":
			_sound("ride_rolling_metal", 0.6, 6.0)
		&"soak":
			_sound("reactor_vent_sine_plume", 0.8, 5.0)
			dusty.emit(_pool, 20)
		&"thrown":
			_sound("boil_rumble", 1.1, 6.0)
			_throw_ball()
		&"stun":
			_sound("land_thud", 0.5, 8.0)
			dusty.emit(_foot(), 40)


# The steam throws both. A ball in the pool comes down where the beast lies by then, and a very fast one beyond it.
func _throw_ball() -> void:
	var w: Warden = _w.get_ref()
	if w == null:
		return
	var at: Vector3 = _ball_at(w)
	if _flat(at - _pool) > STEAM_M or at.y > _land(w, at) + 4.0:
		return
	var way := (_middle - at).slide(Vector3.UP)
	var up := maxf(STEAM_UP, Tuning.new().f("gravity") * (float(Phrase.LONG[&"thrown"]) + 0.15) * 0.5)
	_send(w, way * Tuning.new().f("gravity") / (2.0 * up) + Vector3.UP * up, "steam")


func _on_mark(mark: Dictionary) -> void:
	var w: Warden = _w.get_ref()
	if w == null:
		return
	var from: Vector3 = mark.from
	from.y = _land(w, from)
	var node: Telegraph
	match mark.shape:
		"wedge":
			node = Telegraph.wedge(w.world_root, w.terrain, Threat.Type.INSTANT, from, mark.dir, mark.reach, rad_to_deg(mark.half), FAN_UP_M, mark.wait)
		"lane":
			node = Telegraph.lane(w.world_root, w.terrain, Threat.Type.LANE, from, mark.dir, mark.reach, float(mark.half) * 2.0, 6.0, mark.wait)
		_:
			node = Telegraph.ring(w.world_root, w.terrain, Threat.Type.INSTANT, from, mark.reach, LOW_UP_M)
	node.set(&"struck_by", w.kind)
	node.set_progress(0.0)
	_signs[mark.serial] = {"mark": mark, "node": node}
	if mark.id != "fan":
		_sound("warn_tether", 0.9 if mark.shape == "lane" else 1.2, 3.0, from)


func _step_signs(w: Warden) -> void:
	for serial: int in _signs.keys():
		var row: Dictionary = _signs[serial]
		var mark: Dictionary = row.mark
		var node: Telegraph = row.node
		if not mark.on:
			node.set_progress(1.0 - maxf(0.0, mark.left) / float(mark.wait))
			continue
		node.set_progress(1.0)
		if mark.shape == "lane":
			node.run_body(_flat(phrase.place().at - mark.from), Phrase.WHEEL_M)
		else:
			_blow(w, mark.id, serial)


# Its warning is over. A ring that is over in a moment looks once more, so that it is the same at every frame rate.
func _on_struck_time(mark: Dictionary) -> void:
	var w: Warden = _w.get_ref()
	if w == null or not _signs.has(mark.serial) or mark.shape == "lane":
		return
	var node: Telegraph = _signs[mark.serial].node
	node.set_progress(1.0)
	_blow(w, mark.id, mark.serial)


func _on_spent(mark: Dictionary) -> void:
	_drop_sign(mark.serial)


func _drop_sign(serial: int) -> void:
	if not _signs.has(serial):
		return
	var node: Telegraph = _signs[serial].node
	if is_instance_valid(node):
		node.queue_free()
	var _gone := _signs.erase(serial)


# Each blow hurts once, however long it lasts, and only in its mark. The wheel reaches past both ends of its lane, and there
# it only throws.
func _blow(w: Warden, id: String, once: int) -> void:
	var node: Telegraph = _signs[once].node
	if _hurt == once or not node.contains(_ball_at(w)) or (id == "fan" and not Phrase.burns(_signs[once].mark, _ball_at(w))):
		return
	_hurt = once
	struck[id] += 1
	if id == "fan" and _works != null:
		_of(_works, &"glow").set(&"value", 1.0)
	w.landed_attack = ATTACK_IDS[id]
	var _landed: bool = w.deal_big_hit(Vector3.ZERO)
	w.landed_attack = ""
	_sound("womp", 0.85, 2.0, _ball_at(w))


func _on_embers(places: Array[Vector3]) -> void:
	var w: Warden = _w.get_ref()
	if w == null or _works == null:
		return
	for at in places:
		var row: Dictionary = _works.call(&"on_ground", {"kind": "fire", "at": [at.x, at.z], "size": [EMBER_M, 3.0, EMBER_M], "yaw_deg": 0.0},
			func(x: float, z: float) -> float: return _land(w, Vector3(x, 0.0, z)))
		var built: Dictionary = _works.call(&"add", row)
		_embers.append({"built": built, "left": EMBER_S})
		ember_laid.emit(built, EMBER_S)


func _step_embers(delta: float) -> void:
	for i in range(_embers.size() - 1, -1, -1):
		var ember := _embers[i]
		ember.left -= delta
		if ember.left <= 0.0:
			_put_out(ember)
			_embers.remove_at(i)


func _put_out(ember: Dictionary) -> void:
	var _gone: Variant = _works.call(&"remove", ember.built)
	ember_out.emit(ember.built)


# --- the flue -------------------------------------------------------------------------------------------

func weak_points(_warden: Warden) -> Array:
	if phrase.state != &"breath" and phrase.state != &"fan":
		return []
	return [{"id": FLUE, "at": flue_at(), "radius": FLUE_M}]


func flue_at() -> Vector3:
	return Transform3D(Basis(Vector3.UP, phrase.place().yaw), _foot()) * FLUE_UP


# A shot of whatever heat, from one point to another. Shut in time the breath goes off inside.
func on_shot(weapon: String, from: Vector3, to: Vector3) -> void:
	if weak_points(null).is_empty() or not Weapons.BASE.has(weapon):
		return
	var at := flue_at()
	var near := SHOT_NEAR_M
	if weapon in GROUND_WEAPONS:
		at = at.slide(Vector3.UP)
		from = from.slide(Vector3.UP)
		to = to.slide(Vector3.UP)
		near = SHOT_UNDER_M
	if Geometry3D.get_closest_point_to_segment(at, from, to).distance_to(at) > near:
		return
	_flue += share_of(weapon)
	lid_struck.emit()
	_sound("clank", 1.5, 0.0, flue_at())
	if _flue >= 0.999 and phrase.choke():
		choked += 1
		_flue = 0.0


# What one shot is worth: a slow weapon does it in one, a fast one needs as many as it fires in that time.
static func share_of(weapon: String) -> float:
	var row: Dictionary = Weapons.BASE[weapon]
	var held: Dictionary = Weapons.HOLD_AUTO.get(weapon, {})
	var rate: float = held.get("rate", row["rate"])
	return 1.0 / maxf(1.0, floorf(rate * CHOKES_S))


# --- what others read --------------------------------------------------------------------------------------

# The marked blow that lands on the ball if it rolls on, or else the next one: where it comes from and how far its mark has
# filled. The mark at the edge of the picture points there.
func coming_blow() -> Dictionary:
	var w: Warden = _w.get_ref()
	if w == null or _over:
		return {}
	var at := _ball_at(w)
	var going := _ball_speed(w).slide(Vector3.UP)
	var mark := phrase.coming_blow(at, going)
	if mark.is_empty():
		return {}
	var place := Phrase.nearest_of(mark, at)
	place.y = _land(w, place)
	return {"at": place, "share": 1.0 - maxf(0.0, mark.left) / float(mark.wait), "id": ATTACK_IDS[mark.id]}


# Its own signs, for the recorder of the runs: what is announced just now, and whether it would fall on this ball.
func telegraphs(_warden: Warden, ball: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in _signs.values():
		var node: Telegraph = row.node
		out.append({"id": node.get_instance_id(), "covers": node.contains(ball)})
	return out


func threats() -> int:
	return _signs.size()


func marks() -> Array:
	return _signs.values().map(func(row: Dictionary) -> Node3D: return row.node)


func chunk_count() -> int:
	return Phrase.PLATES


func shows_open() -> bool:
	return not _over and not phrase.asleep() and shot_takes() == &"right"


func laid_open() -> bool:
	return shows_open()


func draws_hook() -> bool:
	return not _over and not phrase.curled()


func open_point(_warden: Warden) -> Vector3:
	return _foot() + Vector3.UP * BARREL_Y if shows_open() else Vector3.INF


func figure() -> Array:
	return [figure_node] if is_instance_valid(figure_node) else []


func plate_reading(_warden: Warden) -> Dictionary:
	return {"mount": "yard", "job": "", "stuck": _idle > STUCK_S}


# The feet and the knocks of its body are heard where they are seen.
func knocks(which: int) -> void:
	_sound("clank", 0.62 if which == 1 else 0.50, 5.0)


func on_exit(_warden: Warden) -> void:
	for serial: int in _signs.keys():
		_drop_sign(serial)
	if is_instance_valid(_works):
		for ember in _embers:
			_put_out(ember)
	_embers.clear()


func _sound(sound: String, pitch: float, db := 0.0, at := Vector3.INF) -> void:
	var w: Warden = _w.get_ref()
	if w == null:
		return
	var audio := _of(_of(_root(w), &"presentation"), &"audio")
	if audio != null:
		var _played: Variant = audio.call(&"play_at", "slammed", at if at.is_finite() else w.global_position, db, pitch, "SFX", sound)
