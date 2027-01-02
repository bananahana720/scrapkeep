extends SceneTree
# Every big warning of his reads the same way. The empty edge slides after the ball, stops dead, and
# only then fills, full in the step the blow lands. A crate comes down where a ball that keeps its line
# will be, and from the stop a rolling ball still gets out of the middle.
# PLANT --plant-late-aim -> [90 Hz a crate comes down on a ball that keeps its line]
# PLANT --plant-creeping-edge -> [90 Hz the edge slides empty, stops dead and fills to the landing]
# PLANT --plant-snap-lane -> [90 Hz a ball in the middle still gets out, and a fast one still sees it]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const BigBlow := preload("res://src/boss/big_blow.gd")
const Toss := preload("res://src/boss/crate_toss.gd")
const Roster := preload("res://src/combat/roster.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const CRUISE := 14.0
const FAST := 24.0
const FAST_SEES := 0.9
# Lines across the floor that stay on it: start angle, start radius, heading off the inward radius.
# Shorter than the pause between two crates, so that they fall early and late along the line.
const LINE_S := 3.4
const LINES := [[0.4, 38.0, 0.5], [1.9, 36.0, -0.6], [3.3, 38.0, 0.7], [4.4, 34.0, -0.8], [5.5, 38.0, 0.55]]

var _t := T.new("brindle_aim_test")
var _game
var _boss
var _marks := {}
var _line := 0
var _unsigned := {}


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	for hz in [60, 90, 120]:
		_marks = {}
		for next in [1, 2, 3]:
			await _phase(next, hz)
		_judge(hz)
	_t.check("every mark of the fight says that a boss strikes it", not _marks.is_empty() and _unsigned.is_empty(), str(_unsigned))
	_plain()
	_game.free()
	quit(_t.verdict())


func _phase(next: int, hz: int) -> void:
	_boss.exit_arena()
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	await physics_frame
	await physics_frame
	if next > 1:
		_boss.jump_to_phase(next)
	var dt := 1.0 / hz
	# In the furnace phase most lines run over iron, where no crate is meant to fall. So that phase takes longer.
	for line in LINES + LINES + (LINES + LINES if next == 2 else []):
		_line += 1
		var at: Vector3 = _boss.arena.point_at(line[0], line[1], 1.05)
		var way: Vector3 = (_boss.arena.global_position - at).slide(Vector3.UP).normalized().rotated(Vector3.UP, line[2])
		for i in roundi(LINE_S * hz):
			at += way * CRUISE * dt
			at.y = _boss.arena.ground(at) + 1.05
			Harness.put_ball(_game, at)
			_game.player.state.velocity = way * CRUISE
			_game.run.heal(1000.0)
			if T.plant_active("--plant-late-aim"):
				for h in _boss.active_hazards():
					h.aim_seconds = 0.0
			_boss.advance(dt)
			for h in _boss.active_hazards():
				_follow(h, at, dt)


func _follow(h, ball: Vector3, dt: float) -> void:
	if not Roster.is_warden_or_boss(h.struck_by):
		_unsigned[h.attack_id] = h.struck_by
	# A mark his deck has shown beforehand needs no second search.
	if h.cued or (h.attack_id == "slag_ring_a" and h.aim_seconds == 0.0):
		return
	var id: int = h.get_instance_id()
	if not _marks.has(id):
		_marks[id] = {"kind": h.attack_id, "began": ball, "slid": 0.0, "crept": 0.0, "early": 0.0, "full": -1.0, "caught": false,
			"left": h.warn_seconds - h.aim_seconds, "room": 0.0, "last": _shape(h), "aimed": h.aim_seconds - BigBlow.longer(h.big), "line": _line}
	var m: Dictionary = _marks[id]
	if h.is_live():
		if m.full < 0.0:
			m.full = h.fill_fraction()
			m.caught = h.contains(ball)
			# The ball has been set down on another line since the throw.
			m.broken = m.line != _line or _on_iron(ball)
		return
	if T.plant_active("--plant-creeping-edge"):
		h.centre += Vector3.RIGHT * 0.02
	if T.plant_active("--plant-snap-lane"):
		m.left = 0.3
	var now := _shape(h)
	var moved := _apart(m.last, now)
	# The shape of the last aiming step is the one he keeps.
	if h.age > h.aim_seconds + dt * 1.5:
		m.crept = maxf(m.crept, moved)
	else:
		m.slid += moved
		if h.age < h.aim_seconds:
			m.early = maxf(m.early, h.fill_fraction())
	m.last = now
	m.room = _way_out(h)


# No crate is thrown where the iron burns, so a ball that rolls there is not aimed at.
func _on_iron(ball: Vector3) -> bool:
	var r: float = _boss.arena.radius_of(ball)
	for o in _boss.active_hazards() + [_boss.reprise_preview()]:
		if o != null and "slag" in o.attack_id and not o.aiming() and r + Toss.RADIUS > o.r_in and r - Toss.RADIUS < o.r_out:
			return true
	return false


static func _shape(h) -> Array:
	return [h.centre, h.heading * h.length, h.length, h.half_width, h.r_in, h.r_out, h.a_from * h.r_out, h.a_to * h.r_out]


static func _apart(a: Array, b: Array) -> float:
	var far := 0.0
	for i in a.size():
		far = maxf(far, (a[i] - b[i]).length() if a[i] is Vector3 else absf(a[i] - b[i]))
	return far


# Metres from the middle of the mark to clear ground, with the whole ball out of it.
static func _way_out(h) -> float:
	var half: float = h.half_width if h.shape == Hazard.Shape.LANE else (h.r_out if h.r_in <= 0.05 else (h.r_out - h.r_in) * 0.5)
	return half + Tuning.RADIUS


func _judge(hz: int) -> void:
	var kinds := {}
	var bad := []
	var tight := []
	var crates := 0
	var caught := 0
	for m in _marks.values():
		if m.full < 0.0:
			continue
		var kind: String = m.kind
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		if m.slid < 0.2 or m.crept > 0.001 or m.early > 0.0 or m.full < 1.0 or m.aimed > Hazard.AIM_MAX:
			bad.append([kind, snappedf(m.slid, 0.01), snappedf(m.crept, 0.001), m.early, m.full])
		if m.room / CRUISE > m.left or m.left < FAST_SEES - 0.001:
			tight.append([kind, snappedf(m.room, 0.1), snappedf(m.left, 0.01)])
		if kind == "crate" and not m.broken:
			crates += 1
			caught += 1 if m.caught else 0
	_t.check("%d Hz the edge slides empty, stops dead and fills to the landing" % hz, kinds.size() >= 5 and bad.is_empty(),
		"%s, wrong %s" % [kinds, bad.slice(0, 4)])
	_t.check("%d Hz a ball in the middle still gets out, and a fast one still sees it" % hz, tight.is_empty(), "%s" % [tight.slice(0, 4)])
	# A line that crosses the hull or runs up the bank bends away from the forecast.
	_t.check("%d Hz a crate comes down on a ball that keeps its line" % hz, crates >= 4 and caught >= ceili(crates * 0.7),
		"%d of %d" % [caught, crates])


# A hazard nobody asked to aim behaves as it always did.
func _plain() -> void:
	var h := Hazard.new()
	h.commit_annulus("plain", Hazard.Threat.Type.INSTANT, _boss.arena.global_position, Vector2(4.0, 9.0), 3.0, 1.2, 0.5)
	_boss.arena.add_child(h)
	var same := true
	for i in Engine.physics_ticks_per_second:
		h.step(1.0 / Engine.physics_ticks_per_second)
		same = same and not h.aiming() and h.fill_fraction() == h.warn_fraction() and not h.descriptor().has("aiming")
	_t.check("a warning without the aim step fills from its first moment", same and h.fill_fraction() > 0.8)
	h.free()
