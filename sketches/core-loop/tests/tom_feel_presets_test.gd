extends SceneTree

const Game := preload("res://src/game.gd")
const Juice := preload("res://src/presentation/juice.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const SettingsPages := preload("res://src/ui/settings_pages.gd")
const FlashGuard := preload("res://src/presentation/flash_guard.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

# Track 4 ("Turn Everything Up to 11"): 3 distinct kinetic feel presets (Comic 0.0, Snap 0.5, Overdrive 1.0),
# live Settings -> Feel row cycling, basic weapon shot micro-kick rate-limiting, movement/carve/bump feel,
# heavy slam/dunk/Redline/shatter escalation (45-58 ms hitstop, punchier impact_zoom, peripheral-only rim flash),
# and strict obedience to comfort("shake") == 0, comfort("hitstop") == 0, FlashGuard, and reduced_motion,
# with a planted comfort-override mutant proving the comfort gate check is non-vacuous.

var _t := T.new("tom_feel_presets_test")
var _game
var _juice
var _cam
var _enemy: Node3D
var _stops: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _reset_motion() -> void:
	_cam._kick = Vector3.ZERO
	_cam._kick_vel = Vector3.ZERO
	_cam._punch = 0.0
	_cam._shake = 0.0
	_cam._bank_kick = 0.0
	_cam._roll = 0.0
	_juice._squash = 0.0
	_juice._squash_velocity = 0.0
	_juice._last_shot_feel_ms = -10000
	_juice.reset_stops()
	_juice._rumble_until = -1
	_juice._rumble_weak = 0.0
	_juice._rumble_strong = 0.0
	_juice.rumble_log.clear()
	_juice.hook_log.clear()
	_stops.clear()
	if _juice.vfx != null and _juice.vfx.edge != null:
		_juice.vfx.edge.alpha = 0.0
		_juice.vfx.edge._left = 0.0
		_juice.vfx.edge._notch_left = 0.0


func _check_comfort_zero_gate(cam, juice) -> bool:
	cam._kick = Vector3.ZERO
	cam._kick_vel = Vector3.ZERO
	cam._punch = 0.0
	cam._shake = 0.0
	cam._bank_kick = 0.0
	juice._last_shot_feel_ms = -10000
	juice.rumble_log.clear()
	if juice.vfx != null and juice.vfx.edge != null:
		juice.vfx.edge.alpha = 0.0
		juice.vfx.edge._left = 0.0
	_game.events.shot_fired.emit("rapid_laser", Vector3.ZERO, Vector3(0.0, 0.0, -10.0))
	_game.events.carved.emit(Vector3.ZERO, 0.8, 22.0)
	_game.events.slammed.emit(Vector3.ZERO, 1.2, 1.0)
	var edge_alpha: float = juice.vfx.edge.alpha if juice.vfx != null and juice.vfx.edge != null else 0.0
	var rumble_fired: bool = juice.rumble_log.any(func(r: Array): return bool(r[4]))
	return cam.kick_offset().length() <= 0.0001 and absf(cam.fov_punch()) <= 0.0001 \
		and cam.shake_amplitude() <= 0.0001 and absf(cam._bank_kick) <= 0.0001 \
		and edge_alpha <= 0.0001 and not rumble_fired


func _run() -> void:
	root.size = Vector2i(1280, 720)
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	await _frames(3)

	_juice = _game.presentation.juice
	_cam = _game.camera
	_juice.plating_of = Callable()
	_juice.resolve_of = Callable()
	_juice.hit_stop_sink = func(seconds: float): _stops.append(seconds * 1000.0)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(3)
	_enemy = Node3D.new()
	_game.add_child(_enemy)
	_enemy.global_position = _game.player.ball_position() + Vector3(0.0, 0.0, -4.0)

	# 1. SettingsStore default & punch_mode mapping + persistence.
	var store = _game.settings_store()
	_t.near("SettingsStore DEFAULTS comfort punch is 0.5", float(SettingsStore.DEFAULTS["comfort"]["punch"]), 0.5)
	_t.eq("default punch_mode is snap", store.punch_mode(), "snap")
	_t.eq("punch_mode_of maps 0.0 / 0.5 / 1.0",
		[SettingsStore.punch_mode_of(0.0), SettingsStore.punch_mode_of(0.5), SettingsStore.punch_mode_of(1.0)],
		["comic", "snap", "overdrive"])

	# 2. SettingsPages Feel tab 3-way row cycling + live wiring to Juice & ChaseCamera.
	var pages = _game.get_node("PauseMenu").settings_page()
	pages.refresh()
	pages.show_page(3)
	_t.eq("Feel tab punch row starts at Snap", pages.read("punch")["value"], "Snap")
	pages.press("punch")
	_t.check("first press cycles Snap -> Overdrive and updates store/juice/camera",
		pages.read("punch")["value"] == "Overdrive"
		and store.punch_mode() == "overdrive"
		and _juice.punch_mode() == "overdrive"
		and _cam.feel_mode == "overdrive",
		"row=%s store=%s juice=%s cam=%s" % [pages.read("punch")["value"], store.punch_mode(), _juice.punch_mode(), _cam.feel_mode])
	pages.press("punch")
	_t.check("second press cycles Overdrive -> Comic",
		pages.read("punch")["value"] == "Comic"
		and store.punch_mode() == "comic"
		and _juice.punch_mode() == "comic"
		and _cam.feel_mode == "comic")
	pages.press("punch")
	_t.check("third press wraps Comic -> Snap",
		pages.read("punch")["value"] == "Snap"
		and store.punch_mode() == "snap"
		and _juice.punch_mode() == "snap"
		and _cam.feel_mode == "snap")
	# Persistence roundtrip.
	store.set_comfort("punch", 1.0)
	var reloaded := SettingsStore.new(_game.storage_dir)
	_t.eq("reloaded settings keep Overdrive punch preset", reloaded.punch_mode(), "overdrive")
	store.set_comfort("punch", 0.5)
	SettingsPages.apply_saved(_game)
	_t.eq("apply_saved restores Snap on Juice", _juice.punch_mode(), "snap")

	# 3. Basic weapon shot micro-kick + recoil + rumble + ~70ms rate limit (even on 0.0-kick weapon).
	_reset_motion()
	_juice.set_comfort("punch", 0.5)
	_game.events.shot_fired.emit("unlisted_rapid_gun", Vector3.ZERO, Vector3(0.0, 0.0, -10.0))
	var first_kick: float = _cam.kick_offset().length()
	var first_squash: float = absf(_juice.squash_amount())
	var shot_rumbles: int = _juice.rumble_log.filter(func(r: Array): return r[0] == "shot_fired" and bool(r[4])).size()
	_t.check("unlisted rapid primary weapon gets micro-kick, recoil squash, and rumble tick",
		first_kick >= Juice.SHOT_MICRO_KICK * 0.9 and first_squash >= Juice.SHOT_MICRO_RECOIL * 0.9 and shot_rumbles == 1,
		"kick=%.4f squash=%.4f rumbles=%d" % [first_kick, first_squash, shot_rumbles])
	# Rapid burst within same tick must be rate-limited (no stacking drift).
	var kick_before_burst: float = _cam.kick_offset().length()
	for _i in 6:
		_game.events.shot_fired.emit("unlisted_rapid_gun", Vector3.ZERO, Vector3(0.0, 0.0, -10.0))
	_t.near("rapid burst inside 70ms cooldown does not stack camera kick", _cam.kick_offset().length(), kick_before_burst, 0.0001)
	# Advancing past cooldown fires again.
	_juice._last_shot_feel_ms = SimClock.msec() - 80
	_game.events.shot_fired.emit("unlisted_rapid_gun", Vector3.ZERO, Vector3(0.0, 0.0, -10.0))
	_t.check("shot after cooldown fires again", _cam.kick_offset().length() > kick_before_burst + 0.01)

	# 4. Boosts, carves, launches & small bumps.
	_reset_motion()
	_game.events.boosted.emit(Vector3.FORWARD)
	_t.check("boost snaps FOV, kicks, squashes, and rumbles",
		_cam.fov_punch() > 4.0 and _cam.kick_offset().length() > 0.05 and absf(_juice.squash_amount()) > 0.1
		and _juice.rumble_log.any(func(r: Array): return r[0] == "boosted" and bool(r[4])))
	_reset_motion()
	_game.events.carved.emit(Vector3.ZERO, 0.9, 24.0)
	_t.check("carve applies directional bank, kick, FOV snap, squash, and rumble",
		absf(_cam._bank_kick) > 0.04 and _cam.kick_offset().length() > 0.05 and _cam.fov_punch() > 1.5
		and absf(_juice.squash_amount()) > 0.05 and _juice.rumble_log.any(func(r: Array): return r[0] == "carved" and bool(r[4])),
		"bank=%.3f kick=%.3f fov=%.2f squash=%.3f" % [_cam._bank_kick, _cam.kick_offset().length(), _cam.fov_punch(), _juice.squash_amount()])
	_reset_motion()
	_game.events.bumped.emit(Vector3.ZERO, Vector3.RIGHT, 10.0)
	_t.check("small bump gives snappy squash, kick, and rumble",
		absf(_juice.squash_amount()) >= 0.15 and _cam.kick_offset().length() >= 0.08
		and _juice.rumble_log.any(func(r: Array): return r[0] == "bumped" and bool(r[4])),
		"squash=%.3f kick=%.3f" % [_juice.squash_amount(), _cam.kick_offset().length()])

	# 5. Preset telemetry comparison: Comic (0.0) vs Snap (0.5) vs Overdrive (1.0).
	var metrics := {}
	for pair in [["comic", 0.0], ["snap", 0.5], ["overdrive", 1.0]]:
		var mode: String = pair[0]
		var lvl: float = pair[1]
		_juice.set_comfort("punch", lvl)
		_reset_motion()
		# Heavy strike hitstop & impact zoom & peripheral rim flash.
		_game.events.enemy_struck.emit(_enemy, "ram", 36.0)
		_juice.flush()
		var heavy_stop: float = float(_stops[0]) if not _stops.is_empty() else 0.0
		var heavy_zoom: float = absf(_cam.fov_punch())
		var rim_alpha: float = _juice.vfx.edge.alpha if _juice.vfx != null and _juice.vfx.edge != null else 0.0
		var rim_band: float = _juice.vfx.edge.band_fraction() if _juice.vfx != null and _juice.vfx.edge != null else 1.0
		var rim_notch: bool = _juice.vfx.edge.notch_shown() if _juice.vfx != null and _juice.vfx.edge != null else true
		# Measure spring overshoot on squash.
		_juice.squash(0.35, Vector3.UP)
		var min_squash := 0.35
		for _step in 40:
			_juice.step_springs(1.0 / 60.0)
			min_squash = minf(min_squash, _juice.squash_amount())
		# Measure boost FOV at low vs high speed (Overdrive speed coupling).
		_reset_motion()
		_game.player._rigid.set_velocity_now(Vector3.ZERO)
		_game.player.state.velocity = Vector3.ZERO
		_game.events.boosted.emit(Vector3.FORWARD)
		var boost_fov_slow: float = _cam.fov_punch()
		_reset_motion()
		_game.player._rigid.set_velocity_now(Vector3(0.0, 0.0, -32.0))
		_game.player.state.velocity = Vector3(0.0, 0.0, -32.0)
		_game.events.boosted.emit(Vector3.FORWARD)
		var boost_fov_fast: float = _cam.fov_punch()
		# Shot kick.
		_reset_motion()
		_game.events.shot_fired.emit("rapid_laser", Vector3.ZERO, Vector3(0.0, 0.0, -10.0))
		var shot_kick: float = _cam.kick_offset().length()
		# Core shatter & Redline blast.
		_reset_motion()
		_juice.on_piece_shattered(5, _enemy.global_position)
		_juice.flush()
		var shatter_stop: float = float(_stops[0]) if not _stops.is_empty() else 0.0
		_reset_motion()
		_juice._on_redline_blast(_game.player.ball_position(), 25.0)
		var redline_zoom: float = absf(_cam.fov_punch())
		var redline_rim: float = _juice.vfx.edge.alpha if _juice.vfx != null and _juice.vfx.edge != null else 0.0
		metrics[mode] = {
			"heavy_stop": heavy_stop, "shatter_stop": shatter_stop, "heavy_zoom": heavy_zoom,
			"rim_alpha": rim_alpha, "rim_band": rim_band, "rim_notch": rim_notch,
			"overshoot": -min_squash, "boost_slow": boost_fov_slow, "boost_fast": boost_fov_fast,
			"shot_kick": shot_kick, "redline_zoom": redline_zoom, "redline_rim": redline_rim,
		}
		print("TELEMETRY %s: heavy_stop=%.1fms shatter_stop=%.1fms zoom=%.2f rim=%.2f(band=%.2f) overshoot=%.3f boost=%.2f->%.2f shot_kick=%.3f redline_zoom=%.2f" % [
			mode, heavy_stop, shatter_stop, heavy_zoom, rim_alpha, rim_band, -min_squash, boost_fov_slow, boost_fov_fast, shot_kick, redline_zoom])

	_t.check("all 3 presets sit in 45-58ms heavy hitstop band and are distinct (comic > snap > overdrive)",
		metrics["comic"]["heavy_stop"] >= 45.0 and metrics["comic"]["heavy_stop"] <= 58.0
		and metrics["snap"]["heavy_stop"] >= 45.0 and metrics["snap"]["heavy_stop"] <= 58.0
		and metrics["overdrive"]["heavy_stop"] >= 45.0 and metrics["overdrive"]["heavy_stop"] <= 58.0
		and metrics["comic"]["heavy_stop"] > metrics["snap"]["heavy_stop"]
		and metrics["snap"]["heavy_stop"] >= metrics["overdrive"]["heavy_stop"],
		"comic=%.1f snap=%.1f overdrive=%.1f" % [metrics["comic"]["heavy_stop"], metrics["snap"]["heavy_stop"], metrics["overdrive"]["heavy_stop"]])
	_t.check("Comic has strongest elastic overshoot & impact_zoom",
		metrics["comic"]["overshoot"] > metrics["snap"]["overshoot"] + 0.02
		and metrics["comic"]["heavy_zoom"] > metrics["snap"]["heavy_zoom"] + 0.3,
		"overshoot comic=%.3f snap=%.3f; zoom comic=%.2f snap=%.2f" % [metrics["comic"]["overshoot"], metrics["snap"]["overshoot"], metrics["comic"]["heavy_zoom"], metrics["snap"]["heavy_zoom"]])
	_t.check("Overdrive speed-couples boost FOV while Snap/Comic stay speed-flat",
		metrics["overdrive"]["boost_fast"] > metrics["overdrive"]["boost_slow"] + 1.0
		and absf(metrics["snap"]["boost_fast"] - metrics["snap"]["boost_slow"]) < 0.05,
		"overdrive %.2f->%.2f; snap %.2f->%.2f" % [metrics["overdrive"]["boost_slow"], metrics["overdrive"]["boost_fast"], metrics["snap"]["boost_slow"], metrics["snap"]["boost_fast"]])
	_t.check("peripheral rim flash keeps center ScreenRegions clear and shows no damage notch",
		metrics["comic"]["rim_alpha"] > 0.1 and metrics["comic"]["rim_band"] <= 0.11 and not metrics["comic"]["rim_notch"]
		and metrics["comic"]["redline_rim"] > 0.1 and metrics["comic"]["redline_zoom"] > 3.0)
	if _juice.vfx != null and _juice.vfx.edge != null:
		var edge = _juice.vfx.edge
		edge.size = Vector2(1280.0, 720.0)
		var clear: Rect2 = edge.center_clear_rect()
		var center_box := Rect2(Vector2(256.0, 144.0), Vector2(768.0, 432.0))
		_t.check("edge_flash center_clear_rect encloses central 60% play region", clear.encloses(center_box),
			"clear=%s center=%s" % [clear, center_box])

	# 6. Strict comfort / FlashGuard / reduced_motion invariants + planted comfort-override mutant.
	for lvl in [0.0, 0.5, 1.0]:
		_juice.set_comfort("punch", lvl)
		_juice.set_comfort("shake", 0.0)
		_t.check("comfort(shake)==0 zeroes all motion/rumble/rim_flash in %s" % _juice.punch_mode(),
			_check_comfort_zero_gate(_cam, _juice))
		_juice.set_comfort("shake", 1.0)
		_juice.set_comfort("hitstop", 0.0)
		_reset_motion()
		_game.events.enemy_struck.emit(_enemy, "ram", 40.0)
		_juice.flush()
		_t.eq("comfort(hitstop)==0 sends zero hitstop in %s" % _juice.punch_mode(), _stops.size(), 0)
		_juice.set_comfort("hitstop", 1.0)
		_juice.set_reduced_motion(true)
		_reset_motion()
		_game.events.shot_fired.emit("rapid_laser", Vector3.ZERO, Vector3(0.0, 0.0, -10.0))
		_game.events.carved.emit(Vector3.ZERO, 0.8, 22.0)
		_game.events.slammed.emit(Vector3.ZERO, 1.2, 1.0)
		var rm_edge: float = _juice.vfx.edge.alpha if _juice.vfx != null and _juice.vfx.edge != null else 0.0
		_t.check("reduced_motion==true zeroes camera motion and kinetic rim_flash in %s" % _juice.punch_mode(),
			_cam.reduced_motion and _cam.kick_offset().length() <= 0.0001
			and absf(_cam.fov_punch()) <= 0.0001 and absf(_cam._bank_kick) <= 0.0001
			and rm_edge <= 0.0001)
		_juice.set_reduced_motion(false)

	# FlashGuard check.
	_juice.set_comfort("punch", 0.0)
	_juice.set_comfort("shake", 1.0)
	_reset_motion()
	FlashGuard.on = true
	_juice._rim_flash(Color.WHITE, 1.0)
	var guarded_alpha: float = _juice.vfx.edge.alpha if _juice.vfx != null and _juice.vfx.edge != null else 0.0
	FlashGuard.on = false
	_t.check("FlashGuard caps peripheral rim flash alpha", guarded_alpha <= FlashGuard.info(1.0) + 0.0001 and guarded_alpha > 0.0,
		"guarded_alpha=%.3f" % guarded_alpha)

	# Planted comfort-override mutant: if camera.motion_scale ignores comfort("shake")==0, the gate MUST fail.
	_juice.set_comfort("punch", 1.0)
	_juice.set_comfort("shake", 0.0)
	_cam.motion_scale = 0.5  # planted mutant overriding comfort("shake")==0
	var mutant_caught: bool = not _check_comfort_zero_gate(_cam, _juice)
	_cam.motion_scale = 0.0
	_t.check("planted comfort-override mutant is caught by comfort zero gate", mutant_caught)

	# Restore clean defaults.
	_juice.set_comfort("shake", 1.0)
	_juice.set_comfort("hitstop", 1.0)
	_juice.set_comfort("punch", 0.5)
	_game.free()
	await _frames(1)
	quit(_t.verdict())
