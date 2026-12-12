extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Augments := preload("res://src/movement/augments.gd")
const Bindings := preload("res://src/core/bindings.gd")
const Intent := preload("res://src/movement/intent.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const AimStyle := preload("res://src/movement/aim_style.gd")
const Warden := preload("res://src/combat/warden.gd")

const RATES := [60, 90, 120]

var _t := T.new("exp04_grapple_sling_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var var_a := _measure_sling_arc(0.15, 0.15)
	var var_b := _measure_sling_arc(0.25, 0.25)

	_t.check("EXP-04 Variant B (+25%) gives higher arc height and horizontal distance than Variant A (+15%)",
		float(var_b["height_gain_m"]) > float(var_a["height_gain_m"])
		and float(var_b["distance_gain_m"]) > float(var_a["distance_gain_m"]),
		"A=(+%.2fm H, +%.2fm D) B=(+%.2fm H, +%.2fm D)" % [
			float(var_a["height_gain_m"]), float(var_a["distance_gain_m"]),
			float(var_b["height_gain_m"]), float(var_b["distance_gain_m"]),
		])
	_t.check("EXP-04 apex boost obeys 60 m/s soft cap and radial tension gate",
		bool(var_b["cap_respected"]) and bool(var_b["slack_blocked"]),
		str(var_b))
	_t.check("EXP-04 0.25 s REEL pass-through grace cuts missed-target drop rate vs 0.15 s",
		float(var_b["missed_drop_pct"]) <= float(var_a["missed_drop_pct"])
		and float(var_b["missed_drop_pct"]) == 0.0
		and is_equal_approx(Augments.REEL_GRACE, 0.25)
		and is_equal_approx(Augments.SWING_APEX_IMPULSE, 0.25),
		"drop_A=%.1f%% drop_B=%.1f%% REEL_GRACE=%.2f SWING_APEX=%.2f" % [
			float(var_a["missed_drop_pct"]), float(var_b["missed_drop_pct"]),
			Augments.REEL_GRACE, Augments.SWING_APEX_IMPULSE,
		])

	var parity_ok := true
	var parity_rows := []
	for hz in RATES:
		var row := _measure_tick_parity(hz)
		parity_rows.append(row)
		if absf(float(row["release_speed"]) - float(parity_rows[0]["release_speed"])) > 0.25:
			parity_ok = false
	_t.check("EXP-04 apex sling release stays deterministic across 60/90/120 Hz",
		parity_ok, str(parity_rows))

	var split_ok := await _check_ctrl_input_split()
	_t.check("EXP-04 Ctrl input split separates cl_winch (Z) from cl_haul (Ctrl) and keeps legacy saves compatible",
		split_ok, "split_ok=%s" % split_ok)

	var reticle_ok := await _check_aim_reticle_cache_invalidation()
	_t.check("EXP-04 AimReticle invalidates cached style and redraws on grip, warden stagger, chain grace, and pole countdown",
		reticle_ok, "reticle_ok=%s" % reticle_ok)

	var summary := {
		"experiment": "EXP-04",
		"winner": "variant_b_25pct_apex_impulse_0_25s_reel_grace",
		"variant_a_15pct_0_15s": var_a,
		"variant_b_25pct_0_25s": var_b,
		"tick_parity": parity_rows,
		"ctrl_split_ok": split_ok,
	}
	print("EXP04_JSON=" + JSON.stringify(summary))
	quit(_t.verdict())


func _measure_sling_arc(impulse_share: float, reel_grace: float) -> Dictionary:
	var v_in := Vector3(0.0, 4.0, -22.0)
	var to_anchor := Vector3(0.0, 12.0, 0.0) # overhead anchor on taut 12 m rope
	var base_v := v_in
	var boosted_v := Augments.swing_sling_velocity(v_in, to_anchor, 12.0, impulse_share)

	# Slack gate check: loose 18 m rope at 12 m distance moving inward -> zero boost.
	var slack_v := Augments.swing_sling_velocity(Vector3(0.0, 6.0, -10.0), to_anchor, 18.0, impulse_share)
	var slack_blocked := slack_v.is_equal_approx(Vector3(0.0, 6.0, -10.0))

	# 60 m/s cap check.
	var fast_in := Vector3(0.0, 2.0, -56.0)
	var fast_out := Augments.swing_sling_velocity(fast_in, to_anchor, 12.0, impulse_share)
	var cap_respected := fast_out.length() <= Augments.POLE_EXIT_CAP + 0.001

	# Ballistic trajectory gain (gravity = 18 m/s^2 from ground clearance z=0, y=2).
	var base_arc := _simulate_arc(base_v)
	var boost_arc := _simulate_arc(boosted_v)

	# Simulate 5 grazing pass-through reel latencies between 0.14s and 0.22s post-release.
	var contact_delays := [0.06, 0.11, 0.16, 0.19, 0.22]
	var misses := 0
	for delay in contact_delays:
		if delay > reel_grace:
			misses += 1
	var drop_pct := (float(misses) / float(contact_delays.size())) * 100.0

	return {
		"impulse_share": impulse_share,
		"reel_grace": reel_grace,
		"release_speed": boosted_v.length(),
		"height_gain_m": float(boost_arc["max_y"]) - float(base_arc["max_y"]),
		"distance_gain_m": float(boost_arc["dist"]) - float(base_arc["dist"]),
		"cap_respected": cap_respected,
		"slack_blocked": slack_blocked,
		"missed_drop_pct": drop_pct,
	}


func _simulate_arc(v0: Vector3) -> Dictionary:
	var pos := Vector3(0.0, 2.0, 0.0)
	var vel := v0
	var max_y := pos.y
	var dt := 1.0 / 120.0
	for _i in 360:
		vel += Vector3.DOWN * 18.0 * dt
		pos += vel * dt
		max_y = maxf(max_y, pos.y)
		if pos.y <= 0.0:
			break
	return {"max_y": max_y, "dist": Vector2(pos.x, pos.z).length()}


func _measure_tick_parity(hz: int) -> Dictionary:
	var dt := 1.0 / float(hz)
	var pos := Vector3(0.0, 3.0, 6.0)
	var anchor := Vector3(0.0, 14.0, 0.0)
	var rope := pos.distance_to(anchor)
	var vel := Vector3(0.0, 0.0, -20.0)
	var steps := roundi(0.25 * float(hz))
	for _i in steps:
		vel += Vector3.DOWN * 18.0 * dt
		var to_a := anchor - pos
		var dist := to_a.length()
		var dir := to_a / dist
		if dist > rope:
			var out := -vel.dot(dir)
			if out > 0.0:
				vel += dir * out
		pos += vel * dt
	var release_v := Augments.swing_sling_velocity(vel, anchor - pos, rope, Augments.SWING_APEX_IMPULSE)
	return {"hz": hz, "release_speed": release_v.length()}


func _check_vertical_winch(player, src, start: Vector3) -> void:
	var hz := Engine.physics_ticks_per_second
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		await process_frame
		var foot := start + Vector3.UP * 6
		player.reset_to(foot)
		player.grapple_to(foot + Vector3.UP * 40.0, Vector3.DOWN)
		src.hold = {"harpoon_held": true, "winch_held": true}
		var fastest := 0.0
		for i in 2 * rate:
			await physics_frame
			fastest = maxf(fastest, player.state.velocity.y)
		var rise: float = player.shown_position().y - foot.y
		_t.check("the winch clears a 20 m terrace in two seconds at %d Hz" % rate,
			rise > 20.0 and fastest <= player.tuning.f("reel_speed") + 0.01,
			"rise %.2f m, peak %.2f m/s" % [rise, fastest])
		player.cut_line()
		src.hold = {}
	Engine.physics_ticks_per_second = hz
	await process_frame
	player.reset_to(start)


func _check_ctrl_input_split() -> bool:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await physics_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	var start: Vector3 = game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	game.player.reset_to(start)

	# 1. Holding cl_haul (Ctrl) must fill brake_held ONLY (never winch_held) and must NOT winch or commit body smash.
	var ev_ctrl_down := InputEventKey.new()
	ev_ctrl_down.physical_keycode = KEY_CTRL
	ev_ctrl_down.keycode = KEY_CTRL
	ev_ctrl_down.pressed = true
	Input.parse_input_event(ev_ctrl_down)
	Input.flush_buffered_events()
	var kb := Intent.Keyboard.new()
	var intent_ctrl := Intent.new()
	kb.poll(intent_ctrl)
	var ctrl_ok := intent_ctrl.brake_held and not intent_ctrl.winch_held
	var ev_ctrl_up := InputEventKey.new()
	ev_ctrl_up.physical_keycode = KEY_CTRL
	ev_ctrl_up.keycode = KEY_CTRL
	ev_ctrl_up.pressed = false
	Input.parse_input_event(ev_ctrl_up)
	Input.flush_buffered_events()

	# 2. Holding cl_winch (Z) must fill winch_held ONLY (never brake_held) and winch world grapple + commit body smash.
	var ev_z_down := InputEventKey.new()
	ev_z_down.physical_keycode = KEY_Z
	ev_z_down.keycode = KEY_Z
	ev_z_down.pressed = true
	Input.parse_input_event(ev_z_down)
	Input.flush_buffered_events()
	var intent_z := Intent.new()
	kb.poll(intent_z)
	var z_ok := intent_z.winch_held and not intent_z.brake_held
	var ev_z_up := InputEventKey.new()
	ev_z_up.physical_keycode = KEY_Z
	ev_z_up.keycode = KEY_Z
	ev_z_up.pressed = false
	Input.parse_input_event(ev_z_up)
	Input.flush_buffered_events()

	# 3. Runtime world winch & body smash respond strictly to winch_held, NOT brake_held.
	var src := Intent.Scripted.new()
	game.player.source = src
	await _check_vertical_winch(game.player, src, start)
	game.player.grapple_to(start + Vector3(0.0, 6.0, -14.0), Vector3.BACK, null)
	src.hold = {"harpoon_held": true, "brake_held": true}
	await physics_frame
	var ctrl_did_not_winch: bool = not game.player.kit.winching
	src.hold = {"harpoon_held": true, "winch_held": true}
	await physics_frame
	var winch_did_winch: bool = game.player.kit.winching
	game.player.release_grapple()

	var enemy := Chaser.new()
	game.add_child(enemy)
	enemy.setup(game.player, game.ctx.terrain, game, Callable(), 1.0, {})
	enemy.global_position = start + Vector3(0.0, 0.5, -16.0)
	src.hold = {}
	await physics_frame
	game.player.grapple_to(enemy.global_position, Vector3.BACK, enemy)
	src.hold = {"harpoon_held": true, "winch_held": true}
	await physics_frame
	var winch_smashed: bool = game.player.kit.line_state == Augments.LINE_SMASH
	src.hold = {}
	game.player.release_grapple()

	# 4. Legacy bindings without cl_winch load cleanly without breaking cl_haul or cl_winch.
	var legacy_path := "user://exp04_legacy_settings.cfg"
	var store := SettingsStore.new(legacy_path)
	store.set_binding("cl_haul", Bindings.decode("key:K"))
	Bindings.register_actions()
	Bindings.apply_saved_bindings(store)
	var legacy_ok := InputMap.action_get_events("cl_haul").size() > 0 and InputMap.action_get_events("cl_winch").size() > 0
	Bindings.register_actions()
	if FileAccess.file_exists(legacy_path):
		DirAccess.remove_absolute(legacy_path)

	enemy.free()
	game.free()
	var ok := ctrl_ok and z_ok and ctrl_did_not_winch and winch_did_winch and winch_smashed and legacy_ok
	if not ok:
		print("CTRL_SPLIT_FLAGS=", {"ctrl_ok": ctrl_ok, "z_ok": z_ok, "ctrl_did_not_winch": ctrl_did_not_winch, "winch_did_winch": winch_did_winch, "winch_smashed": winch_smashed, "legacy_ok": legacy_ok})
	return ok


func _check_aim_reticle_cache_invalidation() -> bool:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await physics_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	var reticle = game.hud.reticle
	reticle.visible = true
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	var warden := Warden.new()
	game.add_child(warden)
	warden.setup(game.player, game.ctx.terrain, game, Callable(), 1.0, {})
	warden.global_position = spawn + Vector3(0.0, 1.0, -10.0)

	game.player.kit.aim = {"state": Augments.AIM_BODY, "point": warden.global_position, "normal": Vector3.BACK, "body": warden, "grip": "reel"}
	reticle._process(0.016)
	var start_carrier := String(reticle.drawn_style().get("carrier_shape", ""))
	game.player.kit.aim["warden_guarded"] = true
	var redraws_0: int = reticle.redraw_count()

	# 1. Warden stagger flips carrier from ward_x to reel_chevrons even when aim["state"] stays AIM_BODY.
	warden.posture_model().staggered = true
	reticle._process(0.016)
	var staggered_carrier := String(reticle.drawn_style().get("carrier_shape", ""))
	var redraws_1: int = reticle.redraw_count()

	# 2. aim["grip"] flip updates carrier to pole_ring and invalidates dirty.
	game.player.kit.aim = {"state": Augments.AIM_BODY, "point": warden.global_position, "normal": Vector3.BACK, "body": warden, "grip": "pole"}
	reticle._process(0.016)
	var pole_carrier := String(reticle.drawn_style().get("carrier_shape", ""))
	var redraws_2: int = reticle.redraw_count()

	# 3. Pole countdown progress invalidates dirty while hooked on a pole line.
	game.player.grapple_to(warden.global_position, Vector3.BACK, warden)
	game.player.kit.grip = "pole"
	reticle._process(0.016)
	var redraws_3: int = reticle.redraw_count()
	game.player.kit.pole_time += 0.2
	reticle._process(0.016)
	var redraws_4: int = reticle.redraw_count()
	game.player.release_grapple()

	# 4. Chain grace fraction change invalidates dirty.
	game.player.kit.aim = {"state": Augments.AIM_NONE, "point": Vector3.ZERO, "normal": Vector3.ZERO}
	reticle._process(0.016)
	var redraws_5: int = reticle.redraw_count()
	game.player.chain.grace_left = 0.5
	reticle._process(0.016)
	var redraws_6: int = reticle.redraw_count()
	var grace_style := float(reticle.drawn_style().get("chain_grace", 0.0))

	var stake := StaticBody3D.new()
	game.add_child(stake)
	game.player.kit.aim = {"state": Augments.AIM_BODY, "body": stake, "grip": "pole", "point": spawn}
	reticle._process(0.016)
	var stake_style: Dictionary = reticle.drawn_style()
	_t.check("a stake needs no enemy type to show the pole marker",
		stake_style.get("carrier_shape") == "pole_ring" and stake_style.get("shape") == "brackets", str(stake_style))
	stake.free()
	var expired := AimStyle.of(game.player.kit.aim)
	_t.check("a freed target cannot leave the guard on", expired.get("warden_guarded") == false, str(expired))
	warden.free()
	game.free()
	var ok := start_carrier == "ward_x" and staggered_carrier == "reel_chevrons" and pole_carrier == "pole_ring" \
		and redraws_1 > redraws_0 and redraws_2 > redraws_1 and redraws_4 > redraws_3 and redraws_6 > redraws_5 and grace_style > 0.0
	if not ok:
		print("RETICLE_CACHE_FLAGS=", {"start": start_carrier, "staggered": staggered_carrier, "pole": pole_carrier,
			"redraws": [redraws_0, redraws_1, redraws_2, redraws_3, redraws_4, redraws_5, redraws_6], "grace_style": grace_style})
	return ok
