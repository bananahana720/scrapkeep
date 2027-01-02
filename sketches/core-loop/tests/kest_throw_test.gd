extends "res://tests/throw_finds_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# slow: every throw flies out for real, at 60 and at 120 steps a second, as a machine and as a wreck
# guards: src/combat/machine_throw.gd _burst_all _bursts _around
# guards: src/combat/combat.gd _burst_thrown
# guards: src/presentation/throw_mark.gd _process

# Kest throws a rammed machine as Sable does, and the next press of the gun bursts it in the air. What stands beside its way
# feels it: two machines off the beat, up to six on it. That press fires no shot, the one after it does.
# The ball keeps its speed, and without a second press nothing bursts. Two machines of one throw both burst,
# and nobody feels both. What rings meanwhile is the next throw: the burst spares it, and the mark goes to it only after that.
# PLANT --plant-no-burst -> [a press in the air hits those beside its way]: every pilot throws as Sable does
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const ClassDef := preload("res://src/core/class_def.gd")
const ThrowMark := preload("res://src/presentation/throw_mark.gd")
const KEST := "demolitions_caster"
const NEVER := -1.0
const OFF := BEAT_S * 0.5
# Where it is when the second press comes, from where it rang.
const BURST_AT_M := 8.0
const PLACES := {
	# On both sides of the way, none on it or near the line of sight. Seven, one more than a burst may take.
	"beside": [Vector2(8.0, 5.0), Vector2(8.0, -5.0), Vector2(10.5, 5.0), Vector2(10.5, -5.0), Vector2(12.0, 5.0), Vector2(12.0, -5.0), Vector2(6.0, 5.2)],
	"ahead": [Vector2(13.0, 0.0), Vector2(13.0, 4.5)],
	"none": [],
}

var _bursts: Array[bool] = []
# The tone of the ring that the last burst left, by whether it was on the beat.
var _tones := {}
var _shots := 0


func _suite() -> String:
	return "kest_throw_test"


func _all() -> void:
	var def: Resource = ClassDef.by_id(KEST)
	_t.check("Kest's row says bursts", def.throws == "bursts", def.throws)
	_game.run.class_def = def
	_game.player.fit_class(def)
	_game.player.tree.reset(KEST)
	_listen()
	# The tools torn off the last wrecks would strike those that stand there as well.
	TornTools.on = false
	_game.events.sticky_detonated.connect(_note_burst)
	_game.events.shot_fired.connect(func(_w: String, _from: Vector3, _to: Vector3) -> void: _shots += 1)
	for hz: int in _rates():
		Engine.physics_ticks_per_second = hz
		for weak: bool in [true, false]:
			await _plays(hz, weak, "%d Hz, %s: " % [hz, "a wreck" if weak else "a machine"])
	# What flies and what rings are told apart the same way at every rate.
	Engine.physics_ticks_per_second = 60
	await _rings_meanwhile(60)
	var two := await _into(60, false, "bursts", "beside", 0.0, BURST_AT_M, true)
	_t.check("two that burst on one press strike each beside them once", two.bursts == [true, true] and two.strikes.max() == 1, str(two))
	_game.combat.machine_throw.style = Callable()
	MusicBeat.heard = Callable()


func _note_burst(_at: Vector3, on_beat: bool) -> void:
	_bursts.append(on_beat)
	var marks: Array = _game.combat.effects.marks()
	var rings := marks.filter(func(mark: Dictionary) -> bool: return mark.has("radius") and not mark.has("kind"))
	if not rings.is_empty():
		_tones[on_beat] = (rings.back() as Dictionary)["color"]


func _plays(hz: int, weak: bool, label: String) -> void:
	var plain := await _into(hz, weak, "", "beside", 0.0)
	_t.check(label + "Sable's throw hits none beside its way, press or not", plain.threw == [true] and plain.hit.is_empty(), str(plain))
	var beat := await _into(hz, weak, "bursts", "beside", 0.0)
	_t.check(label + "a press in the air hits those beside its way", beat.threw == [true] and beat.bursts == [true] and beat.hit.size() > 2, str(beat))
	if T.plant_active("--plant-no-burst"):
		return
	_t.check(label + "on the beat six at most", beat.hit.size() <= 6, str(beat.hit))
	_t.check(label + "the burst one is over", not beat.flies, str(beat))
	_t.check(label + "that press fires no shot", beat.shots == 0, str(beat))
	_t.check(label + "the press after it does, and bursts nothing", beat.shots_after == 1 and beat.threw.size() == 1, str(beat))
	var off := await _into(hz, weak, "bursts", "beside", OFF)
	_t.check(label + "off the beat it hits one or two", off.bursts == [false] and off.hit.size() in [1, 2] and off.shots == 0, str(off))
	_t.check(label + "its ring tells a burst on the beat from one off it", _tones.size() == 2 and _tones[true] != _tones[false], str(_tones))
	var alone := await _into(hz, weak, "bursts", "ahead", NEVER)
	var same := await _into(hz, weak, "", "ahead", NEVER)
	_t.check(label + "without a second press it flies as Sable's", alone.bursts.is_empty() and 0 in alone.hit and alone.hit == same.hit, "%s and %s" % [alone, same])
	# Close to the ball, where a blast of Kest's would lift it.
	var near := await _into(hz, weak, "bursts", "none", 0.0, 0.5)
	var rolls := await _into(hz, weak, "bursts", "none", NEVER, 0.5)
	_t.check(label + "the ball keeps its speed", near.bursts == [true] and absf(near.mps - rolls.mps) < 0.3, "%.2f and %.2f m/s" % [near.mps, rolls.mps])
	var two := await _into(hz, weak, "bursts", "none", 0.0, BURST_AT_M, true)
	_t.check(label + "two of one throw both burst", two.threw == [true, true] and two.bursts == [true, true] and not two.flies, str(two))


# Whether something that was thrown still flies.
func _flies() -> bool:
	var throws: RefCounted = _game.combat.machine_throw
	return throws.flying(0) != null or throws.sent.any(func(hulk: Dictionary) -> bool: return hulk.has("thrown"))


# One throw on the beat, and a second press `since` a beat once it has flown `far`. Which of PLACES it hits, and what else came of it.
func _into(hz: int, weak: bool, style: String, stand: String, since: float, far := BURST_AT_M, two := false) -> Dictionary:
	var throws: RefCounted = _game.combat.machine_throw
	throws.style = func() -> String: return "" if T.plant_active("--plant-no-burst") else style
	_hold([])
	# The last shot of the play before would go off in this one.
	_game.combat.sticky.clear()
	_since_beat = 0.0
	var from := await _rings_at(hz, weak)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
	if two:
		var other := _still(from + Vector3(1.8, 0.0, 0.0))
		other.max_hp = 5.0 if weak else 1000.0
		other.hp = other.max_hp
		other.set_physics_process(true)
		throws.rammed(other)
		if weak:
			_game.combat.strike(other, "slam", 500.0)
	var ids: Array[int] = []
	for place: Vector2 in PLACES[stand]:
		var stands := _still(from + way * place.x + way.cross(Vector3.UP) * place.y)
		stands.max_hp = 1000.0
		stands.hp = 1000.0
		ids.append(stands.get_instance_id())
	_bursts.clear()
	await _press((from + way * 18.0 - _game.player.ball_position()).slide(Vector3.UP))
	var out := {"flies": false, "mps": 0.0, "shots": 0, "shots_after": 0, "hit": [], "strikes": []}
	var pressed := -1
	var before := 0
	for i in 2 * hz:
		await physics_frame
		if pressed < 0:
			var at := from
			for hulk: Dictionary in throws.sent:
				at = hulk["at"]
			if throws.flying(0) != null:
				at = throws.flying(0).at()
			if at.distance_to(from) >= far:
				pressed = i
				# What it flew into on its way is no strike of the burst.
				before = _hit.size()
				_shots = 0
				if since != NEVER:
					_since_beat = since
					_source.press = {"fire_pressed": true}
		elif i == pressed + 3:
			out.flies = _flies()
			out.strikes = ids.map(func(id: int) -> int: return _hit.slice(before).count(id))
			out.mps = _game.player.state.velocity.slide(Vector3.UP).length()
			if stand == "none":
				break
		elif i == pressed + int(0.2 * hz):
			# It is past them all by now.
			out.hit = _struck_of(ids)
			out.shots = _shots
			if since != 0.0 or style == "":
				break
		elif i == pressed + int(0.6 * hz):
			out.shots = _shots
			if since != NEVER:
				_source.press = {"fire_pressed": true}
		elif i == pressed + int(0.9 * hz):
			out.shots_after = _shots - out.shots
			break
	out.threw = _threw.duplicate()
	out.bursts = _bursts.duplicate()
	return out


func _struck_of(ids: Array[int]) -> Array:
	return range(ids.size()).filter(func(n: int) -> bool: return ids[n] in _hit)


# While one flies, the ball rams another one. Both it and one that only stands there are in reach of the burst.
func _rings_meanwhile(hz: int) -> void:
	var throws: RefCounted = _game.combat.machine_throw
	throws.style = func() -> String: return "bursts"
	_hold([])
	_game.combat.sticky.clear()
	_since_beat = 0.0
	var mark := ThrowMark.new()
	_game.ctx.root.add_child(mark)
	mark.setup(throws, 0)
	# It is asked by hand, right when it matters.
	mark.set_process(false)
	var from := await _rings_at(hz, false)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
	await _press(way)
	for i in hz:
		await physics_frame
		if throws.flying(0) != null and throws.flying(0).at().distance_to(from) >= 2.0:
			break
	var flies: RefCounted = throws.flying(0)
	if flies == null:
		_t.check("one flies while another one rings", false, str(_threw))
		mark.free()
		return
	var ball: Vector3 = _game.player.ball_position()
	var rams := _still(ball + (flies.at() - ball).slide(Vector3.UP).normalized() * 3.0)
	var stands := _still(flies.at() + way.cross(Vector3.UP) * 5.0)
	for one: Node3D in [rams, stands]:
		one.max_hp = 1000.0
		one.hp = 1000.0
	throws.rammed(rams)
	mark._process(0.0)
	var rings: bool = throws.ringing != null and throws.ringing.enemy == rams
	_t.check("the mark stays at what flies while another one rings", rings and mark.visible and mark.global_position.distance_to(flies.at()) < 0.1,
		"rings %s, %.1f m off" % [rings, mark.global_position.distance_to(flies.at())])
	_bursts.clear()
	_hit.clear()
	var near: float = rams.global_position.distance_to(flies.at())
	_source.press = {"fire_pressed": true}
	for i in 5:
		await physics_frame
		if not _bursts.is_empty():
			break
	_t.check("the burst strikes what stands there and not what rings", near < 6.0 and _bursts == [true] and stands.get_instance_id() in _hit and not rams.get_instance_id() in _hit,
		"%.1f m off, bursts %s, stands %s, rings %s" % [near, _bursts, stands.get_instance_id() in _hit, rams.get_instance_id() in _hit])
	mark._process(0.0)
	_t.check("after the burst the mark is at what rings", mark.visible and throws.flying(0) == null and mark.global_position.distance_to(rams.global_position) < 0.1,
		"%.1f m off" % mark.global_position.distance_to(rams.global_position))
	mark.free()
