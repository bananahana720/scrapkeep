extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Interact := preload("res://src/world/interact.gd")
const Objectives := preload("res://src/core/objectives.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")


var _t := T.new("tom_transitions_test")
var _game
var _source := Intent.Scripted.new()
var _saved_device := "key"
var _ended: Array = []
var _verb_fails: Array = []


func _initialize() -> void:
	_saved_device = Glyphs.device
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _physics(count: int) -> void:
	for i in count:
		await physics_frame


func _step_hud(hud, seconds: float) -> void:
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var spent := 0.0
	while spent < seconds:
		hud._step_toast(dt)
		spent += dt


func _dismiss_launch_card(hud) -> void:
	if hud.launch_card != null:
		hud.launch_card.visible = false
	hud.clear_toasts()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null or _game.world == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _physics(4)
	await _frames(2)
	_game.player.source = _source
	_game.player.set_frozen(true)
	var hud = _game.hud
	_dismiss_launch_card(hud)

	_game.events.event_ended.connect(func(id: String, outcome: String): _ended.append([id, outcome]))
	_game.events.verb_failed.connect(func(verb: String, reason: String, _at: Vector3): _verb_fails.append([verb, reason]))

	_check_ability_reasons(hud)
	await _check_timed_objective_expiry(hud)
	await _check_mend_ward_refusal(hud)
	await _check_retiring_cues(hud)

	Glyphs.device = _saved_device
	_game.queue_free()
	await _frames(2)
	quit(_t.verdict())


func _check_ability_reasons(hud) -> void:
	var rack = _game.combat.get("actives")
	_t.check("W1-06: active rack is present", rack != null)
	if rack == null:
		return
	var rec: Dictionary = rack.slot_record()
	_t.eq("W1-06: active slot publishes contact refill pool",
		[rec.get("state", ""), rec.get("pool", ""), rec.get("refill", ""), rec.has("charge_frac")],
		["cooling", "active", "contact", true])
	_t.eq("W1-06: empty contact-refill active reads as empty", AbilityBar.slot_reason(rec), "empty")

	var planted_bad := rec.duplicate()
	planted_bad["refill"] = "time"
	_t.check("planted W1-06 trap: time-refill record reads as clock, not empty",
		AbilityBar.slot_reason(planted_bad) == "clock" and AbilityBar.slot_reason(planted_bad) != "empty")

	var st := AbilityState.new()
	st.swap(AbilityState.SPECIAL, "detonation_gauge")
	st.spend(AbilityState.SPECIAL)
	var timed_slots := st.slots().filter(func(e): return e["slot"] == AbilityState.SPECIAL)
	_t.check("W1-06: spent timed slot reads as clock",
		timed_slots.size() == 1 and AbilityBar.slot_reason(timed_slots[0]) == "clock")

	var active_slot: String = hud.verb_slot("active", hud.ability_bar.slots)
	_game.events.verb_failed.emit("active", "cooling", Vector3.ZERO)
	_t.check("W1-06: verb_failed active shakes the active chip",
		active_slot != "" and float(hud.ability_bar._refusals.get(active_slot, 0.0)) > 0.0,
		"slot=%s refusals=%s" % [active_slot, hud.ability_bar._refusals])


func _check_timed_objective_expiry(hud) -> void:
	_ended.clear()
	_dismiss_launch_card(hud)
	var acts: Object = _game.world.activities
	var at := Vector2(80.0, 80.0)
	var site: Node3D = acts.call("_build", "stocktake_yard", at, {"id": "stocktake_yard", "at": at})
	var sites_list: Array = acts.get("sites")
	sites_list.append(site)
	var view: Object = site.get("view")
	view.call("near", site.global_position)
	site.set("started", true)
	var yard: Object = site.get("yard")
	var _pack: Variant = yard.call("begin", at, Vector2.RIGHT, func(_lap: PackedVector2Array) -> bool: return true)
	site.set("yard_owed", [["chaser", 1.0]])
	site.set("yard_wait", 999.0)
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var rule: Dictionary = site.get("rule")
	var outside: Vector3 = site.global_position + Vector3(float(rule["ring"]) + 20.0, 0.0, 0.0)
	var steps := int(ceil(float(rule["out_s"]) / dt)) + 2
	for i in steps:
		acts.call("step_site", site, dt, outside)
		if bool(site.get("done")):
			break
	await _frames(1)
	var done: bool = bool(site.get("done"))
	_t.check("W1-112: timed yard forfeit emits lost outcome",
		done and _ended.has(["stocktake_yard", "lost"]),
		"done=%s ended=%s" % [done, _ended])
	_t.eq("W1-112: Objectives.lost_words names Stocktake forfeit", Objectives.lost_words("stocktake_yard"), "Stocktake forfeit")
	_t.eq("W1-112: HUD done beat surfaces Stocktake forfeit", hud._done.words, "Stocktake forfeit")
	_t.check("planted W1-112 trap: lost_words differs from cleared done_words",
		Objectives.lost_words("stocktake_yard") != Objectives.done_words("stocktake_yard"))
	_t.check("W1-112: a forfeited site falls silent", not bool(view.get("speaking")))
	acts.call("clear")


func _check_mend_ward_refusal(hud) -> void:
	_verb_fails.clear()
	_dismiss_launch_card(hud)
	var interact = _game.world.interact
	var at: Vector3 = _game.ctx.terrain.drop_point(12.0, 12.0, 0.0)
	var ward = Interact.DEVICES["healing_ward"].new()
	interact.add_child(ward)
	ward.global_position = at
	ward.setup(_game.ctx, interact, {"id": "tom_mend", "device": "healing_ward", "tier": 2, "pay": "cores", "at": Vector2(at.x, at.z)})
	interact.register(ward)

	_game.run.hp = _game.run.max_hp
	_game.run.bonus_cores = 2
	var spot: Vector3 = ward.reach_point() + Vector3(0.0, 0.6, 1.2)
	_game.player.reset_to(spot, Vector3.ZERO)
	_game.player.body().global_position = spot
	_game.camera.snap(Vector3(0.0, 0.0, 1.0))
	await _physics(2)

	_t.eq("W1-151: doorway sign_words stays empty at full hull", ward.sign_words(), "")
	_t.check("W1-151: proximity prompt shows Full hull without interactive keycap",
		ward.prompt.parts()["title"] == "Full hull" and ward.prompt.keycap == "",
		"parts=%s key=%s" % [ward.prompt.parts(), ward.prompt.keycap])

	_source.press = {"interact_pressed": true}
	await _physics(2)
	_source.press = {}
	await _frames(1)

	_t.eq("W1-151: full-hull Mend Ward spends 0 bonus cores", _game.run.bonus_cores, 2)
	_t.check("W1-151: Ward remains unspent and emits verb_failed(interact, full_hull)",
		not ward.spent and _verb_fails.has(["interact", "full_hull"]),
		"spent=%s fails=%s" % [ward.spent, _verb_fails])
	_t.eq("W1-151: HUD toast explains refusal cleanly", hud.toast_on_screen(), "Full hull")

	_game.run.hp = _game.run.max_hp * 0.5
	_t.check("planted W1-151 trap: damaged hull clears full_hull refusal and opens sign_words",
		ward.refusal_reason(_game.player.ball_position()) == "" and ward.sign_words() != "")
	interact.devices.erase(ward)
	ward.queue_free()


func _check_retiring_cues(hud) -> void:
	_dismiss_launch_card(hud)
	hud.profile.glyph_uses["called_shot"] = 0
	hud.profile.glyph_uses["plate"] = 0
	var cs = _game.build.get("called_shot")
	_t.check("W1-68: CalledShot system present", cs != null)
	if cs != null:
		_game.tuning.set_option("called_shot", "on")
		cs.state = "window"
		cs.changed.emit("window", "")
		await _frames(1)
		_t.check("W1-68: Called Shot cue shows during window before first use",
			hud._called_shot_row.visible and hud._called_shot_cap.key == Glyphs.of("interact"),
			"visible=%s cap=%s" % [hud._called_shot_row.visible, hud._called_shot_cap.key])
		Glyphs.device = "pad"
		hud.call("_sync_glyphs")
		_t.check("W1-68: Called Shot cue switches dynamically to gamepad glyph",
			hud._called_shot_cap.key == Glyphs.of("interact") and not hud._called_shot_cap.key.begins_with("key_"),
			hud._called_shot_cap.key)
		Glyphs.device = "key"
		hud.call("_sync_glyphs")
		cs.state = "called"
		cs.changed.emit("called", "DUNK")
		await _frames(1)
		_t.check("W1-68: completing Called Shot records use and hides cue",
			hud.profile.uses("called_shot") >= 1 and not hud._called_shot_row.visible)
		cs.state = "window"
		cs.changed.emit("window", "")
		await _frames(1)
		_t.check("planted W1-68 trap: retired Called Shot cue stays hidden on second window", not hud._called_shot_row.visible)
		cs.clear()
