extends SceneTree

# Track 5 (Cockpit Liveliness, Hit-Confirm Reticle/Kill-Mark Crispness & Combat Word Declutter).
# Pins:
#   1. Word classification (HIGH_SIGNAL_WORDS vs FODDER_WORDS) and all 3 prototypes (C-A Dark Cockpit,
#      C-B 0.55x Peripheral Micro-Words + Bold Kill-Mark winner, C-C Combo-Escalated).
#   2. Planted clutter trap: live-word self-avoidance prevents concurrent 3D words from overlapping,
#      and Proto C-B shrinks routine fodder words to 0.55x while keeping high-signal words full-size.
#   3. AimReticle 90 ms hit-confirm / kill-confirm X-ticks and 140 ms armor-deflect chevrons:
#      wired to real GameEvents, strictly outside DOT_CLEAR, never brass or mint, obeying reduced_motion.
#   4. KillMark bold crisp stamp uniform and reduced_motion spin freeze.
#   5. PilotLiveliness expressive G-force lean, PilotReactions combat impulses, and WeaponRigFx
#      snappy axial recoil obeying reduced_motion (with planted reduced-motion traps).
#   6. Static proto reset_for_tests() hygiene for warm-batched --shuffle runs.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const KillMark := preload("res://src/presentation/kill_mark.gd")
const PilotLiveliness := preload("res://src/presentation/pilot_liveliness.gd")
const PilotReactions := preload("res://src/presentation/pilot_reactions.gd")
const WeaponRigFx := preload("res://src/presentation/weapon_rig_fx.gd")
const AimReticle := preload("res://src/ui/aim_reticle.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Palette := preload("res://src/core/palette.gd")

var _t := T.new("tom_cockpit_snap_test")
var _game


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _reset_words(fx) -> void:
	fx.clear()
	fx._last_word = -1.0e9
	fx._word_seen.clear()


func _run() -> void:
	await _frames(2)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(5)
	_game.player.set_frozen(true)
	_game.player.state.velocity = Vector3.ZERO
	await _frames(2)

	var fx = _game.presentation.player_fx
	var cam: Camera3D = _game.camera.cam
	var ball: Vector3 = _game.player.shown_position()

	_check_word_classification()
	_check_proto_ca_dark_cockpit(fx, ball)
	_check_proto_cb_micro_and_clutter_trap(fx, cam, ball)
	_check_reticle_hit_and_deflect()
	_check_kill_mark_crisp_and_reduced_motion()
	_check_pilot_and_weapon_rig_liveliness()
	_check_static_resets()

	PlayerFx.reset_for_tests()
	AimReticle.reset_for_tests()
	quit(_t.verdict())


func _check_word_classification() -> void:
	var overlap := []
	var uncovered := []
	for id in PlayerFx.WORDS.keys():
		var hi := PlayerFx.is_high_signal_word(id)
		var lo := PlayerFx.is_fodder_word(id)
		if hi and lo:
			overlap.append(id)
		if not hi and not lo:
			uncovered.append(id)
	_t.check("HIGH_SIGNAL_WORDS and FODDER_WORDS partition PlayerFx.WORDS cleanly",
		overlap.is_empty() and uncovered.is_empty()
		and PlayerFx.HIGH_SIGNAL_WORDS.size() == 9 and PlayerFx.FODDER_WORDS.size() == 6,
		"overlap=%s uncovered=%s" % [overlap, uncovered])
	_t.eq("shipped winner default is Proto C-B (PROTO_MICRO_STAMP)",
		PlayerFx.proto_mode, PlayerFx.PROTO_MICRO_STAMP)


func _check_proto_ca_dark_cockpit(fx, ball: Vector3) -> void:
	PlayerFx.proto_mode = PlayerFx.PROTO_DARK_COCKPIT
	_reset_words(fx)
	var suppressed_before: int = int(fx.spawned.get("word_suppressed", 0))
	var fodder_ok := true
	for id in PlayerFx.FODDER_WORDS.keys():
		_reset_words(fx)
		if fx.word(id, ball + Vector3(3.0, 2.0, 0.0)):
			fodder_ok = false
	var suppressed_after: int = int(fx.spawned.get("word_suppressed", 0))
	_t.check("Proto C-A suppresses all 6 routine fodder words when _keep_rects() is non-empty",
		fodder_ok and suppressed_after - suppressed_before == PlayerFx.FODDER_WORDS.size(),
		"suppressed +%d" % (suppressed_after - suppressed_before))

	_reset_words(fx)
	var hi_stamped: bool = fx.word("wham", ball + Vector3(3.0, 2.0, 0.0))
	_t.check("Proto C-A keeps HIGH_SIGNAL_WORDS (wham) stamping cleanly", hi_stamped)


func _check_proto_cb_micro_and_clutter_trap(fx, cam: Camera3D, ball: Vector3) -> void:
	PlayerFx.proto_mode = PlayerFx.PROTO_MICRO_STAMP
	_reset_words(fx)
	var fodder_stamped: bool = fx.word("smash", ball + Vector3(-3.0, 2.0, 0.0))
	var fodder_slot: Dictionary = fx._words_by_id("smash")
	var expected_fodder: float = float(PlayerFx.WORDS["smash"]["size"]) * (1.0 + 0.8 * fx.might) * PlayerFx.MICRO_WORD_SCALE
	var fodder_size: float = float(fodder_slot.get("size", 0.0))
	var fodder_alpha: float = float(fodder_slot.get("alpha_mult", 1.0))

	fx._last_word = -1.0e9
	var high_stamped: bool = fx.word("slam", ball + Vector3(-3.0, 2.0, 0.0))
	var high_slot: Dictionary = fx._words_by_id("slam")
	var expected_high: float = float(PlayerFx.WORDS["slam"]["size"]) * (1.0 + 0.8 * fx.might)
	var high_size: float = float(high_slot.get("size", 0.0))

	_t.check("Proto C-B scales routine fodder word to 0.55x with softened alpha while high-signal stays 1.0x",
		fodder_stamped and high_stamped
		and is_equal_approx(fodder_size, expected_fodder)
		and is_equal_approx(fodder_alpha, PlayerFx.MICRO_WORD_ALPHA)
		and is_equal_approx(high_size, expected_high)
		and fodder_size < high_size * 0.65,
		"fodder=%.3f(want %.3f) high=%.3f(want %.3f)" % [fodder_size, expected_fodder, high_size, expected_high])

	# Planted clutter trap: both words were aimed at the exact same spot; live-word self-avoidance
	# must place their screen rects without intersecting each other.
	var r1 := PlayerFx._word_rect(cam, fodder_slot["at"], float(fodder_slot["away"]) > 0.0,
		float(fodder_slot["width_px"]), fodder_size, fodder_slot["node"].pixel_size)
	var r2 := PlayerFx._word_rect(cam, high_slot["at"], float(high_slot["away"]) > 0.0,
		float(high_slot["width_px"]), high_size, high_slot["node"].pixel_size)
	_t.check("planted clutter trap: two concurrent words aimed at one spot never overlap on screen",
		r1.has_area() and r2.has_area() and not r1.intersects(r2),
		"r1=%s r2=%s" % [r1, r2])

	# Planted clutter contrast: Proto C-C combo escalation grows larger than Proto C-B micro word.
	PlayerFx.proto_mode = PlayerFx.PROTO_COMBO_KICK
	_reset_words(fx)
	fx._combo_word_times = [fx._clock - 0.3, fx._clock - 0.1]
	var combo_stamped: bool = fx.word("smash", ball + Vector3(3.0, 2.0, 0.0))
	var combo_size: float = float(fx._words_by_id("smash").get("size", 0.0))
	_t.check("planted clutter trap: Proto C-C combo word exceeds Proto C-B micro word by >2x",
		combo_stamped and combo_size > fodder_size * 2.0,
		"combo=%.3f micro=%.3f" % [combo_size, fodder_size])
	PlayerFx.reset_for_tests()


func _check_reticle_hit_and_deflect() -> void:
	var reticle = _game.hud.reticle
	_t.check("reticle hit-tick and deflect-pip stay strictly outside DOT_CLEAR",
		AimReticle.HIT_TICK_INNER > AimReticle.DOT_CLEAR
		and AimReticle.DEFLECT_INNER > AimReticle.DOT_CLEAR
		and AimReticle.KILL_TICK_OUTER > AimReticle.HIT_TICK_OUTER)

	var hit_col := Color(EventKinds.color("enemy_struck"), 1.0)
	var def_col := Color(EventKinds.color("strike_deflected"), 1.0)
	var mint := Color(EventKinds.role_color("live"), 1.0)
	_t.check("reticle hit/deflect colours are never brass or mint",
		not hit_col.is_equal_approx(Palette.BRASS) and not hit_col.is_equal_approx(mint)
		and not def_col.is_equal_approx(Palette.BRASS) and not def_col.is_equal_approx(mint))

	# Real event bus wiring: enemy_struck -> 90 ms hit tick
	_game.events.enemy_struck.emit(null, "bolt", 15.0)
	_t.check("enemy_struck triggers 90 ms reticle hit-confirm tick",
		is_equal_approx(reticle.hit_tick_fraction(), 1.0) and not reticle.hit_tick_is_kill())
	reticle.step(AimReticle.HIT_TICK_S * 0.5)
	_t.check("hit-confirm tick is still live at 45 ms", reticle.hit_tick_fraction() > 0.45)
	reticle.step(AimReticle.HIT_TICK_S)
	_t.check("hit-confirm tick expires cleanly after 90 ms", reticle.hit_tick_fraction() == 0.0)

	# Real event bus wiring: enemy_killed -> bolder kill-confirm tick
	_game.events.enemy_killed.emit("chaser", Vector3.ZERO, 10)
	_t.check("enemy_killed upgrades reticle tick to kill-confirm",
		is_equal_approx(reticle.hit_tick_fraction(), 1.0) and reticle.hit_tick_is_kill())
	reticle.step(AimReticle.HIT_TICK_S + 0.01)
	_t.check("kill-confirm tick resets kill flag on expiry", not reticle.hit_tick_is_kill())

	# Real event bus wiring: strike_deflected -> 140 ms armor-deflect chevron pip
	_game.events.strike_deflected.emit(null, "ram", 10.0, 40.0)
	_t.check("strike_deflected triggers 140 ms armor-deflect chevron pip",
		is_equal_approx(reticle.deflect_pip_fraction(), 1.0))
	reticle.step(AimReticle.DEFLECT_PIP_S + 0.01)
	_t.check("armor-deflect pip expires cleanly after 140 ms", reticle.deflect_pip_fraction() == 0.0)

	# Planted reduced-motion trap on reticle: reduced_motion zeroes dry-fire shake offset
	AimReticle.reduced_motion = true
	reticle._shake_left = 0.2
	reticle._shake_clock = 0.006
	_t.eq("planted reduced-motion trap: AimReticle zeroes shake_offset under reduced_motion",
		reticle.shake_offset(), Vector2.ZERO)
	AimReticle.reset_for_tests()


func _check_kill_mark_crisp_and_reduced_motion() -> void:
	var mark := KillMark.new()
	root.add_child(mark)
	mark.fire(Vector3(1.0, 2.0, 3.0), 2.0, Palette.COPPER, Vector3.ONE, 0.8)
	var slot: Dictionary = mark._slots[0]
	var mat: ShaderMaterial = slot["mat"]
	_t.near("KillMark applies bold crispness uniform (1.35 default)",
		float(mat.get_shader_parameter("crisp")), 1.35, 0.001)

	# Planted reduced-motion trap: reduced_motion freezes KillMark spin
	var seed_turn: float = float(slot["seed"])
	mark.reduced_motion = true
	mark.step(0.12)
	var frozen_turn: float = float(mat.get_shader_parameter("turn"))
	mark.reduced_motion = false
	mark.step(0.12)
	var spun_turn: float = float(mat.get_shader_parameter("turn"))
	_t.check("planted reduced-motion trap: KillMark freezes spin under reduced_motion and spins normally otherwise",
		is_equal_approx(frozen_turn, seed_turn) and absf(spun_turn - seed_turn) > 0.2,
		"seed=%.3f frozen=%.3f spun=%.3f" % [seed_turn, frozen_turn, spun_turn])
	mark.queue_free()


func _check_pilot_and_weapon_rig_liveliness() -> void:
	# PilotReactions has shot_fired, enemy_killed, strike_deflected impulses
	_t.check("PilotReactions exposes impulses for shot_fired, enemy_killed, and strike_deflected",
		not PilotReactions.impulse_for("shot_fired").is_empty()
		and not PilotReactions.impulse_for("enemy_killed").is_empty()
		and not PilotReactions.impulse_for("strike_deflected").is_empty())

	var live := PilotLiveliness.new()
	live.reduced_motion_override = 0
	for _i in 12:
		live.step_motion(1.0 / 60.0, Vector3(8.0, 0.0, -20.0), 2.2, Vector3.FORWARD, -5.0, 0.0)
	var active_snap := live.snapshot()
	live.trigger_reaction("shot_fired")
	live.step_motion(1.0 / 60.0, Vector3(8.0, 0.0, -20.0), 2.2, Vector3.FORWARD, -5.0, 0.0)
	var recoil_snap := live.snapshot()
	_t.check("PilotLiveliness drives expressive G-force bank, lean, and per-shot recoil",
		absf(float(active_snap["bank"])) > 0.12
		and absf(float(active_snap["lean"])) > 0.10
		and float(recoil_snap["recoil"]) > 0.02,
		"bank=%.3f lean=%.3f recoil=%.3f" % [active_snap["bank"], active_snap["lean"], recoil_snap["recoil"]])

	# Planted reduced-motion trap on PilotLiveliness
	live.reduced_motion_override = 1
	live.trigger_recoil(2.0)
	live.trigger_reaction("shot_fired")
	for _i in 45:
		live.step_motion(1.0 / 60.0, Vector3(12.0, 0.0, -24.0), 3.0, Vector3.FORWARD, -8.0, 0.0)
	var rm_snap := live.snapshot()
	_t.check("planted reduced-motion trap: PilotLiveliness decays bank/lean/recoil to zero under reduced_motion",
		absf(float(rm_snap["bank"])) < 0.005
		and absf(float(rm_snap["lean"])) < 0.005
		and absf(float(rm_snap["recoil"])) < 0.005,
		"rm bank=%.4f lean=%.4f recoil=%.4f" % [rm_snap["bank"], rm_snap["lean"], rm_snap["recoil"]])
	live.free()

	# WeaponRigFx snappy axial recoil + reduced_motion scaling trap
	var mount := Node3D.new()
	var weapon := Node3D.new()
	weapon.name = "Weapon"
	mount.add_child(weapon)
	root.add_child(mount)
	var rig := WeaponRigFx.ensure_on(mount)
	rig.set_build_mods(1, ["kinetic"])
	rig.on_shot_fired("plain", 1.0)
	rig.step(1.0 / 60.0, {}, false)
	var full_kick_z: float = weapon.position.z
	rig.reset_fx()
	rig.on_shot_fired("plain", 1.0)
	rig.step(1.0 / 60.0, {}, true)
	var reduced_kick_z: float = weapon.position.z
	_t.check("planted reduced-motion trap: WeaponRigFx kicks crisply on shot and scales by REDUCED_RECOIL_SCALE under reduced_motion",
		full_kick_z > 0.08 and is_equal_approx(reduced_kick_z, full_kick_z * WeaponRigFx.REDUCED_RECOIL_SCALE),
		"full=%.4f reduced=%.4f" % [full_kick_z, reduced_kick_z])
	mount.queue_free()


func _check_static_resets() -> void:
	PlayerFx.proto_mode = PlayerFx.PROTO_COMBO_KICK
	AimReticle.reduced_motion = true

	PlayerFx.reset_for_tests()
	AimReticle.reset_for_tests()

	_t.check("all static proto vars reset cleanly in reset_for_tests()",
		PlayerFx.proto_mode == PlayerFx.PROTO_MICRO_STAMP
		and is_equal_approx(KillMark.STAMP_CRISP, 1.35)
		and is_equal_approx(PilotLiveliness.GFORCE_MULT, 1.22)
		and is_equal_approx(WeaponRigFx.RECOIL_MULT, 1.0)
		and not AimReticle.reduced_motion)
