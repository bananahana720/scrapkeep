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

# Theory-of-mind Unit 3: zero silent state transitions + planted failure traps across
# W1-06, W1-112, W1-151/158, W1-153/159, and W1-68.

class SlateDummy extends Node3D:
	var tint_state := "slate"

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
	_check_stocktake_waiting_line(hud)
	await _check_retiring_cues(hud)

	Glyphs.device = _saved_device
	_game.queue_free()
	await _frames(2)
	quit(_t.verdict())


# W1-06: empty contact-refill active slot vs clock cooldown vs verb_failed refusal shake.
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

	var active_slot: String = hud.tip_slot("active", hud.ability_bar.slots)
	_game.events.verb_failed.emit("active", "cooling", Vector3.ZERO)
	_t.check("W1-06: verb_failed active shakes the active chip",
		active_slot != "" and float(hud.ability_bar._refusals.get(active_slot, 0.0)) > 0.0,
		"slot=%s refusals=%s" % [active_slot, hud.ability_bar._refusals])


# W1-112: timed objective expiry emits event_ended("objective_limit", "lost") + "Pickup expired".
func _check_timed_objective_expiry(hud) -> void:
	_ended.clear()
	_dismiss_launch_card(hud)
	var acts = _game.world.activities
	var at := Vector2(80.0, 80.0)
	var site = acts._build("objective_limit", at, {"id": "objective_limit", "at": at})
	acts.sites.append(site)
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	for i in int(site.rule.limit_ticks) + 2:
		acts.step_pocket(site, dt, site.global_position)
	await _frames(1)
	_t.check("W1-112: timed pickup expiry emits lost outcome",
		site.failed and _ended.has(["objective_limit", "lost"]),
		"failed=%s ended=%s" % [site.failed, _ended])
	_t.eq("W1-112: Objectives.lost_words names Pickup expired", Objectives.lost_words("objective_limit"), "Pickup expired")
	_t.eq("W1-112: HUD done beat surfaces Pickup expired", hud._done.words, "Pickup expired")
	_t.check("planted W1-112 trap: lost_words differs from cleared done_words",
		Objectives.lost_words("objective_limit") != Objectives.done_words("objective_limit"))
	if site.tier_label != null:
		_t.check("W1-112: expired tier label hides cleanly", not site.tier_label.visible)
	acts.clear()


# W1-151 / W1-158: Mend Ward at full hull refuses without spending a core, prompts Full hull without keycap.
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


# W1-153 / W1-159: stocktake_muster (Vector3.INF) persists across toast interrupts & clears on abort.
func _check_stocktake_waiting_line(hud) -> void:
	_dismiss_launch_card(hud)
	hud.edge_markers._incoming.clear()
	_game.events.event_announced.emit("stocktake_muster", 1.5, Vector3.INF)
	_t.check("W1-153: stocktake_muster waiting banner appears and tracks waiting state",
		hud.toast_on_screen() == "Stocktake incoming" and hud._waiting_incoming.has("stocktake_muster"),
		hud.toast_on_screen())
	_t.eq("W1-153: Vector3.INF muster keeps EdgeMarkers incoming clear", hud.edge_markers.incoming_targets().size(), 0)

	hud.toast("Core banked", Palette.SAND, "diamond", 2, 0.5)
	_t.eq("W1-153: transient generic toast may take the row", hud.toast_on_screen(), "Core banked")
	_step_hud(hud, 2.2)
	_t.eq("W1-153: waiting muster banner restores after transient toast and initial siren",
		hud.toast_on_screen(), "Stocktake incoming")

	_game.events.event_ended.emit("stocktake_muster", "canceled")
	_step_hud(hud, 0.6)
	_t.eq("W1-153: muster abort clears waiting banner cleanly", hud.toast_on_screen(), "")

	# Planted non-muster Vector3.INF event still expires after its lead (preserves ui_event_line_test).
	_game.events.event_announced.emit("dome_lightning", 2.0, Vector3.INF)
	_t.check("planted W1-153 trap: dome_lightning INF does not enter persistent waiting dictionary",
		not hud._waiting_incoming.has("dome_lightning"))
	_step_hud(hud, 2.5)
	_t.eq("planted W1-153 trap: dome_lightning INF still expires normally", hud.toast_on_screen(), "")


# W1-68: first-meet Called Shot cue + deflected-plating toast retire after first completion.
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
			hud._called_shot_row.visible and hud._called_shot_cap.key == Glyphs.of("haul"),
			"visible=%s cap=%s" % [hud._called_shot_row.visible, hud._called_shot_cap.key])
		Glyphs.device = "pad"
		hud.call("_sync_glyphs")
		_t.check("W1-68: Called Shot cue switches dynamically to gamepad glyph",
			hud._called_shot_cap.key == Glyphs.of("haul") and not hud._called_shot_cap.key.begins_with("key_"),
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

	# Deflected plating toast: fires on slate enemy before first "plate" use, ignores non-slate, retires after.
	var plain := Node3D.new()
	root.add_child(plain)
	_game.events.strike_deflected.emit(plain, "ram", 5.0, 30.0)
	_t.eq("planted W1-68 trap: non-slate enemy never triggers Gain speed toast", hud.toast_on_screen(), "")
	plain.queue_free()

	var slate := SlateDummy.new()
	root.add_child(slate)
	_game.events.strike_deflected.emit(slate, "ram", 5.0, 30.0)
	_t.eq("W1-68: slate deflection before plate retirement toasts Gain speed", hud.toast_on_screen(), "Gain speed")

	hud.profile.glyph_uses["plate"] = 1
	hud.clear_toasts()
	_game.events.strike_deflected.emit(slate, "ram", 5.0, 30.0)
	_t.eq("W1-68: retired plate lesson no longer toasts Gain speed", hud.toast_on_screen(), "")
	slate.queue_free()
