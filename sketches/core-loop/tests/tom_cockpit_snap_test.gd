extends SceneTree


const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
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


func _run() -> void:
	await _frames(2)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(5)
	_game.player.set_frozen(true)
	_game.player.state.velocity = Vector3.ZERO
	await _frames(2)

	_check_reticle_hit_and_deflect()
	_check_kill_mark_crisp_and_reduced_motion()
	_check_pilot_and_weapon_rig_liveliness()
	_check_static_resets()

	AimReticle.reset_for_tests()
	quit(_t.verdict())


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

	_game.events.enemy_struck.emit(null, "bolt", 15.0)
	_t.check("enemy_struck triggers 90 ms reticle hit-confirm tick",
		is_equal_approx(reticle.hit_tick_fraction(), 1.0) and not reticle.hit_tick_is_kill())
	reticle.step(AimReticle.HIT_TICK_S * 0.5)
	_t.check("hit-confirm tick is still live at 45 ms", reticle.hit_tick_fraction() > 0.45)
	reticle.step(AimReticle.HIT_TICK_S)
	_t.check("hit-confirm tick expires cleanly after 90 ms", reticle.hit_tick_fraction() == 0.0)

	_game.events.enemy_killed.emit("chaser", Vector3.ZERO, 10)
	_t.check("enemy_killed upgrades reticle tick to kill-confirm",
		is_equal_approx(reticle.hit_tick_fraction(), 1.0) and reticle.hit_tick_is_kill())
	reticle.step(AimReticle.HIT_TICK_S + 0.01)
	_t.check("kill-confirm tick resets kill flag on expiry", not reticle.hit_tick_is_kill())

	_game.events.strike_deflected.emit(null, "ram", 10.0, 40.0)
	_t.check("strike_deflected triggers 140 ms armor-deflect chevron pip",
		is_equal_approx(reticle.deflect_pip_fraction(), 1.0))
	reticle.step(AimReticle.DEFLECT_PIP_S + 0.01)
	_t.check("armor-deflect pip expires cleanly after 140 ms", reticle.deflect_pip_fraction() == 0.0)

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
	var burst := mark.get_child(0) as MeshInstance3D
	var mat := burst.material_override as ShaderMaterial
	_t.near("KillMark applies bold crispness uniform (1.35 default)",
		float(mat.get_shader_parameter("crisp")), 1.35, 0.001)

	var seed_turn := float(mat.get_shader_parameter("turn"))
	mark.reduced_motion = true
	mark.step(KillMark.LIFE * 0.25)
	var frozen_turn: float = float(mat.get_shader_parameter("turn"))
	mark.reduced_motion = false
	mark.step(KillMark.LIFE * 0.25)
	var spun_turn: float = float(mat.get_shader_parameter("turn"))
	_t.check("planted reduced-motion trap: KillMark freezes spin under reduced_motion and spins normally otherwise",
		burst.visible and float(mat.get_shader_parameter("alpha")) > 0.0
		and is_equal_approx(frozen_turn, seed_turn) and absf(spun_turn - seed_turn) > 0.2,
		"seed=%.3f frozen=%.3f spun=%.3f" % [seed_turn, frozen_turn, spun_turn])
	mark.queue_free()


func _check_pilot_and_weapon_rig_liveliness() -> void:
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
	AimReticle.reduced_motion = true

	AimReticle.reset_for_tests()

	_t.check("all static proto vars reset cleanly in reset_for_tests()",
		is_equal_approx(KillMark.STAMP_CRISP, 1.35)
		and is_equal_approx(PilotLiveliness.GFORCE_MULT, 1.22)
		and is_equal_approx(WeaponRigFx.RECOIL_MULT, 1.0)
		and not AimReticle.reduced_motion)
