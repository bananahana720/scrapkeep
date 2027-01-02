extends "res://tests/throw_finds_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# guards: src/combat/throw_beacon.gd plant clear step _note _lead _round
# guards: src/combat/machine_throw.gd taps sends_on comes_back _live_comes_back _flies_on
# guards: src/combat/combat.gd _start_attempt _wire_throw

# Tally throws a rammed machine as Sable does, but on the beat it plants a beacon where it first strikes, or where it has run
# out, and flies on. The beacon draws the machines round it together, but not the ones that the player carries. A ball that
# rolls over it is faster along its own way, and those close to it ring for the next throw. Nobody there: after 4 s it is gone.
# PLANT --plant-no-beacon -> [a wreck: on the beat a beacon stands at the first one struck]: every pilot throws as Sable does
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const ClassDef := preload("res://src/core/class_def.gd")
const TALLY := "tally"
const OFF := BEAT_S * 0.5
# Two in a row on the way of the throw.
const ROW: Array[float] = [7.0, 12.0]
# A throw that hits nothing has run out after 1.1 s.
const OVER_S := 1.3
const ROLL_MPS := 18.0
const PUSH_MPS := 9.0
const LASTS_S := 4.0
const AHEAD_M := 14.0
# The ball crosses it beside its middle, where a pull to the middle would turn it.
const ASIDE_M := 2.0
# No machine walks as fast, and the beacon leads at 16 m/s.
const LED_MPS := 12.0

var _planted: Array[Vector3] = []
# Where what was thrown was, and the first of the row, when the beacon was planted.
var _thrown_there := Vector3.INF
var _struck_there := Vector3.INF
var _watched := 0
var _own_style := Callable()


func _suite() -> String:
	return "tally_throw_test"


func _all() -> void:
	var def: Resource = ClassDef.by_id(TALLY)
	_t.check("Tally's row says plants", def.throws == "plants", def.throws)
	_game.run.class_def = def
	_game.player.fit_class(def)
	_game.player.tree.reset(TALLY)
	_listen()
	# The tools torn off the last wrecks would strike those that stand there as well.
	TornTools.on = false
	var throws: RefCounted = _game.combat.machine_throw
	_own_style = throws.style
	var plants: Callable = throws.plant
	throws.plant = func(at: Vector3) -> void:
		_planted.append(at)
		_thrown_there = _thrown_at()
		_struck_there = instance_from_id(_watched).global_position if is_instance_id_valid(_watched) else Vector3.INF
		plants.call(at)
	Engine.physics_ticks_per_second = 60
	for weak: bool in [true, false]:
		await _plays(60, weak, "a wreck: " if weak else "a machine: ")
	if not T.plant_active("--plant-no-beacon"):
		Engine.physics_ticks_per_second = 120
		_is_at_the_first("120 Hz, a machine: on the beat a beacon stands at the first one struck", await _throws(120, false, true, 0.0, ROW))
		Engine.physics_ticks_per_second = 60
		await _breaks_in_the_air(60)
		await _pulls(60)
		await _crowds(60)
		await _high_up(60)
		_over_an_abyss()
		await _spares(60)
		await _rolls_over(60)
		await _rings(60)
		await _too_soon(60)
		await _runs_out(60)
		await _restarts()
	throws.plant = plants
	throws.style = Callable()
	MusicBeat.heard = Callable()


func _plays(hz: int, weak: bool, label: String) -> void:
	var beat := await _throws(hz, weak, true, 0.0, ROW)
	_is_at_the_first(label + "on the beat a beacon stands at the first one struck", beat)
	if T.plant_active("--plant-no-beacon"):
		return
	_t.check(label + "the thrown one flies on and hits the second", beat.hit == [0, 1], str(beat))
	var empty := await _throws(hz, weak, true, 0.0, [])
	_t.check(label + "with no hit it stands where the throw ran out", empty.threw == [true] and empty.planted == 1 and empty.stands and empty.off_thrown < 1.0 and empty.far > 10.0, str(empty))
	var off := await _throws(hz, weak, true, OFF, ROW)
	_t.check(label + "off the beat there is none", off.threw == [false] and off.hit == [0] and off.planted == 0 and not off.stands, str(off))
	var plain := await _throws(hz, weak, false, 0.0, ROW)
	_t.check(label + "nor with Sable's throw on the beat", plain.threw == [true] and 0 in plain.hit and plain.planted == 0 and not plain.stands, str(plain))


func _is_at_the_first(what: String, out: Dictionary) -> void:
	_t.check(what, out.threw == [true] and out.planted == 1 and out.stands and out.off_struck < 0.5 and out.off_ground < 0.3, str(out))


func _set_style(plants: bool) -> void:
	_game.combat.machine_throw.style = _own_style if plants and not T.plant_active("--plant-no-beacon") else func() -> String: return ""


func _beacon() -> RefCounted:
	return _game.combat.throw_beacon


func _thrown_at() -> Vector3:
	for hulk: Dictionary in _game.combat.machine_throw.sent:
		if int(hulk["of"]) == _first:
			return hulk["at"]
	return instance_from_id(_first).global_position if is_instance_id_valid(_first) else Vector3.INF


func _flat(from: Vector3, to: Vector3) -> float:
	return (to - from).slide(Vector3.UP).length()


func _sturdy_at(at: Vector3) -> Node3D:
	var stands := _still(at)
	stands.max_hp = 1000.0
	stands.hp = 1000.0
	return stands


# One throw at a row of machines, or at none. Where the beacon is, and what else came of it.
func _throws(hz: int, weak: bool, plants: bool, since: float, row: Array) -> Dictionary:
	_set_style(plants)
	_hold([])
	_since_beat = since
	_beacon().clear()
	var from := await _rings_at(hz, weak)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
	var ids: Array[int] = []
	for far: float in row:
		ids.append(_sturdy_at(from + way * far).get_instance_id())
	_watched = ids[0] if not ids.is_empty() else 0
	_planted.clear()
	await _press((from + way * 18.0 - _game.player.ball_position()).slide(Vector3.UP))
	for i in int(OVER_S * hz):
		await physics_frame
	var at: Vector3 = _beacon().place()
	return {"threw": _threw.duplicate(), "planted": _planted.size(), "stands": _beacon().stands(), "far": _flat(from, at),
		"hit": range(ids.size()).filter(func(n: int) -> bool: return ids[n] in _hit),
		"off_struck": _flat(at, _struck_there), "off_thrown": _flat(at, _thrown_there), "off_ground": absf(at.y - _game.ctx.terrain.height(at.x, at.z))}


# One that lives and is broken by a blow while it flies: its wreck plants the beacon.
func _breaks_in_the_air(hz: int) -> void:
	_set_style(true)
	_since_beat = 0.0
	_beacon().clear()
	var from := await _rings_at(hz, false)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
	var id := _sturdy_at(from + way * ROW[1]).get_instance_id()
	_watched = id
	_planted.clear()
	await _press((from + way * 18.0 - _game.player.ball_position()).slide(Vector3.UP))
	for i in int(0.15 * hz):
		await physics_frame
	var flew := _threw == [true] and _planted.is_empty()
	instance_from_id(_first).take_damage(1000000.0)
	for i in int(OVER_S * hz):
		await physics_frame
	_t.check("one broken in the air plants it where its wreck strikes", flew and _planted.size() == 1 and id in _hit and _flat(_planted[0], _struck_there) < 0.5,
		"flew %s, planted %s, struck at %s" % [flew, _planted, _struck_there])


# An empty field with the ball out of the way. Returns where a beacon is to stand.
func _field() -> Vector3:
	_set_style(true)
	_hold([])
	_since_beat = 0.0
	_source.hold = {}
	_game.combat.machine_throw.clear()
	_beacon().clear()
	_clear_away()
	var spot := _spot("open")
	_game.player.reset_to(spot)
	_planted.clear()
	_threw.clear()
	_hit.clear()
	return spot + Vector3.BACK * AHEAD_M


func _plant(at: Vector3) -> void:
	_game.combat.machine_throw.plant.call(at)


# The ball rolls past the beacon's middle from `before` metres away.
func _roll(at: Vector3, before: float, mps := ROLL_MPS, up := 0.0) -> void:
	_game.player.reset_to(Vector3(at.x + ASIDE_M, _spot("open").y + up, at.z - before), Vector3.BACK * mps)


# How fast it goes toward the place. One that is led from far off is faster than any machine walks.
func _toward(at: Vector3, enemy: Node3D) -> float:
	return enemy.velocity.dot((at - enemy.global_position).slide(Vector3.UP).normalized())


func _pulls(hz: int) -> void:
	var at := _field()
	# Round it, each on its own side, so that none pushes another. The second is light and the third heavy.
	var near: Array[Node3D] = []
	var outward: Array[Vector3] = []
	for place: Vector2 in [Vector2(5.0, 0.0), Vector2(-10.0, 0.0), Vector2(10.0, 11.0)]:
		near.append(_sturdy_at(at + Vector3(place.x, 0.0, place.y)))
		outward.append(Vector3(place.x, 0.0, place.y).normalized())
	near[1].weight = 0.4
	near[2].weight = 3.0
	var beyond := _sturdy_at(at + Vector3(-12.0, 0.0, 12.0))
	for enemy: Node3D in near + [beyond]:
		enemy.set_physics_process(true)
	for i in 2:
		await physics_frame
	var was := _flat(at, beyond.global_position)
	_plant(at)
	# How near each came, counted from the side that it came from: less than 0 is past it.
	var least: Array = near.map(func(_enemy: Node3D) -> float: return INF)
	var led := 0.0
	var beyond_led := 0.0
	for i in int(1.8 * hz):
		await physics_frame
		for n in near.size():
			least[n] = minf(least[n], (near[n].global_position - at).dot(outward[n]))
		led = maxf(led, _toward(at, near[2]))
		# Later it may have walked into reach by itself.
		if i < int(0.15 * hz):
			beyond_led = maxf(beyond_led, _toward(at, beyond))
	var ends := near.map(func(enemy: Node3D) -> float: return _flat(at, enemy.global_position))
	_t.check("it draws those within 16 m to about 2 m from it", ends[0] < 3.5 and least[0] > 0.8 and led > LED_MPS, "%s m off, %s at least, %.1f m/s" % [ends, least, led])
	_t.check("a light one and a heavy one arrive too, and do not fly past", ends[1] < 3.5 and ends[2] < 3.5 and least[1] > 0.8 and least[2] > 0.8, "%s m off, %s at least" % [ends, least])
	_t.check("but none from farther off", was > 16.0 and beyond_led < LED_MPS, "%.1f m off, %.1f m/s" % [was, beyond_led])


# Many at once run into one another, and that hurts nobody.
func _crowds(hz: int) -> void:
	var at := _field()
	var crowd: Array[Node3D] = []
	for n in 12:
		# The ball stands on the side that is left free.
		var out := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(-132.0 + 24.0 * n))
		crowd.append(_sturdy_at(at + out * (7.0 if n % 2 == 0 else 12.0)))
		crowd[n].set_physics_process(true)
	for i in 2:
		await physics_frame
	_hit.clear()
	_plant(at)
	for i in int(1.5 * hz):
		await physics_frame
	var hurt := crowd.filter(func(enemy: Node3D) -> bool: return not is_instance_valid(enemy) or enemy.hp < 1000.0).size()
	var came := crowd.filter(func(enemy: Node3D) -> bool: return is_instance_valid(enemy) and _flat(at, enemy.global_position) < 6.0).size()
	_t.check("twelve that it draws together do not hurt one another", hurt == 0 and _hit.is_empty() and came == 12, "%d hurt, %d pinned, %d came" % [hurt, _hit.size(), came])


# One on another floor, 15 m over it.
func _high_up(hz: int) -> void:
	var at := _field()
	var above := _sturdy_at(at + Vector3(-7.0, 0.0, 0.0))
	var up := above.global_position + Vector3.UP * 15.0
	above.global_position = up
	above.set_physics_process(true)
	_plant(at)
	var led := 0.0
	for i in int(0.4 * hz):
		await physics_frame
		led = maxf(led, _toward(at, above))
	# It fell meanwhile.
	above.set_physics_process(false)
	above.global_position = up
	_roll(at, 7.0)
	for i in hz:
		await physics_frame
		if not _beacon().stands():
			break
	_t.check("one 15 m above is not led", led < LED_MPS, "%.1f m/s" % led)
	_t.check("nor does it ring", not _beacon().stands() and _carried().is_empty(), "stands %s, %s ring" % [_beacon().stands(), _carried()])


# Below the ground there is no floor to stand on.
func _over_an_abyss() -> void:
	var at := _field()
	_plant(at + Vector3.DOWN * 300.0)
	var hangs: bool = _beacon().stands()
	_plant(at)
	_t.check("over an abyss there is none", not hangs and _beacon().stands(), "hangs %s" % hangs)


func _spares(hz: int) -> void:
	_set_style(true)
	_since_beat = 0.0
	_beacon().clear()
	var from := await _rings_at(hz, false)
	var carried: Node3D = instance_from_id(_first)
	# Beside the ball's way, so what is led leaves it.
	var at := from + Vector3(10.0, 0.0, 8.0)
	var other := _sturdy_at(at + Vector3(10.0, 0.0, 0.0))
	other.set_physics_process(true)
	_plant(at)
	var aside := 0.0
	var led := 0.0
	for i in int(0.5 * hz):
		await physics_frame
		aside = maxf(aside, absf(carried.global_position.x - _game.player.ball_position().x))
		led = maxf(led, _toward(at, other))
	var rings: bool = _game.combat.machine_throw.carries(_first)
	_t.check("it spares what the player carries", rings and aside < 1.0 and led > LED_MPS, "rings %s, %.1f m aside, another is led at %.1f m/s" % [rings, aside, led])


# The ball's way past the place, with a beacon there or none: the speed before and after, the slowest, and how far it turned.
func _passes_by(hz: int, plants: bool, up := 0.0) -> Dictionary:
	var at := _field()
	if plants:
		_plant(at)
	for i in int(0.5 * hz):
		await physics_frame
	var stood: bool = _beacon().stands()
	_roll(at, 9.0, ROLL_MPS, up)
	await physics_frame
	var out := {"stood": stood, "before": _game.player.planar_velocity().length(), "slowest": INF, "turned": 0.0, "taken_at": INF}
	for i in int(0.6 * hz):
		await physics_frame
		var going: Vector3 = _game.player.planar_velocity()
		out.slowest = minf(out.slowest, going.length())
		out.turned = maxf(out.turned, rad_to_deg(going.angle_to(Vector3.BACK)))
		if stood and out.taken_at == INF and not _beacon().stands():
			out.taken_at = _flat(at, _game.player.ball_position())
	out.after = _game.player.planar_velocity().length()
	out.stands = _beacon().stands()
	return out


func _rolls_over(hz: int) -> void:
	var plain := await _passes_by(hz, false)
	var over := await _passes_by(hz, true)
	_t.check("the ball over it is faster", over.stood and over.after - plain.after > PUSH_MPS * 0.7 and over.after - plain.after < PUSH_MPS * 1.2, "%s and %s" % [over, plain])
	_t.check("along its own way, and never slower", over.turned < plain.turned + 1.0 and over.slowest > plain.slowest - 0.3, "%s and %s" % [over, plain])
	_t.check("it is taken 4.5 m from it, and gone", not over.stands and over.taken_at < 4.7 and over.taken_at > 3.7, str(over))
	var high := await _passes_by(hz, true, 12.0)
	_t.check("a ball high over it does not take it", high.stood and high.stands, str(high))


# Who rings once the ball was there, and what the next press throws.
func _rings(hz: int) -> void:
	var throws: RefCounted = _game.combat.machine_throw
	var at := _field()
	var ids: Array[int] = []
	# They hold still, so each stays as far from it as it is put. The fourth is near enough, but one too many.
	for place: Vector2 in [Vector2(-5.0, 0.0), Vector2(7.0, 1.0), Vector2(-5.5, 3.0), Vector2(-7.5, 0.0)]:
		ids.append(_sturdy_at(at + Vector3(place.x, 0.0, place.y)).get_instance_id())
	await _takes(hz, at)
	var carried := _carried()
	carried.sort()
	var nearest := ids.slice(0, 3)
	nearest.sort()
	_t.check("the three nearest within 8 m ring", carried == nearest, "%s of %s" % [carried, ids])
	_t.check("and no more than three", not throws.carries(ids[3]) and throws.carried(3) == null, str(carried))
	_planted.clear()
	await _press(Vector3.BACK)
	for i in int(OVER_S * hz):
		await physics_frame
	_t.check("the next press throws them all", _threw == [true, true, true], str(_threw))
	_t.check("and three thrown at once plant one beacon", _planted.size() == 1, str(_planted))
	at = _field()
	var close := _sturdy_at(at + Vector3(-7.4, 0.0, 0.0)).get_instance_id()
	var _far := _sturdy_at(at + Vector3(8.6, 0.0, 0.0))
	await _takes(hz, at)
	_t.check("one farther than 8 m off does not ring", _carried() == [close], "%s, not %d" % [_carried(), close])


func _takes(hz: int, at: Vector3) -> void:
	_plant(at)
	for i in int(0.4 * hz):
		await physics_frame
	_roll(at, 7.0)
	for i in hz:
		await physics_frame
		if not _beacon().stands():
			break


func _carried() -> Array:
	var throws: RefCounted = _game.combat.machine_throw
	return range(3).map(func(n: int) -> int: return throws.carried(n).id if throws.carried(n) != null else 0).filter(func(id: int) -> bool: return id != 0)


# A ball right behind the throw does not take it, and one that stands on it neither.
func _too_soon(hz: int) -> void:
	var at := _field()
	_roll(at, 0.0, 26.0)
	await physics_frame
	_plant(at)
	for i in int(0.5 * hz):
		await physics_frame
	_t.check("a ball that is past it within 0.3 s does not take it", _beacon().stands() and _flat(at, _game.player.ball_position()) > 6.0)
	at = _field()
	_plant(at)
	for i in int(0.6 * hz):
		# The ground slopes, and it would roll off.
		_roll(at, 0.0, 0.0)
		await physics_frame
	_t.check("nor does one that stands on it", _beacon().stands() and _flat(at, _game.player.ball_position()) < 3.0,
		"stands %s, %.1f m off, %.1f m/s" % [_beacon().stands(), _flat(at, _game.player.ball_position()), _game.player.planar_velocity().length()])


func _runs_out(hz: int) -> void:
	var at := _field()
	var near := _sturdy_at(at + Vector3(-10.0, 0.0, 0.0))
	_plant(at)
	var stood := 0
	for i in int((LASTS_S + 0.5) * hz):
		await physics_frame
		stood += int(_beacon().stands())
	_t.check("not taken it is gone after 4 s", absf(float(stood) / hz - LASTS_S) < 0.1, "%.2f s" % (float(stood) / hz))
	_roll(at, 7.0)
	await physics_frame
	var fastest := 0.0
	# It stood still all the while, so the last pull is still in it.
	near.clear_field_velocity()
	near.set_physics_process(true)
	var led := 0.0
	for i in int(0.6 * hz):
		await physics_frame
		fastest = maxf(fastest, _game.player.planar_velocity().length())
		led = maxf(led, _toward(at, near))
	_t.check("and gives nothing after", fastest < ROLL_MPS + 1.0 and _carried().is_empty() and led < LED_MPS,
		"%.1f m/s, %s ring, led at %.1f m/s" % [fastest, _carried(), led])


# A fight that starts anew. Only combat is told, or the whole park would go on to its next stage.
func _restarts() -> void:
	var at := _field()
	_plant(at)
	await physics_frame
	var stood: bool = _beacon().stands()
	var told := 0
	for link: Dictionary in _game.events.stage_content_cleared.get_connections():
		if link.callable.get_object() == _game.combat:
			told += 1
			link.callable.call("test")
	_t.check("a new attempt leaves no beacon", stood and told == 1 and not _beacon().stands(), "stood %s, told %d" % [stood, told])
