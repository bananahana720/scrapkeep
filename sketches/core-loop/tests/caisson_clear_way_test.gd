# smoke: solo timeout=480s fixed-fps=15
extends SceneTree

# While the Lamp Warden is open nothing red lies on the last metres to him and nothing there hurts. 24 balls leave a lit
# tube for him with a mark just laid where he meets them and his rack about to dive, 8 more touch him half a second
# before he opens. Every danger mark in the tree is looked at, whoever drew it.
# PLANT --plant-red-stays -> [60 Hz: no red on the last 15 m]
# PLANT --plant-red-stays -> [60 Hz: and is not hurt for it]
# The machines of this park break off the blow they wind up, mark and blow together, and begin again when he shuts or falls.
# PLANT --plant-red-stays -> [60 Hz, burrower: with him open the wound up blow is broken off]
# Evidence limit: the exit from the tube and the marks are placed by the test, the flight is the game's own.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Fight := preload("res://src/combat/caisson_fight.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const FLAT := Vector3(1, 0, 1)
const LAST_M := 15.0
# A run ends here, metres from his middle to the ball's: just before the blow, whatever the fight counts as one.
const THERE_M := 8.5
const RUN_S := 2.5
const EARLY_S := 0.5
# Between two runs: longer than the quiet of the last one holds, so that a rack may pick its line again.
const SETTLE_S := 0.4
# The ball's own shell, hot from one start after the other. Nothing on the way does that.
const OWN_HEAT := "heat_cook_off"
# What the packs of this park bring. A drill crew never stands on the bank, the fight sends it away.
const MACHINES := ["burrower", "prop_crew", "pit_jaw", "lamp_swarm", "chaser"]
const WINDS_UP_S := 6.0
# The peace after any fallen Warden, a rule of the whole game, with a second to spare.
const PEACE_S := 9.0
# [pieces left, tube]
const WAYS := [[4, 0], [4, 1], [3, 0], [3, 1], [3, 2], [2, 0], [2, 1], [2, 2], [1, 2], [1, 2], [4, 0], [4, 1]]

var t
var _game
var _warden
var _fight
var _marks := []
var _hits := []
var _locked := 0


func _initialize() -> void:
	t = T.new("caisson_clear_way_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	var locks := StageLocks.active
	StageLocks.active = false
	node_added.connect(func(node: Node) -> void:
		if node.get_script() == Telegraph:
			_marks.append(node))
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(4, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and _game.ctx.terrain.is_ready(4):
			break
	_warden = _game.flow.warden
	for i in 900:
		if _warden.mount_driver.caisson != null:
			break
		await physics_frame
	_fight = _warden.mount_driver.caisson
	var rate := Engine.physics_ticks_per_second
	if t.check("the park uses the caisson", _fight != null):
		_fight.clears_open = not T.plant_active("--plant-red-stays")
		_game.events.player_hit.connect(func(amount: float, source: String) -> void: 
			if source != OWN_HEAT:
				_hits.append([source, snappedf(amount, 0.1)]))
		for hz in [60, 120]:
			Engine.physics_ticks_per_second = hz
			await _straight(hz)
			await _early(hz)
			await _machines(hz)
		await _fallen()
	Engine.physics_ticks_per_second = rate
	StageLocks.active = locks
	quit(t.verdict())


# He counts his pieces a tick later and then puts the lamps out himself, and before he is in play he does not look at the
# ball at all. So the ball rests in his bowl for a moment first, and only then the tube is lit.
func _anew(left: int, lit: int) -> void:
	_warden.close_guard()
	_warden.posture_model().chunks = left
	_warden.hp = _warden.max_hp
	var rest: Vector3 = _game.ctx.terrain.drop_point(_fight.centre.x, _fight.centre.z + 22.0, 1.3)
	_game.player.reset_to(rest, Vector3.ZERO)
	var hz := Engine.physics_ticks_per_second
	for i in 10 * hz:
		_game.run.hp = _game.run.max_hp
		_fight.rig.call_off()
		await physics_frame
		if i >= SETTLE_S * hz and _fight.plate_claim() != "":
			break
	_fight.lose(left)
	_fight.rig.call_off()
	_fight.lit = lit
	_hits.clear()


# A mark just laid at `at`, and a rack beside it that has picked its line across it.
func _threats(at: Vector3, vent: bool) -> void:
	_fight.rig.loosen(_warden.terrain, at, vent)
	var side: Vector3 = at + Vector3.RIGHT * 12.0
	var rack = _warden.fleet.spawn_guard(side, side)
	rack.t = 99.0
	rack.step(0.0, at, 0.0)
	_locked += int(rack.lane() != null)


func _straight(hz: int) -> void:
	var reached := 0
	var red := []
	var hits := []
	var before := 0
	for k in WAYS.size():
		var row: Array = WAYS[k]
		await _anew(row[0], row[1])
		var way = _fight.ways[row[1]]
		var lip: Transform3D = way.frame(way.total - 6.0)
		var speed: float = 26.0 + 3.0 * (k % 4)
		var out: Transform3D = way.frame(way.total)
		var meet := Fight.landing(_fight.centre, out.origin, out.basis.z * speed, row[0] == 1, Fight.curve_of(_fight.bowl))
		_threats(meet, k % 2 == 0)
		before += int(_red_on(meet + Vector3.BACK * LAST_M, meet) != "")
		_game.player.reset_to(lip.origin + lip.basis.y * way.lift(way.total - 6.0), lip.basis.z * speed)
		var opened := false
		for i in roundi(RUN_S * hz):
			_game.run.hp = _game.run.max_hp
			await physics_frame
			if not _warden.staggered():
				continue
			opened = true
			var ball: Vector3 = _game.player.shown_position()
			var on := _red_on(ball, _warden.global_position)
			if on != "":
				red.append([k, i, on])
			if ball.distance_to(_warden.global_position) < THERE_M:
				reached += 1
				break
		if not opened:
			red.append([k, "he never opened"])
		hits.append_array(_hits)
		_call_home()
	print("CLEAR %d Hz: %d of %d reached him, red in %d ticks %s, hits %s" % [hz, reached, WAYS.size(), red.size(), red.slice(0, 6), hits])
	t.eq("%d Hz: before he opens red lies there" % hz, before, WAYS.size())
	t.check("%d Hz: and his racks have picked their line" % hz, _locked * 2 >= WAYS.size(), "%d of %d" % [_locked, WAYS.size()])
	_locked = 0
	t.check("%d Hz: most of the balls reach him" % hz, reached * 3 >= WAYS.size() * 2, "%d of %d" % [reached, WAYS.size()])
	t.check("%d Hz: no red on the last 15 m" % hz, red.is_empty(), "%d ticks, %s" % [red.size(), red.slice(0, 4)])
	t.check("%d Hz: no blow lands on the way" % hz, hits.is_empty(), str(hits))


func _early(hz: int) -> void:
	var red := []
	var hits := []
	for k in 4:
		await _anew(3 - k % 2, k % 2)
		var under: Vector3 = _warden.global_position
		under = _game.ctx.terrain.drop_point(under.x, under.z, 1.3)
		_game.player.reset_to(under, Vector3.ZERO)
		for i in roundi(EARLY_S * hz):
			_game.run.hp = _game.run.max_hp
			_fight.rig.call_off()
			await physics_frame
		_hits.clear()
		_threats(_game.player.shown_position(), k % 2 == 0)
		_warden.open_guard(Fight.WINDOW)
		await physics_frame
		for i in roundi(RUN_S * hz):
			_game.run.hp = _game.run.max_hp
			await physics_frame
			var on := _red_on(_game.player.shown_position(), _warden.global_position)
			if on != "":
				red.append([k, i, on])
		hits.append_array(_hits)
		_call_home()
	t.check("%d Hz: a ball that is early sees no red on the last 15 m" % hz, red.is_empty(), "%d ticks, %s" % [red.size(), red.slice(0, 4)])
	t.check("%d Hz: and is not hurt for it" % hz, hits.is_empty(), str(hits))


# Each machine alone with a ball at rest: it winds up, he opens, it stops, he shuts, it winds up again.
func _machines(hz: int) -> void:
	for kind: String in MACHINES:
		var label := "%d Hz, %s" % [hz, kind]
		await _anew(3, -1)
		var spot: Vector3 = _game.ctx.terrain.drop_point(_fight.centre.x, _fight.centre.z + 20.0, 1.3)
		_game.player.reset_to(spot, Vector3.ZERO)
		var foe = _warden.fleet.combat.spawn_enemy(kind, spot + Vector3.RIGHT * 5.0)
		if await _winds_up(foe, hz, spot) < 0.0:
			print("CLEAR %s never wound up here" % label)
			_call_home()
			continue
		_warden.open_guard(Fight.WINDOW)
		await physics_frame
		await physics_frame
		t.check(label + ": with him open the wound up blow is broken off", not _busy(foe), foe.state_name())
		var began := 0
		var open := 2
		while _warden.staggered() and open < 8 * hz:
			_game.run.hp = _game.run.max_hp
			await physics_frame
			open += 1
			began += int(_busy(foe))
		t.eq(label + ": and none begins while he is open", began, 0)
		var again := await _winds_up(foe, hz, spot)
		print("CLEAR %s: he was open %.2f s, the next blow is wound up %.2f s after he shut" % [label, float(open) / hz, again])
		t.check(label + ": when he shuts it begins again", again >= 0.0)
		_call_home()


# Seconds until its next blow is wound up, -1 for never.
func _winds_up(foe, hz: int, spot: Vector3) -> float:
	for i in roundi(WINDS_UP_S * hz):
		if not is_instance_valid(foe) or foe.is_dead():
			return -1.0
		if _busy(foe):
			return float(i) / hz
		_fight.rig.call_off()
		_game.run.hp = _game.run.max_hp
		if i % hz == 0:
			_game.player.reset_to(spot, Vector3.ZERO)
			if foe.has_method("prime_attack"):
				foe.prime_attack()
		await physics_frame
	return -1.0


func _busy(foe) -> bool:
	return is_instance_valid(foe) and (foe.is_telegraphing() or foe.state_name() in ["warn", "live", "windup", "lunge"])


# The fall holds nobody longer than the peace that follows on every Warden's fall: that lasts while his gates stand, or
# until the player strikes a machine.
func _fallen() -> void:
	var hz := Engine.physics_ticks_per_second
	await _anew(1, 2)
	_warden.open_guard(Fight.WINDOW)
	await physics_frame
	var combat = _warden.fleet.combat
	combat.strike(_warden, "ram", 60.0)
	t.check("he falls", _warden.is_dead())
	var quiet := 0
	while AttackBudget.at_peace() and quiet < roundi(PEACE_S * hz):
		await physics_frame
		quiet += 1
	var struck = combat.spawn_enemy("plated_brute", _game.player.shown_position() + Vector3(-9.0, 1.0, 0.0))
	combat.strike(struck, "ram", 1.0)
	await physics_frame
	t.check("nine seconds after his fall the player's strike ends the peace", not AttackBudget.at_peace())
	# Beside a slow ball a blow is booked first and allowed when its time comes, so it is asked for again and again.
	var foe = combat.spawn_enemy("chaser", _game.player.shown_position() + Vector3(6.0, 1.0, 0.0))
	var asked := 0
	while not AttackBudget.ask_elite(foe, 0.0) and asked < 3 * hz:
		await physics_frame
		asked += 1
	print("CLEAR he falls: the peace lasts %.2f s, the first blow is allowed %.2f s later" % [float(quiet) / hz, float(asked) / hz])
	t.check("and then a machine may strike again", asked < 3 * hz)


func _call_home() -> void:
	for foe in get_nodes_in_group("enemy"):
		if foe != _warden and not foe.is_dead():
			foe.withdraw()


# Whose mark lies on the ground between the two places, on the last metres before the second.
func _red_on(from: Vector3, to: Vector3) -> String:
	var back := (from - to) * FLAT
	back = back.limit_length(LAST_M)
	_marks = _marks.filter(func(mark) -> bool: return is_instance_valid(mark))
	for mark in _marks:
		if mark.is_queued_for_deletion() or not mark.is_inside_tree() or not mark.is_visible_in_tree():
			continue
		for step in 6:
			if mark.gap_to(to + back * (step / 5.0)) <= 0.0:
				return String(mark.get_parent().name) + "/" + String(mark.name)
	return ""
