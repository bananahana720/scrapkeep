extends SceneTree

const Util := preload("res://tools/alpha_gate/probe_util.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Game := preload("res://src/game.gd")
const Registry := preload("res://src/core/content_registry.gd")
const Achievements := preload("res://src/core/achievements.gd")
const Takes := preload("res://src/core/radio_takes.gd")
const Cache := preload("res://src/world/radio_cache.gd")
const Placement := preload("res://tools/radio_cache_spots.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const Tunes := preload("res://src/core/tune_rows.gd")
const Ear := preload("res://src/presentation/tune_ear.gd")
const Moments := preload("res://src/presentation/tune_moments.gd")
const Phase := preload("res://src/presentation/phase_music.gd")
const Credit := preload("res://src/presentation/music_credit.gd")
const Mix := preload("res://src/presentation/mix_rows.gd")
const Band := preload("res://src/presentation/ace_sequencer.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Director := preload("res://src/presentation/set_director.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const WakingAttacks := preload("res://src/boss/waking_attacks.gd")
const Mind := preload("res://src/boss/mind_attacks.gd")
const Trade := preload("res://src/world/trade_pockets.gd")
const Parts := preload("res://src/build/parts.gd")
const Practice := preload("res://tools/support/camp_practice.gd")
const PACKS := "res://assets/music_ace/"
const CREDIT := "Made with ACE Music (acemusic.ai)"
const PARKS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]
const ROAM := {1: "roam-spillway", 3: "roam-dig", 5: "roam-highdraft"}
const RATE := 44100

class Score:
	extends Audio

	func follow_phase() -> int:
		_follow_brindle()
		return _phase_music_done

	func minibosses() -> Dictionary:
		var ids := {}
		for moment in _moments:
			if moment.kind == "miniboss":
				ids[moment.key] = moment.id
		return ids


class ParkWins:
	extends "res://src/world/activities.gd"

	func complete() -> Dictionary:
		var spawn: Vector3 = ctx.terrain.spawn_point(1)
		var relay := _build("hold_the_relay", Vector2(spawn.x, spawn.z - 6.0))
		relay.started = true
		relay.relay.begin()
		relay.relay_wave_s = 100.0
		relay.relay_gap_s = 100.0
		_watch_relay(relay, relay.relay.rule["T"], relay.global_position)
		var altar := _build("ambush_altar", Vector2(130, 100))
		altar.started = true
		_watch_ambush(altar, altar.global_position, 0.0)
		return {"relay": relay.done or relay.pending_drop != Vector3.INF, "altar": altar.done}


class Chase:
	extends Node
	func music_state() -> Dictionary:
		return {"id": "brindle", "phase": 4, "held": false, "in_phase": 0.5, "phase_seconds": 2.0}

var results := []
var chill := {}
var facts := []
var camp_packs := []
var game
var audio
var bus
var hz := 60


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var slice := "all"
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--slice="):
			slice = arg.trim_prefix("--slice=")
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	var errors := Registry.validate(Registry.snapshot())
	if slice in ["all", "5.1A"]:
		_radio()
	if slice in ["all", "5.1B"]:
		var original := Rows.stem_dir
		var physics_rate := Engine.physics_ticks_per_second
		if not Rows.pack_on_disk(PACKS + "spillway/manifest.json"):
			var candidates: Array[String] = []
			var env_dir := OS.get_environment("SCRAPKEEP_STEM_DIR")
			if not env_dir.is_empty():
				candidates.append(env_dir)
			candidates.append(ProjectSettings.globalize_path(PACKS).rstrip("/"))
			for dir in candidates:
				if DirAccess.dir_exists_absolute(dir):
					Rows.stem_dir = dir
					break
		if not Rows.pack_on_disk(PACKS + "spillway/manifest.json"):
			errors.append("Real Ogg library unavailable")
		else:
			_packs()
			await _boot()
			_score()
			_titles()
			_game_audio()
			await _camp()
			await _start()
			_economy()
			game.player.reset_to(game.ctx.terrain.spawn_point(1))
			_champions()
			_events()
			_score()
			_bosses()
			_minibosses()
			_wardens()
			_exploration()
			_game_audio()
			_determinism()
			await _close()
			SimClock.reset_for_tests()
		Rows.stem_dir = original
		Engine.physics_ticks_per_second = physics_rate
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file == null or results.is_empty():
		quit(2)
		return
	file.store_string(JSON.stringify({"results": results, "registry_errors": errors}))
	file.close()
	quit()


func _record(id: String, key: String, checks: Dictionary, measurements := {}) -> void:
	var passed := not checks.is_empty() and checks.values().all(func(value): return value == true)
	results.append({"id": "P5-MUS-" + id, "probe_key": key, "passed": passed, "checks": checks.keys(), "detail": checks.merged(measurements)})


func _radio() -> void:
	var errors := Takes.validate(Takes.doc(), Achievements.bus_signals())
	var spots := Cache.spots()
	var missing := []
	var blocked := []
	var caches := {}
	var malformed := false
	for take in Takes.takes():
		var rule: Dictionary = take.found
		var stages: Array = rule.get("stage", [])
		match rule.on:
			"cache":
				caches[take.id] = rule.park
				var at = spots.get(take.id, [])
				if not (at is Array and at.size() == 3 and at.all(func(n): return (n is int or n is float) and is_finite(n))):
					missing.append(take.id)
					malformed = malformed or spots.has(take.id)
				elif not Placement.SPOTS.has(take.id) or Placement.SPOTS[take.id].stage != PARKS.find(rule.park) + 1:
					missing.append(take.id)
			"heard":
				if rule.tune in ["waking-final", "euro-mind-final", "euro-champion"]:
					blocked.append(take.id)
			"launched":
				if stages.size() == 1 and Takes.needed(rule) > 3:
					blocked.append(take.id)
			"event_ended":
				if stages.size() == 1 and int(stages[0]) == 2 and rule.get("where", {}).get("event_id", "") == "hold_the_relay":
					blocked.append(take.id)
	var parent := Node3D.new()
	root.add_child(parent)
	var spawned := {}
	if not malformed:
		for park in PARKS:
			for cache in Cache.spawn_for(park, func(_id): return false, parent, null, parent):
				if cache.global_position.is_finite():
					spawned[cache.take_id] = park
	parent.free()
	Cache.reset_for_tests()
	var signals := {}
	for row in [
		["take-flood-gates-submerged", "plunge_pool_flood", "passed", 1],
		["take-flood-gates-submerged", "slot_flash_flood", "passed", 1],
		["take-stampede-encore", "scrap_stampede", "won", 3],
		["take-stampede-encore", "ambush_altar", "won", 3],
		["take-squall-line", "dust_devils", "passed", 3],
		["take-cable-reach-bebop", "hold_the_relay", "won", 1],
		["take-relay-flip", "hold_the_relay", "won", 1],
		["take-shift-bell-holler", "ambush_altar", "won", 3]]:
		var rule: Dictionary = Takes.take(row[0]).found
		var args := {"event_id": row[1], "outcome": row[2]}
		var lost := {"event_id": row[1], "outcome": "lost"}
		if rule.on == "ambush_ended":
			args = {"device_id": row[1], "won": true, "at": Vector3.ZERO}
			lost = args.merged({"won": false}, true)
		elif rule.on == "milestone_won":
			args = {"event_id": row[1]}
		var stages := [1, 3, 4, 5, 6] if row[1] == "hold_the_relay" else [row[3]]
		var matched: bool = rule.on in ["event_ended", "ambush_ended", "milestone_won"] and stages.any(func(stage): return Takes.counts(rule, args, stage))
		if rule.on in ["event_ended", "ambush_ended"]:
			matched = matched and not stages.any(func(stage): return Takes.counts(rule, lost, stage))
		signals[row[0] + "/" + row[1]] = matched
	_record("02", "radio_cache_spots_and_catalogue_data", {
		"catalogue": errors.is_empty() and Takes.takes().size() == 81,
		"coordinates": missing.is_empty() and caches.size() == 19 and caches.get("take-brindles-bolero") == "park_flume",
		"spawned": spawned == caches and spawned.size() == 19, "reachable": blocked.is_empty(),
		"park_signals": not false in signals.values()},
		{"errors": errors, "missing": missing, "blocked": blocked, "count": spawned.size(), "matches": signals})


func _packs() -> void:
	var paths := Rows.ROWS.values().map(func(row): return row.ace_manifest)
	var dirs := DirAccess.get_directories_at(PACKS)
	var orphan := []
	var missing := []
	var played := []
	for dir in dirs:
		var manifest := PACKS + dir + "/manifest.json"
		if not manifest in paths and Rows.take_manifest(dir.replace("_", "-")) != manifest:
			orphan.append(dir)
		if not Rows.pack_on_disk(manifest):
			missing.append(dir)
		if dir in ["roam_spillway", "roam_dig", "roam_highdraft", "anthem_champion_heavy"]:
			var band := Band.new(manifest)
			if band.ready():
				band.start_level(0)
				var samples := band.render(4096)
				if Array(samples).any(func(sample): return sample != Vector2.ZERO):
					played.append(dir)
	_record("03", "zero_unreferenced_packs_and_ace_ready", {
		"complete": dirs.size() == 154 and missing.is_empty(), "registered": orphan.is_empty(), "decoded": played.size() == 4},
		{"directories": dirs.size(), "unreferenced": orphan, "missing": missing, "played": played, "stem_dir": Rows.stem_dir})


func _boot() -> void:
	SimClock.ticks = true
	seed(42)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.spawner = game.combat
	audio = game.presentation.audio
	bus = game.events
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)


# Title, stage and reset sequences own their bus so a simulated victory cannot
# write a run page or trigger a terrain rebuild during the sample clock.
func _score() -> void:
	bus = preload("res://src/core/game_events.gd").new()
	audio = Score.new()
	root.add_child(audio)
	game.ctx.events = bus
	audio.setup(game.ctx)
	game.ctx.events = game.events
	audio.set_process(false)
	audio.bake_now()
	audio.engine.set_parameter_source(func(): return {"speed": 0.0, "threat": 0.0, "approach": 0.0})
	audio.advance_music(0)


func _game_audio() -> void:
	audio.free()
	bus.free()
	audio = game.presentation.audio
	bus = game.events


func _close() -> void:
	game.queue_free()
	await process_frame
	await process_frame
	await process_frame
	Phase.reset_for_tests()
	Credit.reset_for_tests()
	Takes.reset_for_tests()
	Band.reset_for_tests()
	Audio.reset_for_tests()


func _start() -> void:
	game.flow.launch_from_title(game.flow.classes[0])
	await process_frame
	await physics_frame
	await process_frame
	game.player.set_frozen(true)
	game.run.mass = 100.0
	_pump(3.0)


# Fractional frames at 120 Hz alternate between 367 and 368 samples.
func _pump(seconds: float) -> void:
	audio.advance_music(0)
	var frames := roundi(seconds * RATE)
	for tick in ceili(seconds * hz):
		var start := roundi(float(tick) * RATE / hz)
		audio.advance_music(mini(frames, roundi(float(tick + 1) * RATE / hz)) - start)


func _pack() -> String:
	return audio.music_state().pack


func _stage(stage: int, retry := false) -> void:
	game.run.stage = stage
	bus.stage_entered.emit(stage, retry)
	_pump(3.0)


func _fourth(phase: int) -> bool:
	return phase == 4


func _credited(line: String) -> bool:
	return line == CREDIT


func _build_played(plan: Dictionary) -> bool:
	return not plan.is_empty() and plan.loop_at - plan.at == 4 * audio.ace.grid_bar


func _bosses() -> void:
	var floors := Floors.new()
	floors.on_posture(1)
	var checks := {
		"waking": floors.music_phase() == 4 and WakingAttacks.anthem_phase(4) == 4 and floors.anthem_bpm_delta() >= 0,
		"mind": _fourth(Mind.anthem_phase(4)) and Mind.anthem_bpm_delta(4) >= 0 and Mind.anthem_phase_name(4) != "" and Mind.finale_lift_semitones(4) == 2,
		"mix": Mix.resolve("boss", false, "brindle", 4, false, true) == "boss_4" and Mix.STATES.has("boss_4")}
	var detail := {"waking_phase": floors.music_phase(), "mind_phase": Mind.anthem_phase(4), "shattered": floors.shattered}
	for boss in ["brindle", "waking", "mind"]:
		var anthem: String = "anthem-" + boss
		checks[boss + "_entry"] = Phase.entry_track(boss, Phase.available) == anthem
		for skip in [false, true]:
			_stage(1)
			audio.engine.force_track(boss, 0, "1")
			var second: Dictionary = audio.phase_music(2, true)
			_pump(2.0)
			var builds := _build_played(second)
			var heavy := _pack()
			var continuous := true
			if not skip:
				var third: Dictionary = audio.phase_music(3, true)
				_pump(3.0)
				builds = builds and _build_played(third)
				var origin: int = audio.ace.origin
				continuous = _pack() == anthem + "-heavier"
				audio.phase_music(4, true)
				_pump(2.0)
				continuous = continuous and origin == audio.ace.origin
			else:
				var fourth: Dictionary = audio.phase_music(4, true)
				_pump(3.0)
				builds = builds and _build_played(fourth)
			checks[boss + ("_skip" if skip else "_continuous")] = builds and heavy == anthem + "-heavy" and _pack() == anthem + "-heavier" and continuous
		audio.engine.force_track(boss, 0, "3")
		audio.engine.set_boss_state(boss + ":4")
		_pump(3.0)
		detail[boss + "_section"] = audio.engine.section
		checks[boss + "_four"] = audio.engine.section == "4"
	_stage(1)
	audio.engine.force_track("brindle", 0, "3")
	audio.phase_music(3, true)
	var original = game.ctx.boss
	var chase := Chase.new()
	game.ctx.boss = chase
	detail["followed"] = audio.follow_phase()
	checks["chase"] = detail.followed == 4
	game.ctx.boss = original
	chase.free()
	_record("04", "colossal_boss_four_phase_breakaway", checks, detail)


func _champions() -> void:
	audio.engine.set_parameter_source(func(): return {"speed": 0.0, "threat": 0.0, "approach": 0.0})
	var checks := {}
	var detail := {}
	var spawned := []
	var observe := func(enemy, kind):
		if kind == "chaser":
			spawned.append(enemy)
	bus.enemy_spawned.connect(observe)
	for overtime in [false, true]:
		_stage(1)
		if overtime:
			bus.world_fact.emit("overtime_rung", Vector3.ZERO)
		var key := "overtime" if overtime else "normal"
		var at: Vector3 = game.player.shown_position()
		spawned.clear()
		var bar: int = audio.engine.next_bar()
		audio.reset_cue_log()
		game.world.director.request_arrivals("chaser", 1, Vector2(at.x, at.z), Vector2.UP, "stamp")
		for i in 180:
			game.world.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
			if not spawned.is_empty():
				break
		var scheduled: bool = audio.cue_log.any(func(c): return c[1] == "champion-hype" and c[3] == bar)
		_pump(2.0)
		detail[key + "_opening"] = _pack()
		checks[key + "_hype"] = scheduled and _pack() == "champion-hype"
		var affixed := false
		if not spawned.is_empty():
			var enemy = spawned[0]
			affixed = enemy.has_meta("elite_affix") or (enemy.get("affix") is Dictionary and not enemy.affix.is_empty())
			enemy.hp = enemy.max_hp * 0.3
			for tick in 8:
				audio.notification(Node.NOTIFICATION_PROCESS)
			_pump(3.0)
		checks[key + "_promoted"] = affixed and game.world.director.run_tier() == 0
		checks[key + "_final"] = _pack() == ("anthem-champion-heavy" if overtime else "anthem-champion")
		detail[key + "_ending"] = _pack()
	bus.enemy_spawned.disconnect(observe)
	_record("05", "champion_default_spawn_and_overtime_heavy", checks, detail)


func _minibosses() -> void:
	_stage(1)
	var checks := {}
	var observed := {}
	var enemies := {}
	for kind in ["rogue_crane", "miniboss", "rogue_skip", "rogue_tender"]:
		var enemy := Node3D.new()
		root.add_child(enemy)
		enemies[kind] = enemy
		bus.enemy_spawned.emit(enemy, kind)
	var targets := {"rogue_crane": "anthem-gate-crane-dancehall", "miniboss": "miniboss-heavy", "rogue_skip": "anthem-haul-skip-heavy", "rogue_tender": "anthem-cable-tender-heavy"}
	for kind in targets:
		bus.fight_phase_changed.emit(kind, 2, 2)
		var ids: Dictionary = audio.minibosses()
		observed[kind] = ids.get(str(enemies[kind].get_instance_id()))
		checks[kind] = observed[kind] == targets[kind]
		if kind == "rogue_crane":
			observed["other"] = ids.get(str(enemies.miniboss.get_instance_id()))
			checks["isolated"] = observed.other == "miniboss"
	for enemy in enemies.values():
		enemy.free()
	observed["credit_line"] = Credit.line(Credit.of_track("miniboss"))
	checks["credit"] = _credited(observed.credit_line) and Credit.manifest_of_track("miniboss").ends_with("music_ace/miniboss/manifest.json")
	var spun: bool = audio.spin("miniboss")
	_pump(2.0)
	observed["spin_pack"] = _pack()
	checks["ace"] = spun and audio.ace_playing() and _pack() == "miniboss"
	audio.stop_spin()
	_record("06", "miniboss_isolation_and_ace_credit", checks, observed)


func _combat_pack(flat: bool, clips: int, stage_pack: bool, fighting: bool) -> bool:
	return not flat and clips == 8 and stage_pack and fighting


func _handoff(stage: int, restore := true) -> Dictionary:
	var before := _pack()
	var bar: int = audio.engine.next_bar()
	bus.warden_engaged.emit(stage)
	_pump(0.0)
	var queued: int = audio.ace.pending.get("at", -1)
	var fight := false
	var section := ""
	for i in 16:
		_pump(0.5)
		if audio.ace.mode == "warden" and audio.ace.section not in ["", "calm", "travel", "pivot", "main"]:
			fight = true
			section = audio.ace.section
	var required: String = Rows.resolve(stage, "", game.ctx.stages).ace_manifest
	var combat := _combat_pack(audio.ace.flat, audio.ace.clips.size(), audio.ace_playing() and audio.ace_manifest == required, fight)
	var on_bar: bool = queued == bar or audio.ace.origin == bar
	var during := _pack()
	var band = audio.ace
	var mark: int = band.events_log.size()
	bus.beacon_unsealed.emit(stage)
	var restored := false
	if restore and combat:
		for i in 32 * hz:
			var frames := roundi(float(i + 1) * RATE / hz) - roundi(float(i) * RATE / hz)
			audio.advance_music(frames)
			audio.notification(Node.NOTIFICATION_PROCESS)
			if audio.ace != band:
				break
		var cadence: Array = band.events_log.slice(mark)
		var releases := cadence.filter(func(event): return event[0] == "release" and event[2] == "home")
		if not releases.is_empty() and audio.ace != band:
			var at: int = audio.ace.pending.get("at", audio.ace.origin)
			restored = at in [releases[0][1], releases[0][1] + band.grid_bar]
	_pump(2.0)
	return {"before": before, "combat": combat, "during": during, "section": section, "on_bar": on_bar, "restored_on_bar": restored, "bar": bar, "queued": queued, "after": _pack()}


func _wardens() -> void:
	var checks := {}
	var paths := {}
	for bed in ["modifier-curse", "modifier-par", "secret-dig-dub", "secret-highdraft-rain", "roam-dig"]:
		var stage: int = {"secret-dig-dub": 4, "secret-highdraft-rain": 5, "roam-dig": 3}.get(bed, 1)
		game.build.clock.begin_run({"par": true} if bed == "modifier-par" else {})
		if bed == "modifier-curse":
			game.run.add_curse("keeper", 1, "custom")
			game.build.sync_curses()
		audio.set_remixes({Rows.zone_id(stage, game.ctx.stages): bed} if bed.begins_with("secret") else {})
		_stage(stage, bed == "roam-dig")
		var trip := _handoff(stage)
		paths[bed] = trip
		checks[bed] = trip.before == bed and trip.combat and trip.on_bar and trip.restored_on_bar and trip.after == bed
		if bed == "modifier-curse":
			game.run.clear_curses()
			game.build.sync_curses()
	audio.set_remixes({})
	_stage(1)
	var pinned: bool = audio.radio_play("title", "title", true)
	_pump(2.0)
	bus.warden_engaged.emit(1)
	_pump(3.0)
	checks["pin"] = pinned and audio.radio_pinned and _pack() == "title"
	audio.radio_release()
	_record("07", "warden_combat_handoff_all_runs", checks, {"paths": paths})


func _energy() -> float:
	var room: Dictionary = audio.set_room(audio.engine.clock)
	for key in ["speed", "chain", "pressure", "threat", "approach", "heat", "fight"]:
		room.erase(key)
	return Director.room_energy(room)


func _events() -> void:
	_stage(1)
	var checks := {}
	var heard := {}
	for row in [["plunge_pool_flood", "flood"], ["slot_flash_flood", "flood"], ["dust_devils", "dust-squall"],
			["scrap_stampede", "scrap-stampede"], ["ambush_altar", "scrap-stampede"], ["hauler_bounty", "scrap-stampede"],
			["hold_the_relay", "hold-relay"], ["surge_run", "surge-run"], ["round_arena", "arena"]]:
		var id: String = row[0]
		bus.event_started.emit(id)
		if id == "round_arena":
			audio.activity_cue(id, "telegraph")
		heard[id] = audio.level_tune(1)
		checks[id] = heard[id] == "event-" + row[1]
		bus.event_ended.emit(id, "won")
		audio.activity_cue(id, "end")
	var wins := []
	bus.milestone_won.connect(func(id): wins.append(id))
	bus.ambush_ended.connect(func(_device, won, _at):
		if won:
			wins.append("ambush"))
	var acts := ParkWins.new()
	game.add_child(acts)
	acts.ctx = game.ctx
	var completed := acts.complete()
	acts.free()
	checks["milestone"] = completed.relay and "hold_the_relay" in wins
	checks["ambush"] = completed.altar and "ambush" in wins
	heard["completed"] = completed
	heard["wins"] = wins
	var signed := Trade.sign_overtime_contract(game.run)
	for tick in 8:
		audio.notification(Node.NOTIFICATION_PROCESS)
	_pump(3.0)
	heard["contract"] = _pack()
	var settled := Trade.settle_overtime_contract(game.run, game.run.stage_time)
	for tick in 8:
		audio.notification(Node.NOTIFICATION_PROCESS)
	_pump(3.0)
	checks["contract_cycle"] = signed.ok and settled.ok
	checks["par"] = heard.contract == "modifier-par" and _pack() != "modifier-par"
	var energy := [_energy()]
	for i in 3:
		bus.world_fact.emit("overtime_rung", Vector3.ZERO)
		energy.append(_energy())
	checks["rings"] = energy[0] < energy[1] and energy[1] < energy[2] and energy[2] < energy[3]
	_record("08", "park_events_detours_par_and_overtime_rings", checks, {"energy": energy, "heard": heard})


func _faders() -> bool:
	if not audio.ace_playing() or audio.ace.mode != "level" or audio.ace.section not in ["calm", "travel"]:
		return false
	var gains := []
	var lead := []
	for speed in [0.0, 1.0]:
		audio.ace.commit_parameters(audio.ace.clock, {"threat": 0.2, "speed": speed, "chain": speed}, false, false, "bar")
		audio.advance_music(128)
		gains.append(audio.ace.parameter_gain("drums"))
		lead.append(audio.ace.parameter_gain("other"))
	return gains[0] < gains[1] and lead[0] < lead[1]


func _exploration() -> void:
	var checks := {}
	var trips := {}
	for rate in [60, 90, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		for stage in ROAM:
			var key := "%s_%d" % [ROAM[stage], hz]
			_stage(stage)
			var trip := _handoff(stage)
			checks[key + "_open"] = trip.after == ROAM[stage] and trip.restored_on_bar and _faders()
			_stage(stage, true)
			var alternate := _handoff(stage, false)
			checks[key + "_retry"] = alternate.before == ROAM[stage] and alternate.combat and alternate.on_bar
			trips[key] = [trip.after, alternate.before, alternate.during, alternate.on_bar]
	var landmarks := []
	for id in Moments.TUNES:
		if not id.begins_with("landmark-"):
			continue
		if Moments.landmark_tune(Moments.TUNES[id].key) == id and Moments.landmark_holds(0.8, false, false) and Moments.landmark_holds(0.75, true, false) and not Moments.landmark_holds(0.69, true, false) and not Moments.landmark_holds(0.8, true, true):
			landmarks.append(id)
	checks["landmarks"] = landmarks.size() == 6
	_record("09", "exploring_roam_packs_and_landmarks", checks, {"trips": trips, "holds": landmarks.size()})


func _heard() -> String:
	return Ear.new().listen(Tunes.key_of(audio.music_state()), Ear.HOLD)


func _titles() -> void:
	_pump(3.0)
	var visits := [_pack()]
	var checks := {"boot": audio.title_now() == "title-a" and _pack() == "title-a" and not _heard().is_empty()}
	audio.title_theme("B")
	_pump(3.0)
	visits.append(_pack())
	checks["showcase"] = _pack() == "title-b" and not _heard().is_empty()
	bus.run_ended.emit(true)
	_pump(8.0)
	visits.append(_pack())
	checks["summary"] = _pack() == "summary" and not _heard().is_empty()
	for visit in 5:
		bus.flow_changed.emit("title")
		audio.title_theme("A")
		_pump(3.0)
		visits.append(_pack())
		if visit == 0:
			checks["victory"] = _pack() == "title-c" and not _heard().is_empty()
		if _pack() == "title" and _heard() == "title":
			break
		bus.flow_changed.emit("play")
	checks["lights_on"] = _pack() == "title" and _heard() == "title"
	_record("10", "chill_title_and_summary_repertoire", checks, {"visits": visits})


func _put(at: Vector3) -> void:
	game.player.reset_to(at)
	await physics_frame
	await physics_frame
	await physics_frame
	audio.notification(Node.NOTIFICATION_PROCESS)
	_pump(2.5)


func _camp() -> void:
	bus.world_fact.connect(func(kind, _at): facts.append(kind))
	bus.activity_done.connect(func(id, _at): facts.append(id))
	game.ctx.profile.earn(preload("res://src/core/secrets.gd").UNLOCK, 1.0)
	bus.flow_changed.emit("title")
	var hub = game.camp_hub
	hub.ensure_built()
	# The time trial and the ring are off Camp's map. Their music is kept, so they stand here for it.
	Practice.stand(hub)
	var trial = Practice.stand_trial(hub)
	game.screens.toggle_camp()
	for tick in 600:
		if hub.walking:
			break
		await physics_frame
	chill["walk_began_in_600_ticks"] = hub.walking
	if not hub.walking:
		return
	await _put(hub.spawn_position())
	chill["yard"] = hub.walking and _pack() == "camp"
	camp_packs.append(_pack())
	var track = hub.piece(trial.TRACK)
	var line: Vector3 = hub.socket(trial.TRACK, "start").origin
	var behind: Vector3 = track.global_basis.z
	await _put(line + behind * trial.STAGE_BEHIND)
	var armed_bar: int = audio.engine.next_bar()
	trial.arm()
	await _put(line + behind * trial.STAGE_BEHIND)
	var start_bar: int = audio.engine.next_bar()
	await _put(line - behind)
	_pump(3.0)
	chill["course"] = _pack() == "camp-course" and audio.ace.events_log.any(func(event): return event[0] == "enter" and event[1] in [armed_bar, start_bar])
	camp_packs.append(_pack())
	for i in trial.CHECKPOINTS:
		trial.run.tick(4.0)
		trial.run.checkpoint(i)
	await _put(line + behind)
	await _put(line - behind)
	chill["completed"] = not trial.last_result.is_empty()
	trial.abort()
	chill["lap"] = "movement_course" in facts
	await _put(hub.piece("camp_sandbox_yard").global_position + Vector3.UP * 1.5)
	var ring = hub.root.get_node("CampRing")
	ring.begin()
	_pump(3.0)
	chill["wave"] = ring.running()
	chill["arena"] = ring.running() and _pack() == "event-arena"
	camp_packs.append(_pack())
	ring.stop()
	var bench: Vector3 = hub.zone_position("spil9")
	await _put(bench)
	camp_packs.append(_pack())
	var shop := _pack() == "moss-shop"
	await _put(bench + Vector3.RIGHT * (hub.ZONE_RADIUS + 0.1))
	chill["bench"] = shop and _pack() == "moss-shop"
	await _put(hub.spawn_position())
	chill["exit"] = _pack() == "camp"
	await _put(hub.zone_position("jukebox"))
	chill["stall"] = _pack() == "moss-shop"
	var pressed: bool = hub.press_station("jukebox")
	chill["pressed"] = pressed
	_pump(3.0)
	camp_packs.append(_pack())
	chill["jukebox"] = pressed and "bay_jukebox" in facts and _pack() == "secret-after-hours"
	if pressed:
		game.screens.toggle_jukebox()
	if hub.walking:
		game.screens.toggle_camp()


func _counter(at: Vector3) -> bool:
	var velocity := Vector3(7, 0, 2)
	game.player.reset_to(at, velocity)
	game.world.interact.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
	game.world.activities.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
	for tick in 8:
		audio.notification(Node.NOTIFICATION_PROCESS)
	_pump(3.0)
	chill["momentum"] = chill.get("momentum", true) and game.player.state.velocity == velocity
	return audio.ace.in_bay and audio.engine.lounge and _heard() == "lounge"


func _economy() -> void:
	chill["wired"] = Moments.UNWIRED.is_empty() and Moments.PARTLY_WIRED.is_empty()
	var acts = game.world.activities
	acts.finish_build()
	game.run.add_cogs(1000)
	for id in Parts.rows().keys().slice(0, 3):
		game.run.add_part(id, "probe")
	var velocity := Vector3(8, 0, 1)
	game.player.set_velocity_now(velocity)
	var rack = Util.hang_rack(game)
	var held: int = game.run.parts.size()
	Util.ram_hook(game, rack.hooks[0], 8.0)
	var committed: bool = game.run.parts.size() > held
	game.player.set_velocity_now(velocity)
	_pump(3.0)
	chill["rolling"] = committed and game.player.state.velocity == velocity
	chill["forge"] = "fabricator_used" in facts and _pack() == "fabricator"
	var counters := []
	for run_seed in [0, 1]:
		game.run.trade_memory = Trade.memory()
		game.run.run_seed = run_seed
		game.run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
		_stage(1)
		acts.finish_build()
		for site in acts.sites:
			counters.append_array(site.trade_devices)
		if not counters.is_empty():
			break
	chill["trade"] = not counters.is_empty()
	if not counters.is_empty():
		var counter = counters[0]
		var at: Vector3 = counter.reach_point()
		chill["lounge"] = _counter(at)
		chill["hold"] = _counter(at + Vector3.FORWARD * (preload("res://src/world/interactables.gd").REACH + 0.1))
		chill["leave"] = not _counter(at + Vector3.FORWARD * 40.0)
		_counter(at)
		bus.warden_engaged.emit(1)
		for tick in 8:
			audio.notification(Node.NOTIFICATION_PROCESS)
		_pump(3.0)
		chill["suppressed"] = not audio.ace.in_bay and not audio.engine.lounge
	_record("11", "chill_camp_hub_and_hybrid_economy_breathers", chill, {"camp_packs": camp_packs, "facts": facts.duplicate(), "committed": committed})


func _snapshot() -> Dictionary:
	return {"stage": _pack(), "room": _energy(), "camp": audio.camp_open, "lounge": audio.engine.lounge or audio.ace.in_bay,
		"moment": audio.moment_live(), "phase": Phase.entry_track("mind", Phase.available), "event": Moments.event_tune("hold_the_relay"),
		"credit": Credit.line(Credit.of_track("miniboss")), "radio": Takes.take_ids()}


func _determinism() -> void:
	var checks := {}
	var reference := {}
	var states := []
	var rates := [60, 90, 120]
	seed(42)
	rates.shuffle()
	for rate in rates:
		Audio.reset_for_tests()
		Phase.reset_for_tests()
		Credit.reset_for_tests()
		Takes.reset_for_tests()
		hz = rate
		Engine.physics_ticks_per_second = hz
		var moments: Script = Moments
		if moments.has_method("reset_for_tests"):
			moments.call("reset_for_tests")
		_score()
		bus.run_started.emit(game.run.class_id())
		_stage(1)
		var fresh := _snapshot()
		if reference.is_empty():
			reference = fresh
		_stage(3, true)
		var alternate := _pack()
		bus.world_fact.emit("overtime_rung", Vector3.ZERO)
		var raised := _energy()
		audio.camp_theme(true)
		audio.engine.set_lounge(true)
		audio.ace.set_bay(true)
		bus.run_started.emit(game.run.class_id())
		_stage(1)
		var second := _snapshot()
		states.append([hz, alternate, raised, second.stage, second.room, second.camp, second.lounge])
		checks["reset_%d" % hz] = fresh == reference and fresh == second and not second.camp and not second.lounge and second.room == 0
		checks["activated_%d" % hz] = raised > fresh.room and alternate == "roam-dig"
		_game_audio()
	var original := Rows.stem_dir
	var good := Rows.pack_on_disk(PACKS + "spillway/manifest.json")
	Rows.stem_dir = "user://absent"
	checks["missing_stem"] = good and not Rows.pack_on_disk(PACKS + "spillway/manifest.json")
	Rows.stem_dir = original
	var floors := Floors.new()
	checks["clamp"] = not _fourth(Mind.anthem_phase(3)) and not _fourth(floors.music_phase())
	floors.on_posture(1)
	checks["live_phase"] = _fourth(Mind.anthem_phase(4)) and _fourth(floors.music_phase())
	_score()
	_stage(1)
	game.build.clock.begin_run({"par": true})
	_stage(1)
	var trip := _handoff(1, false)
	game.build.clock.begin_run({})
	_game_audio()
	checks["live_warden"] = trip.before == "modifier-par" and trip.combat
	var stage_band := Band.new(PACKS + "spillway/manifest.json")
	var flat_band := Band.new(PACKS + "modifier_par/manifest.json")
	checks["flat"] = _combat_pack(stage_band.flat, stage_band.clips.size(), true, true) and not _combat_pack(flat_band.flat, flat_band.clips.size(), true, true)
	var line := Credit.line(Credit.of_track("miniboss"))
	checks["live_credit"] = _credited(line)
	checks["empty_credit"] = _credited(Credit.line(Credit.of_manifest(PACKS + "miniboss/manifest.json"))) and not _credited(Credit.line(Credit.of_manifest(PACKS + "camp/manifest.json")))
	_record("12", "shuffle_multiclock_determinism_and_planted_faults", checks, {"states": states})
