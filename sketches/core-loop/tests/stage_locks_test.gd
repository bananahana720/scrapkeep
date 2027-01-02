# PLANT --plant-shake -> [two about equally near: the lamp stays with one]
extends SceneTree
# smoke: solo timeout=300s fixed-fps=15
# guards: src/world/stage_locks.gd _has_left

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const WaveCross := preload("res://src/world/wave_cross.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Rows := preload("res://src/presentation/rows.gd")
const RunTier := preload("res://src/core/run_tier.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const ProbeUtil := preload("res://tools/alpha_gate/probe_util.gd")
const T := preload("res://tests/support/t.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")

# The racks between the canal and the Warden, in the order of the Dam's layout.
const DAM_ROAD_RACKS := ["ring_line", "ring_bend"]

var _t := T.new("stage_locks_test")
var _facts: Array = []
# The parts that reached their last line. A script error ends a part in the middle and the run goes
# on, so every part has to sign off here or the run is not a pass.
var _finished: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	_rows()
	_clocks()
	await _lock()
	await _relay_first()
	await _sentry()
	await _sentry_sent_home()
	await _breakaway()
	await _between_waves()
	await _skipped_when_engaged()
	for rack in DAM_ROAD_RACKS:
		await _mended_before_the_warden(rack)
	await _off()
	_t.eq("every part ran to its end", _finished,
		["rows", "clocks", "stops", "lock", "relay_first", "sentry", "sentry_sent_home", "breakaway", "between waves", "engaged", "mended ring_line", "mended ring_bend", "off"] as Array[String])
	quit(_t.verdict())


func _game():
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()
	_facts = []
	game.events.world_fact.connect(func(kind: String, at: Vector3): _facts.append({"kind": kind, "at": at}))
	game.flow.press_start()
	game.flow.choose_class(0)
	# Where a rack stands the gift hangs on it and no card asks for it. The card is for a map without one.
	game.build.racks.clear()
	for i in 8:
		await physics_frame
	return game


# Whether flow shows the start card to a played game (the scripted hand is a bot, whose card stays hidden).
func _card_as_played(game) -> bool:
	var bot: bool = game.bot_driven
	game.bot_driven = false
	game.flow.show_start_card()
	var up: bool = game.flow.start_card.showing()
	game.bot_driven = bot
	game.flow.show_start_card()
	return up


func _count(kind: String) -> int:
	return _facts.filter(func(f): return f["kind"] == kind).size()


func _rows() -> void:
	for map in ["park_dam", "park_flume"]:
		var row: Dictionary = LockRows.row(map)
		_t.check("%s has no crew gate" % map, not row.has("gate"))
		_t.check("%s lock lands in waves" % map, (row["lock"]["waves"] as Array).size() >= 2)
		for wave in row["lock"]["waves"]:
			for kind in wave:
				_t.check("%s lock kind %s is a director kind" % [map, kind], kind in preload("res://src/world/director.gd").KIND_NAMES)
			for kept_out in ["boom_tender", "mag_trapper", "plated_brute", "hooker", "jolt_layer"]:
				_t.check("%s keeps %s out of the crew" % [map, kept_out], not kept_out in wave)
		# Teach shell returns before the final sluice flap. Neither wave pins or tethers the ball.
		var late: Array = (row["lock"]["waves"] as Array).slice(-2)
		_t.check("%s second-last wave crosses two shell arcs" % map, late[0].count("lobber") == 2, str(late[0]))
		_t.check("%s last wave drops a sluice flap" % map, "ramp_flipper" in late[1], str(late[1]))
	_t.check("the Pit has a crew and an unknown park has none", LockRows.row("park_pit").has("lock") and LockRows.row("park_test").is_empty())
	for kind in ["yard_started", "arena_wave", "yard_won"]:
		var entry: Dictionary = EventKinds.world_row(kind)
		_t.check("%s has a WORLD_ROWS row" % kind, not entry.is_empty())
		var next := String(entry.get("sound_next", ""))
		_t.check("%s plays its own baked sound" % kind, SfxBank.has_recipe(next) and Rows.heard(entry) == next, next)
		_t.check("%s bakes audio" % kind, SfxBank.samples(next).size() > 1000)
	_finished.append("rows")


func _clocks() -> void:
	for hz in [60, 90, 120]:
		for seconds in [StageLocks.STOP_S, StageLocks.LEAVE_S]:
			var clock := StageLocks.CrewClock.new()
			var ticks := roundi(hz * (1.5 if seconds == StageLocks.STOP_S else 3.0))
			var early := false
			for tick in ticks - 1:
				early = clock.advance(1.0 / hz, true, seconds) or early
			clock.advance(1.0 / hz, false, seconds)
			for tick in ticks - 1:
				early = clock.advance(1.0 / hz, true, seconds) or early
			_t.check("%d Hz needs %.1f consecutive seconds" % [hz, seconds], not early and clock.advance(1.0 / hz, true, seconds))
	_finished.append("clocks")


func _stops(game) -> void:
	var locks = game.flow.gate
	var apron: Vector3 = game.flow.beacon.global_position + Vector3.FORWARD * 150.0
	var player = game.player
	player.reset_to(apron)
	player.state.grounded = false
	_t.check("air time never counts", not locks.crew_stop(apron))
	player.state.grounded = true
	player.state.velocity = Vector3.RIGHT * player.tuning.tier_cruise() * 0.34
	_t.check("a roll above one third cruise never counts", not locks.crew_stop(apron))
	player.state.velocity = Vector3.RIGHT * player.tuning.tier_cruise() * 0.32
	_t.check("a slow roll can count", locks.crew_stop(apron))
	_t.check("the approach starts inside the row distance", not locks.crew_stop(apron + Vector3.FORWARD * 80.0))
	_t.check("no crew in the tailwater tunnel", not locks.crew_stop(Vector3(-4, 0, 466)))
	player.kit.mounted = true
	_t.check("a mount keeps the crew away", not locks.crew_stop(apron))
	player.kit.mounted = false
	game.world.ride = RefCounted.new()
	_t.check("a stalled ride never counts", not locks.crew_stop(apron))
	game.world.ride = null
	var camp = game.world.activities.site("enemy_camp")
	camp.started = true
	_t.check("a live job takes priority", not locks.crew_stop(apron))
	camp.started = false
	_t.check("back on the apron the crew may land", locks.crew_stop(apron))
	if T.plant_active("--plant-break"):
		var nothing = null
		nothing.started = true
	_finished.append("stops")


# The Dam has no relay, so the Pit shows that a live relay outranks the crew.
func _relay_first() -> void:
	var game = await _game()
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 8:
		await physics_frame
	var locks = game.flow.gate
	var apron: Vector3 = game.flow.beacon.global_position + Vector3.FORWARD * 150.0
	var player = game.player
	player.reset_to(apron)
	player.state.grounded = true
	player.state.velocity = Vector3.RIGHT * player.tuning.tier_cruise() * 0.32
	_t.check("the Pit's crew may land on its apron", locks.crew_stop(apron))
	var relay = game.world.activities.site("hold_the_relay")
	if _t.check("the Pit has a relay", relay != null):
		relay.started = true
		_t.check("a live relay takes priority", not locks.crew_stop(apron))
		relay.started = false
		_t.check("the relay over, the Pit's crew may land again", locks.crew_stop(apron))
	game.free()
	await process_frame
	_finished.append("relay_first")


# Two of the crew about equally near: the lamp stays with one, and leaves it for one that is clearly nearer.
func _lamp_keeps_its_machine(game, crew: Array) -> void:
	if not _t.check("the first wave has two machines to choose from", crew.size() > 1):
		return
	var ball: Vector3 = game.player.shown_position()
	var stood: Array = crew.map(func(enemy): return enemy.global_position)
	for i in crew.size():
		crew[i].global_position = ball + Vector3(60.0 + i, 0.0, 0.0)
	var marks = game.hud.edge_markers
	var changes := 0
	var last = null
	var shake := 9.0 if "--plant-shake" in OS.get_cmdline_user_args() else 1.0
	for i in 60:
		crew[0].global_position = ball + Vector3(12.0 + (shake if i % 2 == 0 else -shake), 0.0, 0.0)
		crew[1].global_position = ball - Vector3(12.0, 0.0, 0.0)
		var side: bool = marks.targets()[0].at.x > ball.x
		changes += int(last != null and side != last)
		last = side
	_t.eq("two about equally near: the lamp stays with one", changes, 0)
	var other: Node3D = crew[1] if last else crew[0]
	other.global_position = ball + (other.global_position - ball) * 0.5
	_t.check("one clearly nearer takes the lamp", (marks.targets()[0].at.x > ball.x) != last)
	for i in crew.size():
		crew[i].global_position = stood[i]


func _lock() -> void:
	var game = await _game()
	var locks = game.flow.gate
	var row: Dictionary = LockRows.row("park_dam")["lock"]
	_t.eq("lock armed on entry", locks.lock_state, "armed")
	# W1-63, W1-77: stage 1's start pick waits for the yard, so the drop holds one thing.
	_t.check("the start pick waits for the yard", game.flow.start_pick_waits() and game.flow.start_pick_at_yard())
	_t.check("no start card over the drop", not _card_as_played(game))
	_stops(game)
	await _stop_in_yard(game, row)
	if not _t.eq("a stop brings the crew", locks.lock_state, "fighting"):
		game.free()
		return
	_t.check("the first crew's places are marked before anybody is there", locks.has_wave_marks() and locks.crew_alive().is_empty())
	_t.eq("the whistle for it plays", [_count("arena_wave"), _count("yard_started")], [1, 0])
	var crosses := _crosses(locks)
	var lead: int = await _landed(locks)
	_t.near("it lands 1.5 s later", float(lead) / Engine.physics_ticks_per_second, StageLocks.LEAD_S, 0.1)
	_t.check("each where a mark stood", locks.crew_alive().size() == crosses.size() and locks.crew_alive().all(func(enemy):
		return crosses.any(func(at: Vector3): return Vector2(at.x, at.z).distance_to(Vector2(enemy.global_position.x, enemy.global_position.z)) < 1.0)), str(crosses))
	_t.eq("the slam plays", _count("yard_started"), 1)
	var waves: Array = row["waves"]
	var crew: Array = locks.crew_alive()
	_t.eq("the first wave lands", crew.size(), (waves[0] as Array).size())
	_t.check("no fence surrounds the fight", locks.get_node_or_null("ArenaLockWall") == null)
	_t.check("objective names the yard", game.flow.objective_text().contains("Beat crew"), game.flow.objective_text())
	game.hud._process(0.0)
	_t.eq("the yard names the choice", [game.hud.objective_reading()["id"], game.hud.objective_reading()["words"]],
			["break_yard_crew", "Beat crew for a panel"])
	# PF-39 (w37 film 020-022): the row gave no count and nothing pointed at the crew. The plate's
	# bar fills as the crew goes down, over every wave, and the one edge marker is the crew member nearest.
	var held: Array = game.hud.edge_markers.targets()
	var ball: Vector3 = game.player.shown_position()
	var led: Array = crew.filter(func(enemy): return held.size() == 1 and enemy.global_position == held[0]["at"])
	_t.check("the only edge marker points at the crew member nearest, give or take a few metres",
		led.size() == 1 and led[0].global_position.distance_to(ball) <= locks.yard_crew(ball).global_position.distance_to(ball) + EdgeMarkers.CREW_GAIN_M, str(held))
	_lamp_keeps_its_machine(game, crew)
	_t.eq("the yard row's bar starts empty", game.hud.objective_reading()["progress"], 0.0)
	var crew_total := 0
	for wave in waves:
		crew_total += (wave as Array).size()
	_t.check("the bot hand goes for the crew", locks.yard_crew(game.player.shown_position()) in crew)
	var logged: int = game.build.kill_log.size()
	var dry: int = game.build.dropper.dry
	var panels: int = game.build.scrap.panel_count() + game.run.panels.size()
	game.player.set_frozen(true)
	for w in waves.size():
		for enemy in crew:
			game.ctx.spawner.strike(enemy, "ram", 1000000.0)
		for i in 3:
			await physics_frame
		if w + 1 < waves.size():
			_t.eq("wave %d down: the yard holds" % (w + 1), locks.lock_state, "fighting")
			if w == 0:
				game.hud._process(0.0)
				_t.near("one wave down fills the bar by its share of the crew", game.hud.objective_reading()["progress"], float((waves[0] as Array).size()) / crew_total)
			_t.eq("wave %d down: the next whistles in" % (w + 1), _count("arena_wave"), w + 2)
			# The gap runs on game time. The kill's hit stop can slow the rest of a frame that runs
			# several ticks (game.gd hit_stop), so a loaded box lands the wave a few ticks late:
			# wait for it, and check it lands no sooner than the gap and no later than one slowed frame after.
			var gap := int(ceil(float(row["wave_gap_s"]) * Engine.physics_ticks_per_second))
			var ticks := 3
			while locks.crew_alive().is_empty() and ticks < gap * 2:
				await physics_frame
				ticks += 1
			_t.check("wave %d waits out the gap" % (w + 2), ticks >= gap, "%d of %d ticks" % [ticks, gap])
			_t.check("wave %d lands within a frame of the gap" % (w + 2), ticks <= gap + 2 + Engine.max_physics_steps_per_frame,
					"%d of %d ticks" % [ticks, gap])
			crew = locks.crew_alive()
			_t.eq("wave %d lands" % (w + 2), crew.size(), (waves[w + 1] as Array).size())
	_t.eq("the last crew down ends the job", locks.lock_state, "spent")
	_t.check("won", locks.lock_won)
	_t.check("the yard's clear brings the start pick up", not game.flow.start_pick_waits() and _card_as_played(game))
	_t.eq("the bells play", _count("yard_won"), 1)
	game.hud._process(0.0)
	_t.check("the cleared yard hands the plate back", game.hud.objective_reading()["id"] != "break_yard_crew", game.hud.objective_reading()["id"])
	_t.check("the cleared yard shows its markers again", not game.hud.edge_markers.targets().is_empty())
	# Ruling af: the crew rolls no panels and the cleared yard pays one (build.gd yard_cleared).
	var since: Array = game.build.kill_log.slice(logged)
	var crew_kills := since.filter(func(k: Array): return k.size() > 6 and bool(k[6]))
	var crew_size := 0
	for wave in waves:
		crew_size += (wave as Array).size()
	_t.eq("every crew kill is logged as the yard's", crew_kills.size(), crew_size)
	_t.check("no crew kill drops a panel", crew_kills.all(func(k: Array): return not bool(k[5])))
	_t.eq("the cleared yard pays one panel", since.filter(func(k: Array): return String(k[1]) == "yard_clear" and bool(k[5])).size(), 1)
	# Pity moves only on kills outside the crew.
	var outside := since.filter(func(k: Array): return not (k.size() > 6 and bool(k[6])) and String(k[1]) != "yard_clear")
	var want := dry
	for k: Array in outside:
		want = 0 if bool(k[5]) else want + 1
	_t.check("the yard leaves pity alone", game.build.dropper.dry == want,
			"got %d, want %d; kills outside the crew: %s" % [game.build.dropper.dry, want, str(outside)])
	_t.eq("its panel lies in the field", game.build.scrap.panel_count() + game.run.panels.size(), panels + 1)
	game.free()
	await process_frame
	_finished.append("lock")


func _lobbers(game) -> Array:
	return game.get_tree().get_nodes_in_group("enemy").filter(func(e): return String(e.get("kind")) == "lobber" and not e.is_dead())


func _sentry() -> void:
	var game = await _game()
	var locks = game.flow.gate
	var row: Dictionary = LockRows.row("park_dam")["lock"]
	var sentry: Dictionary = row["sentry"]
	_t.eq("the dam's sentry is a lobber", sentry["kind"], "lobber")
	_t.check("the sentry lands before the crew arrives", float(sentry["within_m"]) > float(row["within_m"]))
	for enemy in game.get_tree().get_nodes_in_group("enemy"):
		if String(enemy.get("kind")) not in ["warden", "vault", ""]:
			enemy.queue_free()
	await physics_frame
	var warden: Vector3 = game.flow.warden.global_position
	var spot := warden + Vector3(0.0, 0.0, -float(sentry["within_m"]) + 10.0)
	var ground: Vector3 = game.ctx.terrain.drop_point(spot.x, spot.z, 1.0)
	game.player.reset_to(ground, Vector3.ZERO)
	for i in 6:
		await physics_frame
	var mark := _crosses(locks)
	var ball: Vector3 = game.player.shown_position()
	_t.check("its place is marked before it is there", mark.size() == 1 and _lobbers(game).is_empty(), str(mark))
	for i in ceili(StageLocks.LEAD_S * Engine.physics_ticks_per_second):
		await physics_frame
	var lobbers := _lobbers(game)
	_t.eq("one lobber lands", lobbers.size(), 1)
	_t.check("where the mark stood, and the mark is gone", lobbers.size() == 1 and mark.size() == 1 and _crosses(locks).is_empty()
			and Vector2(lobbers[0].global_position.x - mark[0].x, lobbers[0].global_position.z - mark[0].z).length() < 1.0)
	_t.eq("the yard is still armed", locks.lock_state, "armed")
	if lobbers.size() == 1:
		var at: Vector3 = lobbers[0].global_position
		var ahead := Vector3(warden.x - ball.x, 0.0, warden.z - ball.z).normalized().dot(Vector3(at.x - ball.x, 0.0, at.z - ball.z))
		_t.near("it stands ahead_m up the line to the warden", ahead, float(sentry["ahead_m"]), 3.0)
		_t.check("it is in shell range of the ball", Vector2(at.x - ball.x, at.z - ball.z).length() < 75.0)
		_t.check("it is no crew", not lobbers[0].has_meta("yard_crew"))
	var spot2 := warden + Vector3(0.0, 0.0, -float(sentry["within_m"]) + 30.0)
	game.player.reset_to(game.ctx.terrain.drop_point(spot2.x, spot2.z, 1.0), Vector3.ZERO)
	for i in ceili(StageLocks.LEAD_S * Engine.physics_ticks_per_second) + 6:
		await physics_frame
	_t.eq("it lands once", _lobbers(game).size(), lobbers.size())
	var spot3: Vector3 = game.flow.beacon.global_position + Vector3(0.0, 0.0, -float(row["within_m"]) + 50.0)
	game.player.reset_to(game.ctx.terrain.drop_point(spot3.x, spot3.z, 1.0), Vector3.ZERO)
	var waited := 0
	while locks.lock_state == "armed" and waited < 240:
		await physics_frame
		waited += 1
	await _landed(locks)
	_t.eq("the crew arrives", locks.lock_state, "fighting")
	_t.check("a distant sentry leaves as the crew arrives", lobbers.size() == 1 and not is_instance_valid(lobbers[0]))
	_t.eq("the crew is the first wave alone", locks.crew_alive().size(), (row["waves"][0] as Array).size())
	game.free()
	await process_frame
	_finished.append("sentry")


# A camp broken while the cross is up takes the guard's kind off the yard's row. The guard is on its way and still lands.
func _sentry_sent_home() -> void:
	var game = await _game()
	var locks = game.flow.gate
	var sentry: Dictionary = LockRows.row("park_dam")["lock"]["sentry"]
	for enemy in game.get_tree().get_nodes_in_group("enemy"):
		if String(enemy.get("kind")) not in ["warden", "vault", ""]:
			enemy.queue_free()
	await physics_frame
	var spot: Vector3 = game.flow.warden.global_position + Vector3(0.0, 0.0, -float(sentry["within_m"]) + 10.0)
	game.player.reset_to(game.ctx.terrain.drop_point(spot.x, spot.z, 1.0), Vector3.ZERO)
	for i in 6:
		await physics_frame
	var marked := _crosses(locks).size()
	locks.stand_down(String(sentry["kind"]))
	_t.check("its kind is off the row while the cross is up", marked == 1 and not locks.lock_row().has("sentry"))
	for i in ceili(StageLocks.LEAD_S * Engine.physics_ticks_per_second) + 6:
		await physics_frame
	_t.eq("the marked guard still lands", _lobbers(game).size(), 1)
	game.free()
	await process_frame
	_finished.append("sentry_sent_home")


func _enter_yard(game, row: Dictionary) -> void:
	await _stop_in_yard(game, row)
	await _landed(game.flow.gate)


# Waits for the crew to land and returns after how many ticks it did.
func _landed(locks) -> int:
	var ticks := 0
	while locks.lock_active() and locks.crew_alive().is_empty() and ticks < 400:
		await physics_frame
		ticks += 1
	return ticks


func _crosses(locks) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for marks in locks.get_children().filter(func(child): return child is WaveCross):
		for cross: Node3D in marks.get_children():
			out.append(cross.global_position)
	return out


func _stop_in_yard(game, row: Dictionary) -> void:
	# Land on the level apron below the slope where the fight can start.
	var beacon: Vector3 = game.flow.beacon.global_position
	var spot := beacon + Vector3(0.0, 0.0, -float(row["within_m"]) + 50.0)
	game.player.reset_to(game.ctx.terrain.drop_point(spot.x, spot.z, 1.0), Vector3.ZERO)
	for i in 240:
		if game.flow.gate.lock_state != "armed":
			break
		await physics_frame


func _breakaway() -> void:
	var game = await _game()
	var locks = game.flow.gate
	var promised: Array = locks.job_remaining()
	await _enter_yard(game, locks.lock_row())
	var crew: Array = locks.crew_alive()
	if not _t.check("a crew is fighting", locks.lock_active() and not crew.is_empty()):
		game.free()
		return
	var c: Vector3 = locks.lock_centre
	game.bot_driven = false
	game.workshop().armed = true
	game.player.reset_to(c + Vector3(32, 6, 0), Vector3.RIGHT * 15.0)
	for tick in 3:
		await physics_frame
	_t.check("a slow escape keeps its direction", game.player.state.velocity.x > 12.0)
	game.player.reset_to(c + Vector3(52, 5, 0))
	game.player.set_frozen(true)
	for tick in 2 * Engine.physics_ticks_per_second:
		await physics_frame
	_t.check("a short excursion keeps the fight", locks.lock_active())
	game.player.reset_to(c)
	await physics_frame
	game.player.reset_to(c + Vector3(52, 5, 0))
	for tick in 2 * Engine.physics_ticks_per_second:
		await physics_frame
	_t.check("coming back resets the away clock", locks.lock_active())
	for tick in 2 * Engine.physics_ticks_per_second:
		await physics_frame
	_t.check("leaving quietly ends the fight", not locks.yard_ahead() and not locks.lock_won and _count("yard_won") == 0 and locks.overtime.state == "")
	_t.eq("a crew left behind leaves the job open", locks.job_remaining(), promised)
	_t.check("survivors become ordinary enemies", crew.any(func(e): return is_instance_valid(e) and not e.is_dead()) and crew.all(func(e): return not is_instance_valid(e) or not e.has_meta("yard_crew")))
	var logged: int = game.build.kill_log.size()
	for enemy in crew:
		if is_instance_valid(enemy) and not enemy.is_dead():
			game.ctx.spawner.strike(enemy, "ram", 1000000.0)
	var since: Array = game.build.kill_log.slice(logged)
	_t.check("survivor kills use ordinary drops", not since.is_empty() and since.all(func(k): return k.size() < 7 or not k[6]))
	game.player.set_frozen(false)
	_t.check("the starter stays stowed through the jump", not paused and not game.flow.start_pick_open())
	if not paused:
		game.player.reset_to(game.ctx.terrain.drop_point(c.x, c.z, 1.0))
		for i in 9:
			await physics_frame
		_t.check("landing opens the three offers by itself, with no key held", paused and game.flow.start_pick_open() and game.flow.start_card.tiles().size() == 3)
	_t.check("taking the starter hands the game back", game.flow.take_start_pick(0) and not paused and not game.flow.start_pick_open())
	game.free()
	paused = false
	await process_frame
	_finished.append("breakaway")


# The ball is already out for a while at the last kill. It rolls straight on from there, turns as the next wave lands, and comes back as fast.
func _between_waves() -> void:
	var game: Game = await _game()
	var locks: StageLocks = game.flow.gate
	var player: PlayerBall = game.player
	await _enter_yard(game, locks.lock_row())
	var c: Vector3 = locks.lock_centre
	var hz := Engine.physics_ticks_per_second
	var out := StageLocks.LEAVE_M + 5.0
	player.set_frozen(true)
	player.reset_to(c + Vector3(out, 5.0, 0.0))
	for tick in roundi((StageLocks.LEAVE_S - 0.5) * hz):
		await physics_frame
	for enemy: Enemy in locks.crew_alive():
		var _harm := enemy.take_damage(1e9)
	var speed := 24.0
	var farthest := 0.0
	var outside := 0
	for tick in 20 * hz:
		if locks.crew_alive().is_empty() and speed > 0.0:
			out += speed / hz
		else:
			# Two seconds to turn round.
			speed = maxf(speed - 24.0 / hz, -24.0)
			out += speed / hz
		farthest = maxf(farthest, out)
		outside += int(out > StageLocks.LEAVE_M)
		player.reset_to(c + Vector3(out, 5.0, 0.0))
		await physics_frame
		if speed < 0.0 and out < 10.0 or not locks.lock_active():
			break
	var _ok := _t.check("a fast ball that turns as the next wave lands keeps the yard", locks.lock_active() and farthest > 70.0 and outside > StageLocks.LEAVE_S * hz,
		"%s, %.0f m out, %.1f s outside" % [locks.lock_state, farthest, float(outside) / hz])
	player.reset_to(c + Vector3(80.0, 5.0, 0.0))
	for tick in roundi((StageLocks.LEAVE_S + 0.5) * hz):
		await physics_frame
	_ok = _t.check("one that stays away from a crew that stands does not", not locks.yard_ahead(), locks.lock_state)
	game.free()
	paused = false
	await process_frame
	_finished.append("between waves")


func _skipped_when_engaged() -> void:
	var game = await _game()
	var warden = game.flow.warden
	var before: float = warden.posture()
	game.bot_driven = false
	game.workshop().armed = true
	var flashes := []
	game.flow.start_card.visibility_changed.connect(func(): flashes.append(game.flow.start_pick_open()))
	game.ctx.spawner.strike(warden, "ram", 400.0)
	_t.check("a ram without the water starts the fight and takes nothing", warden.chunks_left() == 3 and warden.posture() == before)
	var guard = warden.posture_model()
	guard.contact = true
	game.ctx.spawner.strike(warden, "ram", 400.0)
	guard.contact = false
	_t.check("the first ride's ram takes a piece without a crew", warden.chunks_left() == 2)
	_t.check("the Warden wakes without a yard or a card", game.flow.engaged() and not game.flow.gate.yard_ahead() and not game.flow.start_pick_open())
	game.player.intent.brake_held = true
	game.player.state.grounded = true
	game.player.state.velocity = Vector3.ZERO
	game.flow.show_start_card()
	_t.check("a stop in combat cannot open or take the pick", not game.flow.start_pick_open() and not game.flow.take_start_pick(0) and not true in flashes)
	game.player.intent.brake_held = false
	game.flow.unseal()
	game.player.state.grounded = false
	game.flow.physics_step(1.0 / Engine.physics_ticks_per_second)
	_t.check("an airborne exit keeps the pick waiting", game.flow.pick_waiting() and not game.flow.start_pick_open())
	game.player.state.grounded = true
	game.player.state.velocity = Vector3(12.0, 0.0, 0.0)
	game.flow.physics_step(1.0 / Engine.physics_ticks_per_second)
	_t.check("the Warden's fall is watched first, no choice opens over it", game.ctx.screen_busy.win_held() and not game.flow.start_pick_open())
	game.ctx.screen_busy.step(ScreenBusy.WIN_S)
	game.flow.physics_step(1.0 / Engine.physics_ticks_per_second)
	_t.check("rolling on the ground after the fight, the three choices open by themselves", game.flow.start_pick_open() and game.flow.start_card.tiles().size() == 3)
	_t.check("choose once", game.flow.take_start_pick(0) and not game.flow.take_start_pick(0))
	game.free()
	paused = false
	await process_frame
	# A profile with a harder rung open chooses its tier on the card at the drop, before the yard.
	game = await _game()
	game.ctx.profile.earn(RunTier.UNLOCK, 0.0)
	_t.check("a rung-holder's start pick (and tier) comes at the drop", game.flow.gate.yard_ahead() and not game.flow.start_pick_waits() and not game.flow.start_pick_at_yard())
	game.free()
	await process_frame
	_finished.append("engaged")


# A ball with 30 of 100 health is mended on the Dam's road before the Warden, even if it rolled past the gift.
# A rack stands on each way there, the open yard and the bend by the powerhouse, and each keeps that promise alone.
func _mended_before_the_warden(spot: String) -> void:
	var game = await _game()
	var racks = game.build.racks
	var run = game.run
	racks.lay_out(game.ctx.terrain, 1)
	var road: Array = racks.wares().filter(func(ware) -> bool: return ware["at"].z > 300.0)
	_t.eq("two racks stand on the ways to the Warden", road.size(), DAM_ROAD_RACKS.size())
	var at: Vector3 = road[DAM_ROAD_RACKS.find(spot)]["at"]
	var warden: Vector3 = game.flow.beacon.global_position
	_t.check("the ball reaches it before the Warden", at.z < warden.z - 40.0, "rack %s, Warden %s" % [at, warden])
	run.hp = run.max_hp * 0.3
	run.cogs = 150
	racks.step(at + Vector3(0.0, 1.0, -60.0), Vector3.ZERO, 0.0)
	var rack = racks.racks.back()
	_t.eq("the ball meets the rack it rolls to", rack.spot, spot)
	_t.check("a skipped gift hangs here first", rack.kind == HookRacks.GIFT and run.start_pick_pending())
	ProbeUtil.ram_hook(game, rack.hooks[0])
	var tick := 1.0 / Engine.physics_ticks_per_second
	var waited := 0.0
	while racks.racks.back().kind == HookRacks.GIFT and waited < 10.0:
		waited += tick
		racks.step(at + Vector3(0.0, 1.0, 30.0), Vector3.ZERO, tick)
	rack = racks.racks.back()
	var last = rack.hooks[-1]
	_t.check("then the repair comes down in its place", rack.kind != HookRacks.GIFT and last.row["kind"] == HookRacks.REPAIR, "%s after %.1f s" % [last.row["kind"], waited])
	while not last.open or last.hoist > 0.0:
		waited += tick
		if waited > 10.0:
			break
		racks.step(at + Vector3(0.0, 1.0, 30.0), Vector3.ZERO, tick)
	var before: float = run.hp / run.max_hp
	var purse: int = run.cogs
	ProbeUtil.ram_hook(game, last)
	_t.check("one hit mends a third of the hull", run.hp / run.max_hp > before + 0.3 and last.part == null,
		"%.2f to %.2f for %d cogs, %.1f s after the gift" % [before, run.hp / run.max_hp, purse - run.cogs, waited])
	game.free()
	await process_frame
	_finished.append("mended " + spot)


func _off() -> void:
	StageLocks.active = false
	var game = await _game()
	var locks = game.flow.gate
	_t.eq("off: no lock", locks.lock_state, "")
	_t.check("off: the start pick comes at the drop", not game.flow.start_pick_waits() and not game.flow.start_pick_at_yard())
	_t.check("off: the Warden spec has no gate", not game.flow.warden.spec.has("posture_gate"))
	StageLocks.active = true
	game.free()
	await process_frame
	_finished.append("off")
