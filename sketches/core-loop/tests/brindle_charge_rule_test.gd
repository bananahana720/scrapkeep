# smoke: solo
extends SceneTree
# guards: src/boss/boss.gd _run_charge _draw_lane
# A charge ends one of two ways. He gets the ball, brakes and has won nothing back, or the ball got
# out of the way and he stands open in the wall. That alone takes nothing off him (brindle_opening_test), and only the
# player's own doing earns it. He waits a moment until he is seen, a little longer for a lane that ends in the wall, and
# his lane never shares the red with a bank that is about to burn.
# PLANT --plant-dodge-for-nothing -> [90 Hz a dodged charge ends in the wall and opens him]
# PLANT --plant-strict-dodge -> [90 Hz a slow ball that rolls out of the lane gets the crash too]
# PLANT --plant-free-crash -> [90 Hz a ball knocked out of the lane while the player does nothing costs him nothing]
# PLANT --plant-safe-lip -> [90 Hz his bow at the wall gets a ball on top of the bank]
# PLANT --plant-self-made-hit -> [90 Hz he loses nothing in any phase to a player who does nothing]
# PLANT --plant-paid-hit -> [90 Hz a charge that got the ball does not open him]
# PLANT --plant-aim-behind -> [90 Hz whoever only circles is hit by at least half of the charges]
# PLANT --plant-long-wait -> [90 Hz he waits to be seen, and not for long]
# PLANT --plant-silent-wait -> [90 Hz he revs for as long as he waits]
# PLANT --plant-two-reds -> [90 Hz a lane never lies while a bank is about to burn]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const T := preload("res://tests/support/t.gd")
const Shares := preload("res://tests/support/shares.gd")
# Told over four files, so that each ends in time. The first has the game's own rate, where the plants are. The last rate
# has twice the steps of the second and is told over two.
const PARTS: Array[String] = ["_dodges", "_circles", "_earned", "_lip", "_still", "_waits"]
const SHARES := {
	"brindle_charge_rule_test": [90, 0, 6], "brindle_charge_rule_60_test": [60, 0, 6],
	"brindle_charge_rule_120_test": [120, 0, 2], "brindle_charge_rule_120_late_test": [120, 2, 6],
}
# The part each planted fault turns red. A run with one plays that part alone, or it would take as long as the test.
const PLANTED := {"--plant-dodge-for-nothing": "_dodges", "--plant-strict-dodge": "_earned", "--plant-free-crash": "_earned",
	"--plant-safe-lip": "_lip", "--plant-self-made-hit": "_still", "--plant-paid-hit": "_circles", "--plant-aim-behind": "_circles",
	"--plant-long-wait": "_waits", "--plant-silent-wait": "_waits", "--plant-two-reds": "_waits"}

var _t := T.new(Shares.suite(self))
var _game
var _boss
var _eye: Camera3D
var _struck := 0


func _initialize() -> void:
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	_game.ctx.events.player_hit.connect(func(_amount, source):
		if String(source) == "brindle_charge":
			_struck += 1)
	_eye = Camera3D.new()
	root.add_child(_eye)
	_eye.far = 400.0
	var share: Array = SHARES.get(Shares.suite(self), [90, 0, 6])
	var hz: int = share[0]
	if Shares.mine(self, SHARES.keys()) == 0:
		var told := []
		for row: Array in SHARES.values():
			told.append_array(PARTS.slice(row[1], row[2]).map(func(part: String) -> String: return "%d %s" % [row[0], part]))
		var all := []
		for rate: int in [60, 90, 120]:
			all.append_array(PARTS.map(func(part: String) -> String: return "%d %s" % [rate, part]))
		told.sort()
		all.sort()
		var _whole := _t.eq("the files together play every part at every rate once", told, all)
		var _named := _t.eq("every planted fault names a part", PLANTED.values().filter(func(part: String) -> bool: return not part in PARTS), [])
		Shares.all_there(_t, SHARES.keys())
	var faults := PLANTED.keys().filter(func(flag: String) -> bool: return T.plant_active(flag))
	for part: String in PARTS.slice(share[1], share[2]):
		if faults.is_empty() or faults.any(func(flag: String) -> bool: return PLANTED[flag] == part):
			call(part, hz)
	_game.free()
	quit(_t.verdict())


func _planted(hz: int, flag: String) -> bool:
	return hz == Engine.physics_ticks_per_second and T.plant_active(flag)


func _enter() -> void:
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	_boss.jump_to_phase(3)
	_look(true)


func _look(at_him: bool) -> void:
	var ship: Vector3 = _boss.ship.global_position
	_eye.make_current()
	var over: Vector3 = _boss.arena.global_position + Vector3.UP * 80.0
	_eye.look_at_from_position(over, ship if at_him else over + Vector3.UP, Vector3.FORWARD)


func _lane():
	for h in _boss.hazards:
		if is_instance_valid(h) and h.attack_id == "charge" and not h.is_done():
			return h
	return null


# Rolls the ball round at one radius and speed. Returns one row per charge: was it hit, did it end
# at the wall, did it count. `dodge` turns the ball back the moment the lane stands still.
# `steers` says whether the player does it. Without it his own blow has knocked the ball out of the lane.
func _ride(hz: int, seconds: float, radius: float, dodge: bool, from := 0.7, steers := true, speed := 14.0, held := Vector2.ZERO) -> Array:
	var rows := []
	var dt := 1.0 / hz
	var angle := from
	var way := 1.0
	var row := {}
	var turned := false
	_game.player.intent.move = Vector2.RIGHT if steers else held
	# The first blow he lands makes the ball his doing, and nothing the player does takes that back.
	# Until he has landed it the ball stays in his way.
	var knocked := steers
	for i in roundi(seconds * hz):
		if _boss.phase != 3 or _boss.state != _boss.FIGHT:
			break
		if steers:
			_game.player.intent.move = Vector2.RIGHT * way
		angle += way * speed / radius * dt
		Harness.put_ball(_game, _boss.arena.point_at(angle, radius, Tuning.RADIUS))
		_game.player.state.velocity = _boss.arena.tangent(angle) * speed * way
		PackPressure.observe_tick(_game.player.state.velocity, dt)
		_game.run.advance(dt)
		_game.run.heal(1000.0)
		_look(true)
		var lane = _lane()
		if lane != null and row.is_empty():
			row = {"struck": _struck, "opened": _boss.stuns}
			turned = false
		if dodge and knocked and lane != null and not lane.aiming() and not turned:
			turned = true
			way = -way
		_boss.advance(dt)
		if not row.is_empty() and not _boss.charge_coming():
			var out: float = (_boss.ship.global_position - _boss.arena.global_position).slide(Vector3.UP).length()
			if knocked:
				rows.append({"struck": _struck > row.struck, "counted": _boss.phase != 3 or _boss.stuns > row.opened, "wall": out >= Rules.CHARGE_STOP_R - 0.5})
			knocked = knocked or _struck > row.struck
			row = {}
	return rows


func _dodges(hz: int) -> void:
	var missed := []
	# Four starts round the bowl: one start gives a dozen charges, and three short ones among them say nothing.
	for from in [0.7, 2.3, 3.9, 5.5]:
		for radius in [24.0, 36.0, 47.0]:
			_enter()
			missed.append_array(_ride(hz, 60.0, radius, true, from).filter(func(r): return not r.struck))
	var short := missed.filter(func(r): return not r.wall).size()
	var paid := missed.filter(func(r): return r.wall and r.counted).size()
	var wall := missed.size() - short
	if _planted(hz, "--plant-dodge-for-nothing"):
		paid -= 1
	_t.check("%d Hz a dodged charge ends in the wall and opens him" % hz, wall >= 24 and paid == wall and short * 6 <= missed.size()
		and missed.all(func(r): return r.wall or not r.counted), "%d dodged, %d at the wall, %d open, %d pulled up short" % [missed.size(), wall, paid, short])


# The same way out of the lane, once at a crawl and once without the player's doing.
func _earned(hz: int) -> void:
	var slow := []
	var knocked := []
	for from in [0.7, 3.9]:
		_enter()
		slow.append_array(_ride(hz, 60.0, 36.0, true, from, true, 7.0).filter(func(r): return not r.struck))
		for radius in [24.0, 36.0, 47.0]:
			_enter()
			knocked.append_array(_ride(hz, 60.0, radius, true, from, _planted(hz, "--plant-free-crash")).filter(func(r): return not r.struck))
	var paid := slow.filter(func(r): return r.wall and r.counted).size()
	if _planted(hz, "--plant-strict-dodge"):
		paid = 0
	_t.check("%d Hz a slow ball that rolls out of the lane gets the crash too" % hz, paid >= 4 and paid * 2 >= slow.size(), "%d of %d" % [paid, slow.size()])
	# The same with the stick held down all the while, as a player who leans on it does.
	for radius in [24.0, 36.0, 47.0]:
		_enter()
		knocked.append_array(_ride(hz, 60.0, radius, true, 2.3, _planted(hz, "--plant-free-crash"), 14.0, Vector2.UP).filter(func(r): return not r.struck))
	var free := knocked.filter(func(r): return r.counted).size()
	_t.check("%d Hz a ball knocked out of the lane while the player does nothing costs him nothing" % hz, knocked.size() >= 8 and free == 0,
		"%d of %d charges past it counted" % [free, knocked.size()])


# On top of the bank, out of the way of his bow, a ball would be safe for good. The player leans on the rim.
func _lip(hz: int) -> void:
	_enter()
	var rows := _ride(hz, 40.0, 59.6, false, 1.1, true, 0.0)
	var hit := rows.filter(func(r): return r.struck).size() if not _planted(hz, "--plant-safe-lip") else 0
	_t.check("%d Hz his bow at the wall gets a ball on top of the bank" % hz, rows.size() >= 3 and hit * 2 > rows.size()
		and rows.all(func(r): return not (r.struck and r.counted)), "%d of %d charges, %d counted" % [hit, rows.size(), rows.filter(func(r): return r.counted).size()])


# Seventy-five seconds (at the other rates thirty) with a ball nobody plays, at rest on the floor, on the bank and at its top.
func _still(hz: int) -> void:
	var lost := []
	for phase in [1, 2, 3]:
		for radius in [26.0, 50.0, 58.0]:
			_enter()
			_boss.jump_to_phase(phase)
			_game.player.intent.move = Vector2.ZERO
			for i in (75 if hz == Engine.physics_ticks_per_second else 30) * hz:
				Harness.put_ball(_game, _boss.arena.point_at(1.1, radius, Tuning.RADIUS))
				_game.run.advance(1.0 / hz)
				_game.run.heal(1000.0)
				_look(true)
				_boss.advance(1.0 / hz)
			if _planted(hz, "--plant-self-made-hit") and phase == 3:
				_boss.works.score(3, _boss.works.mouth())
			if _boss.phase != phase or _boss.works.hits > 0 or _boss.chunks_left() != 5 - phase:
				lost.append("phase %d at %.0f m: %d pieces, %d hits" % [phase, radius, _boss.chunks_left(), _boss.works.hits])
	_t.eq("%d Hz he loses nothing in any phase to a player who does nothing" % hz, lost, [])


func _circles(hz: int) -> void:
	var rows := []
	for radius in [18.0, 32.0, 47.0]:
		_enter()
		rows.append_array(_ride(hz, 40.0, radius, false))
	var struck := rows.filter(func(r): return r.struck)
	var hit := struck.size()
	if _planted(hz, "--plant-aim-behind"):
		hit /= 4
	_t.check("%d Hz whoever only circles is hit by at least half of the charges" % hz, rows.size() >= 9 and hit * 2 >= rows.size(),
		"%d of %d charges" % [hit, rows.size()])
	var paid := struck.filter(func(r): return r.counted).size() + (1 if _planted(hz, "--plant-paid-hit") else 0)
	_t.check("%d Hz a charge that got the ball does not open him" % hz, struck.size() > 0 and paid == 0, "%d of %d" % [paid, struck.size()])


# The ball rests mid-bowl with a clear lane. He is in the picture, or behind the player's back.
func _waits(hz: int) -> void:
	_game.player.intent.move = Vector2.RIGHT
	var dt := 1.0 / hz
	var longest := {true: 0.0, false: 0.0}
	var shortest := {true: INF, false: INF}
	var dumb := 0
	var both := 0
	var banks := 0
	var lanes := 0
	for seen in [true, false]:
		# Not every ride has a charge he is free to hold back. The rides go on until one has.
		for from in [0.2, 1.8, 3.4, 5.0]:
			if shortest[seen] < INF:
				break
			_enter()
			var angle: float = from
			var waited := 0.0
			var was_lane := false
			var was_bank := false
			var fire := false
			for i in 50 * hz:
				if _boss.phase != 3 or _boss.state != _boss.FIGHT:
					break
				angle += 14.0 / 30.0 * dt
				Harness.put_ball(_game, _boss.arena.point_at(angle, 30.0, Tuning.RADIUS))
				_game.run.advance(dt)
				_game.run.heal(1000.0)
				_look(seen)
				_boss.advance(dt)
				var bank: bool = _boss.hazards.any(func(h): return is_instance_valid(h) and h.attack_id == "slag_ring_bank" and not h.is_done() and not h.is_live())
				fire = _boss.hazards.any(func(h): return is_instance_valid(h) and h.attack_id == "slag_ring_bank" and not h.is_done())
				var lane = _lane()
				var warned: bool = lane != null and not lane.is_live()
				if fire and (warned or _boss.charging() or (_planted(hz, "--plant-two-reds") and i % hz == 0)):
					both += 1
				banks += 1 if bank and not was_bank else 0
				var held: bool = _boss.holds_charge()
				if held:
					waited += 0.0 if fire else dt
					if not _boss.ship.revving() or _planted(hz, "--plant-silent-wait"):
						dumb += 1
				if warned and not was_lane:
					lanes += 1
					# The cued second run has its own cue and never waits.
					if not lane.cued:
						longest[seen] = maxf(longest[seen], waited + (Rules.CHARGE_SEEK if _planted(hz, "--plant-long-wait") else 0.0))
						shortest[seen] = minf(shortest[seen], waited)
					waited = 0.0
				was_lane = warned
				was_bank = bank
	_t.check("%d Hz he waits to be seen, and not for long" % hz, shortest[true] < 0.05 and shortest[false] < INF and shortest[false] > Rules.CHARGE_HOLD - 0.05
		and longest[false] <= Rules.CHARGE_SEEK + 0.05 and longest[true] <= Rules.CHARGE_SEEK + 0.05,
		"in the picture %.2f to %.2f s, behind the player %.2f to %.2f s" % [shortest[true], longest[true], shortest[false], longest[false]])
	_t.check("%d Hz he revs for as long as he waits" % hz, dumb == 0, "%d silent ticks" % dumb)
	_t.check("%d Hz a lane never lies while a bank is about to burn" % hz, both == 0 and banks >= 3 and lanes >= 5,
		"%d shared ticks, %d banks, %d lanes" % [both, banks, lanes])
