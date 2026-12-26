# smoke: bots timeout=1720s (in-process hand cases, then 64 capped bot runs in child processes, 4 at a time)
# 2026-10-12, W13 smoke triage: PASS in 674.124 s alone; 1.5x rounded up to 10 s is 1020 s, beyond the 360 s ordinary cap.
# 2026-10-24, w18 shard 5 on 3d466be2: PASS in 1146.0 s solo on a 4-core cloud box; 1.5x rounded up to 10 s is 1720 s,
# under the 1800 s bot ceiling. Only the cap changes.
extends SceneTree

const Game := preload("res://src/game.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const UltimateMeter := preload("res://src/core/ultimate_meter.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")

# The bot's skill-bar adapter (SKILL-BAR.md section 8, unit B4 in section 10).
#
# Hand cases, on one real game in this process:
#   - The driver's source never names special_*, line_* or bay_pick: a scan of its text, and
#     every key it sends over SCAN_TICKS of a skipper run.
#   - _cast(2) sends the pick and the click on one tick and the router turns them into the
#     special's press; a slot already picked gets the click alone (a second pick is the undo);
#     a cast that did not commit sends 1 on the release tick; a cooling slot is not cast.
#   - The traversal pilot sends the pick through its press gate and the click CAST_GAP later,
#     one verb in press_ticks; the gate keeps slot_pick's int (0 is slot 1, not false).
#   - Q goes at a full meter with ULT_CROWD enemies within ULT_CROWD_RADIUS and not with one fewer;
#     while the set piece runs the hands send neither Space nor Q and cast nothing.
#
# A completionist chains abilities. An active camper aims, dodges and times attacks.
# Both stationary pilots brake at the same range. One holds fire, the other taps without timing.
# A lost camper with at least 30 s of income gives a projected pace; shorter losses count raw.
const SCAN_TICKS := 1800
const SEEDS := 16
const COMPLETIONIST_MEDIAN_S := 90.0
# 2026-10-11 (wave 13 B4 fix round): the floor under the completionist's median, section 4's
# chaining-player floor; the band was one-sided before.
const COMPLETIONIST_FLOOR_S := 45.0
const CAMPER_MEDIAN_S := 180.0
# Ticks per capped run: the completionist past its band, the camper past its own.
const COMPLETIONIST_TICKS := 9000
const CAMPER_TICKS := 16650
# Each game takes close to 1 GB: 16 at once reached 15.3 GB and lost a 16 GB test machine.
const PARALLEL := 4
const DT := 1.0 / 90.0
const MASTERY_SHOTS := [WeaponDriver.SHOT_HOT, WeaponDriver.SHOT_CHARGED, WeaponDriver.SHOT_SNAP,
	WeaponDriver.SHOT_BEAT_3, WeaponDriver.SHOT_STAMP, WeaponDriver.SHOT_RAIL]

class HandDriver extends BotDriver:
	func climb_toward(point: Vector3, delta: float) -> void:
		_ignore_walls = true
		_fight_climb.assign([point])
		_drive(point, {"at": point}, delta)

	func consider_ultimate(winching := false) -> void:
		_harpoon_commit = winching
		_ultimate_hands(null)


var _t := T.new("bot_skill_bar_test")
var _game
var _driver
var _scan_ticks := 0
var _scan_bad := {}
var _phase := "boot"
var _pending: Array[Dictionary] = []
var _active: Array[Dictionary] = []
var _done: Array[Dictionary] = []
var _folder := ""


func _initialize() -> void:
	_folder = ProjectSettings.globalize_path("res://../../artifacts/local/bots/skill-bar")
	var suffix := 0
	while DirAccess.dir_exists_absolute(_folder + "-%d" % suffix):
		suffix += 1
	_folder += "-%d" % suffix
	DirAccess.make_dir_recursive_absolute(_folder)
	# Campers first: they run longest.
	for policy in ["camper", "hold_fire", "tap_fire", "completionist"]:
		for s in range(1, SEEDS + 1):
			_pending.append({"id": "%s-%d" % [policy, s], "policy": policy, "seed": s,
				"ticks": COMPLETIONIST_TICKS if policy == "completionist" else CAMPER_TICKS})
	_scan_source()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(delta: float) -> bool:
	match _phase:
		"boot":
			if _game.flow == null:
				return false
			_driver = BotDriver.new(_game, "skipper", 1)
			_driver.start()
			_phase = "scan"
		"scan":
			# The bot sends before the game's nodes read, as in tools/bot_run.gd.
			_driver.tick(delta)
			_scan_keys(_driver.source)
			_scan_ticks += 1
			if _scan_ticks >= SCAN_TICKS or _driver.outcome != "":
				_t.check("a skipper run's keys never name special_*, line_* or bay_pick", _scan_bad.is_empty(),
					"%d ticks scanned, outcome '%s', bad keys %s" % [_scan_ticks, _driver.outcome, _scan_bad.keys()])
				_phase = "hands"
		"hands":
			_hand_cases()
			_game.free()
			_game = null
			Engine.time_scale = 1.0
			if OS.get_cmdline_user_args().has("--hand-only"):
				_finish()
				return true
			_launch()
			_phase = "children"
		"children":
			# Every child is capped by --ticks; the smoke runner's timeout bounds the whole test.
			_reap()
			_launch()
			if not _active.is_empty() or not _pending.is_empty():
				return false
			_bands()
			_finish()
			return true
	return false


func _finish() -> void:
	quit(_t.verdict())


# --- the keys -----------------------------------------------------------------------------

static func _bad_key(key: String) -> bool:
	return key.begins_with("special_") or key.begins_with("line_") or key == "bay_pick"


func _scan_keys(source) -> void:
	for table in [source.hold, source.press]:
		for key in table:
			if _bad_key(String(key)):
				_scan_bad[key] = true


# The driver may read line state (kit.line_state) but never write a router output or the retired bay.
func _scan_source() -> void:
	var text := FileAccess.get_file_as_string("res://tools/bot_driver.gd")
	var found := []
	var writes := RegEx.create_from_string("\\[\"(special_[a-z]+|line_(pressed|held|released)|bay_pick)\"\\]")
	for m in writes.search_all(text):
		found.append(m.get_string(1))
	_t.check("bot_driver.gd writes no special_*, line_* or bay_pick key", found.is_empty(), "found %s" % [found])


# --- hand cases ---------------------------------------------------------------------------

func _fresh(policy: String):
	var driver := HandDriver.new(_game, policy, 1)
	driver.game.player.source = driver.source
	return driver


# The driver's constant, read through the script so a driver without it fails a check, not the parse.
static func _const(name: String, fallback):
	return (BotDriver as Script).get_script_constant_map().get(name, fallback)


func _has(driver, method: String) -> bool:
	return driver.has_method(method)


func _poll_route(driver, dt: float) -> void:
	driver.source.poll(_game.player.intent)
	_game.player._route_slots(dt)


func _hand_cases() -> void:
	var player = _game.player
	var abilities = player.abilities
	var driver = _fresh("skipper")
	if not _has(driver, "_cast") or not _has(driver, "_cast_hands") or not _has(driver, "_ultimate_hands") or not _has(driver, "_set_piece_hands"):
		_t.check("the driver has the skill-bar hands (_cast, _cast_hands, _ultimate_hands, _set_piece_hands)", false, "missing")
		return
	_game.ctx.calm = true
	abilities.refill()
	abilities.snap_back("test")
	# 1. Pick and click on one tick reach the router as the special's press.
	# 2026-10-11 (wave 13 B4 fix round): re-pinned from "click up" to "click down". A mouse
	# reports a click as pressed and held on the tick it goes down; the tap lets it up on the
	# release tick (case 03). The click-up press stalled demolitions seed 4 at Brindle.
	driver.source.hold = {}
	driver.source.press = {}
	var cast_ok: bool = driver._cast(2)
	driver._cast_hands()
	var press: Dictionary = driver.source.press.duplicate()
	_t.check("01 _cast(2) on a ready slot sends slot_pick 1 and fire_pressed on one tick, click down",
		cast_ok and press.get("slot_pick", -1) == 1 and press.get("fire_pressed", false) == true and driver.source.hold.get("fire_held", false),
		"cast %s press %s hold %s" % [cast_ok, press, driver.source.hold])
	_poll_route(driver, DT)
	_t.check("02 the router turns the pick and click into special_pressed and keeps it off the weapon",
		player.intent.special_pressed and not player.intent.fire_pressed, "special_pressed %s fire_pressed %s selected %s" % [
			player.intent.special_pressed, player.intent.fire_pressed, abilities.selected])
	# 3. With slot 2 still picked (no combat tick ran, so no cast committed), the release tick sends 1.
	driver._cast_hands()
	_t.check("03 a cast that did not commit sends 1 and lets the click up on the release tick", driver.source.press.get("slot_pick", -1) == 0
		and driver._cast_phase == "" and not driver.source.hold.get("fire_held", false),
		"press %s hold %s phase '%s'" % [driver.source.press, driver.source.hold, driver._cast_phase])
	_poll_route(driver, DT)
	_t.eq("04 the 1 sends the pick home", abilities.selected, AbilityState.WEAPON)
	# 5. A slot already picked gets the click alone.
	abilities.select(AbilityState.SPECIAL)
	driver.source.press = {}
	driver._cast(2)
	driver._cast_hands()
	_t.check("05 a picked slot gets the click and no second pick (the undo)", not driver.source.press.has("slot_pick") and driver.source.press.get("fire_pressed", false),
		"press %s" % [driver.source.press])
	driver._cast_phase = ""
	abilities.snap_back("test")
	# 6. A cooling slot is not cast.
	abilities.spend(AbilityState.LINE)
	driver.source.press = {}
	_t.check("06 a cooling slot 3 is not cast", not driver._cast(3) and driver.source.press.is_empty(), "state %s" % abilities.state_of(AbilityState.LINE))
	abilities.refill()
	# 7. A held cast keeps the click down, then lets it up.
	driver.source.hold = {}
	driver._cast(3, 2.0 * DT)
	driver._cast_hands()
	var held_first: bool = driver.source.hold.get("fire_held", false)
	driver._cast_hands()
	driver._cast_hands()
	var held_after: bool = driver.source.hold.get("fire_held", false)
	driver._cast_hands()
	_t.check("07 a held cast picks 3, holds the click for its seconds, then lets it up", held_first and held_after
		and driver.source.press.get("slot_pick", -1) == 2 and not driver.source.hold.get("fire_held", false),
		"held first %s, after %s, press %s, hold %s" % [held_first, held_after, driver.source.press, driver.source.hold])
	driver._cast_phase = ""
	abilities.snap_back("test")
	_traversal_cases()
	_cadence_fire_cases()
	_chain_fire_cases()
	_climb_burst_cases()
	_held_cases()
	_ultimate_cases()


func _held_cases() -> void:
	var driver = _fresh("hold_fire")
	driver.wire(false)
	var target: Node3D = _game.flow.warden
	if not is_instance_valid(target) or not _game.flow.in_stage():
		_t.check("the held trigger faces a live Warden", false)
		return
	var start := target.global_position
	var ball: Vector3 = _game.player.ball_position()
	var grounded: bool = _game.player.state.grounded
	_game.player.state.grounded = true
	_game.player.abilities.snap_back("test")
	target.global_position = ball + Vector3.RIGHT * (BotDriver.CAMP_RANGE + 5.0)
	driver.tick(DT)
	_t.check("the held trigger approaches without attacking and takes the starter pick", driver.policy == "hold_fire"
		and driver.tree_policy == "world_one"
		and driver.source.hold.get("move", Vector2.ZERO) != Vector2.ZERO
		and not driver.source.hold.get("fire_held", false) and driver.source.press.is_empty())
	target.global_position = ball + Vector3.RIGHT * BotDriver.CAMP_RANGE
	driver.tick(DT)
	_t.check("at range the camper brakes and presses primary",
		driver.source.hold == {"brake_held": true, "fire_held": true}
		and driver.source.press == {"fire_pressed": true})
	driver.source.poll(_game.player.intent)
	target.global_position = ball + Vector3.RIGHT * (BotDriver.CAMP_RANGE + 5.0)
	for step in 24:
		driver.tick(DT)
	_t.check("a continuous hold never re-presses or drops the brake after knockback",
		driver.source.hold == {"brake_held": true, "fire_held": true} and driver.source.press.is_empty())
	var base_pats := {}
	for wid in Weapons.ALL:
		base_pats[wid] = Weapons.base(wid)
	for hz in [60, 90, 120]:
		var dt := 1.0 / float(hz)
		driver = _fresh("tap_fire")
		driver.wire(false)
		_game.player.intent.clear()
		var wdrivers := {}
		var counts := {}
		for wid in Weapons.ALL:
			var wd = WeaponDriver.new()
			wd.reset(base_pats[wid])
			wdrivers[wid] = wd
			counts[wid] = 0
		var pure := true
		var mastery := []
		var tail_drops := 0
		target.global_position = ball + Vector3.RIGHT * (BotDriver.CAMP_RANGE - 1.0)
		for step in int(round(2.6 * float(hz))):
			driver.tick(dt)
			if step == 0:
				target.global_position = ball + Vector3.RIGHT * (BotDriver.CAMP_RANGE + 5.0)
			pure = pure and bool(driver.source.hold.get("brake_held", false))
			for k in driver.source.hold:
				pure = pure and (String(k) in ["brake_held", "fire_held"])
			for k in driver.source.press:
				pure = pure and (String(k) in ["fire_pressed", "fire_released"])
			_poll_route(driver, dt)
			for wid in Weapons.ALL:
				var pat: Resource = base_pats[wid]
				var wd = wdrivers[wid]
				for shot in wd.step(dt, _game.player.intent, wid, pat, float(pat.rate), {}):
					counts[wid] = int(counts[wid]) + 1
					var kind := String(shot.get("kind", ""))
					if kind in MASTERY_SHOTS:
						mastery.append("%s:%s" % [wid, kind])
					if wid == Weapons.STICKY_CHARGE and bool(shot.get("tail_drop", false)):
						tail_drops += 1
				if String(wd.state_snapshot().get("window", "")) == WeaponDriver.WINDOW_HIT:
					mastery.append("%s:window_hit" % wid)
		var low := {}
		for wid in Weapons.ALL:
			if int(counts[wid]) < 3:
				low[wid] = counts[wid]
		_t.check("at %d Hz tap_fire repeats primary attacks on every base weapon without mastery or dodges" % hz,
			pure and low.is_empty() and mastery.is_empty() and tail_drops == 0,
			"pure %s counts %s low %s mastery %s tail_drops %d" % [pure, counts, low, mastery, tail_drops])
	var good := {"policy": "tap_fire", "class": "runner_gunner", "hold_started_s": 7.4, "play_s": 37.4, "outcome": "lost",
		"shots": 60, "tree_picks": ["r_big_iron"], "cadence_windows": 0, "cadence_hits": 0, "active_presses": 0,
		"slot_casts": {"special": 0, "line": 0}, "ult_presses": 0,
		"stages": [{"evasions": 0, "line_rides": 0, "plants": 0, "slingshots": 0}]}
	_t.check("planted: _held_attempt accepts repeated primary and pressure-capped Tally",
		_held_attempt(good) and _held_attempt(good.merged({"class": "tally", "shots": 3}, true)))
	_t.check("planted: _held_attempt rejects 0..1 shots, missing starter, cadence mastery and non-primary kit use",
		not _held_attempt(good.merged({"shots": 0}, true))
		and not _held_attempt(good.merged({"shots": 1}, true))
		and not _held_attempt(good.merged({"class": "tally", "shots": 1}, true))
		and not _held_attempt(good.merged({"tree_picks": []}, true))
		and not _held_attempt(good.merged({"cadence_windows": 1}, true))
		and not _held_attempt(good.merged({"cadence_hits": 1}, true))
		and not _held_attempt(good.merged({"stages": [{"evasions": 1, "line_rides": 0, "plants": 0, "slingshots": 0}]}, true))
		and not _held_attempt(good.merged({"slot_casts": {"special": 1, "line": 0}}, true)))
	_game.player.intent.clear()
	_game.player.state.grounded = grounded
	target.global_position = start


func _traversal_cases() -> void:
	var driver = _fresh("traversal")
	driver.source.press = {}
	driver.source.hold = {}
	driver._cast(2)
	driver._cast_hands()
	_t.check("08 the traversal pilot's cast sends the pick alone", driver.source.press.get("slot_pick", -1) == 1 and not driver.source.press.has("fire_pressed")
		and driver._cast_phase == "sent", "press %s phase '%s'" % [driver.source.press, driver._cast_phase])
	driver.ticks = 1000
	driver._last_press_tick = -1000000
	driver.press_ticks.clear()
	driver.source.press = {"slot_pick": 1}
	driver._gate_presses()
	_t.check("09 the press gate keeps slot_pick's int", typeof(driver.source.press.get("slot_pick")) == TYPE_INT and driver.source.press["slot_pick"] == 1,
		"press %s" % [driver.source.press])
	driver._traverse_click(true)
	var gap := int(ceil(float(_const("CAST_GAP", 0.1)) * Engine.physics_ticks_per_second))
	driver.source.press = {}
	driver.ticks = 1000 + gap - 1
	driver._traverse_click(false)
	var early: bool = driver.source.press.has("fire_pressed")
	driver.ticks = 1000 + gap
	driver._traverse_click(false)
	_t.check("10 the click follows the pick by CAST_GAP, outside the gate, one verb", not early and driver.source.press.get("fire_pressed", false)
		and driver.press_ticks.size() == 1, "early %s press %s press_ticks %s gap %d ticks" % [early, driver.source.press, driver.press_ticks, gap])
	driver.source.press = {"slot_pick": 0}
	driver._last_press_tick = -1000000
	driver._gate_presses()
	_t.check("11 slot_pick 0 (slot 1) passes the gate as a press", driver.source.press.get("slot_pick", -1) == 0, "press %s" % [driver.source.press])


# E1-06b: Rivet's press and Sable's tap-charge turn the bot's held fire into presses. The traversal
# pilot never fires (its cast clicks go out after the press gate) and the completionist's chain move
# fires nothing; a skipper tick on the same trigger is the control that the hand is armed.
func _cadence_fire_cases() -> void:
	var drv = _game.combat.weapon_driver
	var ball: Vector3 = _game.player.ball_position()
	var ahead: Vector3 = ball + Vector3.FORWARD * 20.0
	for wid in [Weapons.RAPID_LASER, Weapons.ARC_CASTER]:
		drv.reset(Weapons.base(wid))
		var skipper = _fresh("skipper")
		skipper.source.hold = {"fire_held": true}
		skipper.source.press = {}
		skipper._cadence_fire_hand()
		_t.check("c1 %s control: a skipper tick turns held fire into a press" % wid, skipper.source.press.get("fire_pressed", false),
			"trigger %s press %s" % [drv.state_snapshot()["trigger"], skipper.source.press])
		var traverse = _fresh("traversal")
		traverse.source.hold = {}
		traverse.source.press = {}
		traverse._drive(ahead, null, DT)
		_t.check("c2 %s: a traversal drive tick sends no fire_pressed or fire_released" % wid,
			not traverse.source.press.has("fire_pressed") and not traverse.source.press.has("fire_released"),
			"press %s hold %s" % [traverse.source.press, traverse.source.hold])
		var chain = _fresh("completionist")
		chain._chain_phase = "takeoff"
		chain.source.hold = {}
		chain.source.press = {}
		chain._act(ahead, null, DT)
		_t.check("c3 %s: the completionist's chain move sends no fire" % wid,
			not chain.source.press.has("fire_pressed") and not chain.source.press.has("fire_released")
			and not chain.source.hold.has("fire_held"), "press %s hold %s" % [chain.source.press, chain.source.hold])
		chain._chain_phase = ""
	drv.reset(_game.combat.pattern(_game.combat.active_weapon()))


# E1-06b fix round 1: the chain move drops only its own fire. Every other hand's fire_pressed goes out
# as before E1-06: the slot-3 click on a two-hook takeoff (_harpoon_hand casts, starts the chain,
# then _act drives it on the same tick) and Tally's card press.
func _chain_fire_cases() -> void:
	var abilities = _game.player.abilities
	var ahead: Vector3 = _game.player.ball_position() + Vector3.FORWARD * 20.0
	abilities.refill()
	abilities.snap_back("test")
	var takeoff = _fresh("completionist")
	takeoff.source.hold = {}
	takeoff.source.press = {}
	var queued: bool = takeoff._cast(3)
	takeoff._chain_phase = "takeoff"
	takeoff._act(ahead, null, DT)
	_t.check("c4 a chain takeoff keeps the slot-3 cast's pick and click on one tick", queued
		and takeoff.source.press.get("slot_pick", -1) == 2 and takeoff.source.press.get("fire_pressed", false),
		"cast %s press %s hold %s" % [queued, takeoff.source.press, takeoff.source.hold])
	takeoff._chain_phase = ""
	takeoff._cast_phase = ""
	abilities.snap_back("test")
	var weapon: String = abilities.id_of(AbilityState.WEAPON)
	abilities.swap(AbilityState.WEAPON, "ledger_reader")
	var card = _fresh("completionist")
	card._chain_phase = "takeoff"
	card.source.hold = {}
	card.source.press = {}
	card._act(ahead, null, DT)
	_t.check("c5 Tally's card press goes out on a chain-move tick, with the held button off",
		card.source.press.get("fire_pressed", false) and not card.source.hold.has("fire_held"),
		"press %s hold %s" % [card.source.press, card.source.hold])
	card._chain_phase = ""
	abilities.swap(AbilityState.WEAPON, weapon)
	abilities.refill()
	abilities.snap_back("test")


func _climb_burst_cases() -> void:
	var player = _game.player
	var original: String = player.abilities.id_of(AbilityState.MOVEMENT)
	var yaw: float = _game.camera.yaw
	player.abilities.swap(AbilityState.MOVEMENT, "smoke_blink")
	player.kit.fit("smoke_blink", player.kit.smash_id)
	player.reset_to(player.ball_position())
	player.state.grounded = true
	player.state.velocity = Vector3.FORWARD * 10.0
	var point: Vector3 = player.ball_position() + Vector3.FORWARD * 12.0
	var bot = _fresh("skipper")
	_game.camera.yaw = PI
	bot.climb_toward(point, DT)
	_t.check("turning toward a climb keeps moving without a backward Blink", player.verb_ready("boost")
		and bot.source.hold.has("move") and not bot.source.press.has("shift_pressed"))
	bot.source.press = {}
	_game.camera.yaw = 0.0
	bot.climb_toward(point, DT)
	_t.check("a lined-up climb permits Blink immediately", bot.source.press.has("shift_pressed"))
	for _i in player.abilities.slot(AbilityState.MOVEMENT).max_charges:
		player.abilities.spend(AbilityState.MOVEMENT)
	bot = _fresh("skipper")
	bot.climb_toward(point, DT)
	_t.check("a spent Blink stays off even with a fresh bot clock", not player.verb_ready("boost")
		and not bot.source.press.has("shift_pressed"))
	_game.camera.yaw = yaw
	player.abilities.swap(AbilityState.MOVEMENT, original)
	player.kit.fit(original, player.kit.smash_id)


func _ultimate_cases() -> void:
	var player = _game.player
	var ult = _game.combat.ultimate
	var driver = _fresh("skipper")
	ult.meter.refund(UltimateMeter.CAP)
	# The stage's own enemies leave the count, so the crowd is exactly the staged bodies.
	for node in get_nodes_in_group("enemy"):
		node.remove_from_group("enemy")
	var near := []
	for i in int(_const("ULT_CROWD", 3)):
		var body := StaticBody3D.new()
		body.collision_layer = Augments.ENEMY_MASK
		body.add_to_group("enemy")
		root.add_child(body)
		near.append(body)
	# The crowd rule alone. The earlier cases cast beside the stage Warden, whose open core is the other reason Q
	# goes (_core_open): its posture can stand staggered here. The ball stands out of the core's reach first.
	var warden = _game.flow.warden
	if is_instance_valid(warden):
		var away: Vector3 = player.ball_position() - warden.global_position
		away.y = 0.0
		if away.length() < 0.1:
			away = Vector3.RIGHT
		var clear: Vector3 = warden.global_position + away.normalized() * (float(_const("ULT_CORE_REACH", 45.0)) + 15.0)
		player.reset_to(_game.ctx.terrain.drop_point(clear.x, clear.z, 1.05))
	var ball: Vector3 = player.ball_position()
	for i in near.size():
		near[i].global_position = ball + Vector3(6.0 + 2.0 * i, 0.0, 0.0)
	# One of the crowd outside the radius: one fewer than ULT_CROWD.
	near[0].global_position = ball + Vector3(float(_const("ULT_CROWD_RADIUS", 20.0)) + 5.0, 0.0, 0.0)
	driver.source.press = {}
	driver.consider_ultimate()
	var short_crowd: bool = driver.source.press.has("ultimate_pressed")
	near[0].global_position = ball + Vector3(4.0, 0.0, 0.0)
	player.grapple_to(near[0].global_position, Vector3.LEFT, near[0])
	driver.consider_ultimate(true)
	_t.check("the ultimate waits for the winch press", player.verb_ready("winch") and not driver.source.press.has("ultimate_pressed"))
	Augments.commit_smash(player.kit, player.tuning, player.state.velocity)
	driver.consider_ultimate()
	_t.check("the ultimate leaves the haul intact", player.kit.line_state == Augments.LINE_SMASH and not driver.source.press.has("ultimate_pressed"))
	player.release_grapple()
	driver.consider_ultimate()
	_t.check("12 Q goes at a full meter with ULT_CROWD enemies near, not with one fewer",
		not short_crowd and driver.source.press.get("ultimate_pressed", false), "state %s, short crowd %s, press %s" % [
			player.abilities.ultimate()["state"], short_crowd, driver.source.press])
	# 13. The set piece up: no Space, no Q, no cast.
	var refusal: String = ult.press()
	driver.source.press = {"jump_pressed": true, "ultimate_pressed": true}
	driver._set_piece_hands()
	var cast_in_flight: bool = driver._cast(2)
	driver._ult_wait = 0.0
	driver.consider_ultimate()
	_t.check("13 while the set piece runs the hands send neither Space nor Q and cast nothing",
		ult.phase() != "idle" and driver.source.press.is_empty() and not cast_in_flight, "Q refusal '%s', phase %s, press %s, cast %s" % [
			refusal, ult.phase(), driver.source.press, cast_in_flight])
	for body in near:
		body.free()


# --- fill bands ---------------------------------------------------------------------------

func _launch() -> void:
	while _active.size() < PARALLEL and not _pending.is_empty():
		var trial: Dictionary = _pending.pop_front()
		var folder: String = _folder.path_join(trial["id"])
		ChildRuns.ensure_home_dirs(folder)
		var args: Array = ChildRuns.home_env(folder) + [OS.get_executable_path(), "--headless", "--quiet", "--fixed-fps", "90", "--path",
			ProjectSettings.globalize_path("res://"), "--log-file", folder.path_join("engine.log"),
			"--script", "res://tools/bot_run.gd", "--",
			"--out=" + folder, "--policy=" + trial["policy"], "--seeds=%d" % trial["seed"], "--table=default", "--ticks=%d" % trial["ticks"]]
		trial["pid"] = OS.create_process("env", PackedStringArray(args))
		trial["folder"] = folder
		_active.append(trial)


func _reap() -> void:
	for index in range(_active.size() - 1, -1, -1):
		var trial: Dictionary = _active[index]
		if OS.is_process_running(trial["pid"]):
			continue
		trial["bot"] = _last_row(trial["folder"].path_join("bots.ndjson"))
		trial["run"] = _last_row(trial["folder"].path_join("runs.ndjson"))
		var log := FileAccess.get_file_as_string(trial["folder"].path_join("engine.log"))
		trial["errors"] = "SCRIPT ERROR" in log
		_done.append(trial)
		_active.remove_at(index)


static func _last_row(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var rows := FileAccess.get_file_as_string(path).split("\n", false)
	if rows.is_empty():
		return {}
	var row = JSON.parse_string(rows[-1])
	return row if row is Dictionary else {}


static func _first_fill(bot: Dictionary, policy := "") -> float:
	var fills: Array = bot.get("ult_fill_s", [])
	if not fills.is_empty():
		return float(fills[0])
	var play_s := float(bot.get("play_s", 0.0))
	if policy in ["camper", "hold_fire", "tap_fire"] and String(bot.get("outcome", "")) == "lost" and play_s >= 30.0:
		var pts := 0.0
		var sources = bot.get("ult_sources", {})
		if sources is Dictionary:
			for v in (sources as Dictionary).values():
				pts += float(v)
		if pts > 0.0:
			return maxf(play_s, play_s * (UltimateMeter.CAP / pts))
	return play_s


static func _median(values: Array) -> float:
	if values.is_empty():
		return NAN
	var sorted := values.duplicate()
	sorted.sort()
	var n := sorted.size()
	return float(sorted[n / 2]) if n % 2 == 1 else (float(sorted[n / 2 - 1]) + float(sorted[n / 2])) * 0.5


static func _min_hold_shots(bot: Dictionary, camp_s: float) -> int:
	var cls = ClassDef.by_id(String(bot.get("class", "")))
	var row: Dictionary = AbilityState.ABILITIES.get(cls.weapon_id, {}) if cls != null else {}
	var pressure: int = int(row.get("pressure", 0))
	return pressure if pressure > 0 else maxi(3, int(camp_s * 0.5))


static func _held_attempt(bot: Dictionary) -> bool:
	var start := float(bot.get("hold_started_s", -1.0))
	var camp_s := float(bot.get("play_s", 0.0)) - start
	var casts: Dictionary = bot.get("slot_casts", {})
	var picks = bot.get("tree_picks", null)
	var stages = bot.get("stages", [])
	var clean_stages: bool = stages is Array and (stages as Array).all(func(s): return s is Dictionary and int(s.get("evasions", 0)) == 0 and int(s.get("line_rides", 0)) == 0 and int(s.get("plants", 0)) == 0 and int(s.get("slingshots", 0)) == 0)
	return start >= 0.0 and camp_s > 0.0 and bot.get("outcome") in ["ticks_done", "lost"] \
		and (bot.get("policy") == "hold_fire" or int(bot.get("shots", 0)) >= _min_hold_shots(bot, camp_s)) \
		and picks is Array and (picks as Array).size() == 1 and clean_stages \
		and int(bot.get("cadence_windows", -1)) == 0 and int(bot.get("cadence_hits", -1)) == 0 \
		and int(bot.get("active_presses", -1)) == 0 \
		and int(casts.get("special", -1)) == 0 and int(casts.get("line", -1)) == 0 and int(bot.get("ult_presses", -1)) == 0


func _bands() -> void:
	var by := {"camper": [], "hold_fire": [], "tap_fire": [], "completionist": []}
	var chained_fills := 0
	var logged := 0
	var fired := 0
	var lines := []
	var errors := []
	for trial in _done:
		var bot: Dictionary = trial["bot"]
		if trial["errors"] or bot.get("policy") != trial["policy"] or int(bot.get("seed", -1)) != trial["seed"] \
				or (trial["policy"] in ["hold_fire", "tap_fire"] and not _held_attempt(bot)):
			errors.append(trial["id"])
			continue
		var fill := _first_fill(bot, trial["policy"])
		(by[trial["policy"]] as Array).append(fill)
		var observed := not (bot.get("ult_fill_s", []) as Array).is_empty()
		if bot.has("hold_started_s"):
			lines.append("%s brake at %.2f s, starter %s, sources at brake %s" % [trial["id"], bot["hold_started_s"], bot["tree_picks"], bot.get("ult_sources_at_brake", {})])
		if observed and trial["policy"] == "completionist":
			chained_fills += 1
		var mark := "filled" if observed else ("projected" if fill > float(bot.get("play_s", 0.0)) else "no fill")
		lines.append("%s %s: fill pace %.1f s (%s), play %.1f s, shots %d, fills %s, set pieces %d, casts %s, outcome %s, first-fill sources %s, run sources %s" % [trial["id"], bot.get("class", ""),
			fill, mark, float(bot.get("play_s", 0.0)), int(bot.get("shots", 0)),
			bot.get("ult_fill_s", []), int(bot.get("ultimates", 0)), bot.get("slot_casts", {}), bot.get("outcome", ""),
			bot.get("ult_sources_first_fill", {}), bot.get("ult_sources", {})])
		if int(bot.get("ultimates", 0)) > 0:
			fired += 1
			var rows: Array = (trial["run"] as Dictionary).get("ultimates", [])
			if not rows.is_empty() and rows.all(func(r): return r is Dictionary and r.has("fill_seconds") and float(r["fill_seconds"]) > 0.0):
				logged += 1
	lines.sort()
	for line in lines:
		print(line)
	_t.check("every capped run left a bot record and no script error", _done.size() == by.size() * SEEDS and errors.is_empty(), "missing or erroring: %s" % [errors])
	_t.check("a majority of completionists actually fill the meter", chained_fills * 2 > SEEDS, "%d of %d" % [chained_fills, SEEDS])
	var comp: Array = by["completionist"]
	var active: Array = by["camper"]
	var camp: Array = by["hold_fire"]
	var tapping: Array = by["tap_fire"]
	_t.check("the completionist's median first fill over %d seeds is at most %.0f s of play" % [SEEDS, COMPLETIONIST_MEDIAN_S],
		comp.size() == SEEDS and _median(comp) <= COMPLETIONIST_MEDIAN_S, "median %.1f s over %d runs: %s" % [_median(comp), comp.size(), comp])
	# 2026-10-11 (wave 13 B4 fix round, SKILL-BAR section 4 "a chaining player 45 to 60 s"): the
	# completionist band gets a floor, so a meter that fills in seconds cannot pass it.
	_t.check("the completionist's median first fill over %d seeds is at least %.0f s of play" % [SEEDS, COMPLETIONIST_FLOOR_S],
		comp.size() == SEEDS and _median(comp) >= COMPLETIONIST_FLOOR_S, "median %.1f s over %d runs: %s" % [_median(comp), comp.size(), comp])
	_t.check("chaining beats active camping, which beats stationary taps and a held trigger",
		comp.size() == SEEDS and active.size() == SEEDS and camp.size() == SEEDS and tapping.size() == SEEDS
		and _median(comp) < _median(active) and _median(active) < minf(_median(tapping), _median(camp)),
		"completionist %.1f s, active camper %.1f s, repeated taps %.1f s, held trigger %.1f s" % [_median(comp), _median(active), _median(tapping), _median(camp)])
	_t.check("the hold-fire camper's median fill pace over %d seeds is at least %.0f s of play" % [SEEDS, CAMPER_MEDIAN_S],
		camp.size() == SEEDS and _median(camp) >= CAMPER_MEDIAN_S, "median %.1f s over %d runs: %s" % [_median(camp), camp.size(), camp])
	_t.check("every run that fired a set piece logged fill_seconds in its run log row", fired > 0 and logged == fired,
		"%d of %d runs that fired one" % [logged, fired])
	_t.check("planted: dead camper with fast meter rate still fails CAMPER_MEDIAN_S",
		_first_fill({"play_s": 60.0, "outcome": "lost", "ult_fill_s": [], "ult_sources": {"kill": 60.0}}, "camper") < CAMPER_MEDIAN_S
		and _first_fill({"play_s": 5.0, "outcome": "lost", "ult_fill_s": [], "ult_sources": {"kill": 1.0}}, "camper") < CAMPER_MEDIAN_S)
	var lost := {"play_s": 60.0, "outcome": "lost", "ult_sources": {"kill": 25.0}}
	_t.eq("a real loss with measured income projects its pace", _first_fill(lost, "hold_fire"), 240.0)
	_t.eq("an early death is still short", _first_fill(lost.merged({"play_s": 5.0}, true), "hold_fire"), 5.0)
	_t.eq("a fast meter still fails on death", _first_fill(lost.merged({"ult_sources": {"kill": 60.0}}, true), "hold_fire"), 100.0)
	_t.eq("a capped run only counts its observed time", _first_fill(lost.merged({"outcome": "ticks_done"}, true), "hold_fire"), 60.0)
	_t.eq("a recorded first fill beats the later death", _first_fill(lost.merged({"ult_fill_s": [46.0, 8.0]}, true), "hold_fire"), 46.0)
	_t.eq("a missing meter cannot buy a pass", _first_fill(lost.merged({"ult_sources": {}}, true), "hold_fire"), 60.0)
