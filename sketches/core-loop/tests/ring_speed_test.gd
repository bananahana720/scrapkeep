extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const RingRows := preload("res://src/core/ring_rows.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")

# Measures ball planar speed before and after each ring kind (line, repair, dear),
# both affordable and too poor, at 15, 25, and 40 m/s, at 60, 90, and 120 Hz.
# Also verifies price shown == price paid, 1.6x repeat price on line rings,
# repair heals 1/3 max_hp, and dear ring does not close free reward gates.

const SPEEDS := [15.0, 25.0, 40.0]
const RATES := [60, 90, 120]
const TOLERANCE := 0.15
const APPROACH := 14.0
const SETTLE_S := 0.10
const LANE_X := -62.0
const HOOP_Z := -70.0
const PART := "hot_rivets"
const RELIC := "quick_fuse"

var _game
var _build
var _source := Intent.Scripted.new()
var _failures := 0
var _cases: Array[Dictionary] = []
var _idx := 0
var _phase := "boot"
var _wait := 0
var _fab := {}
var _before := 0.0
var _cogs_before := 0
var _hp_before := 0.0
var _parts_before := 0
var _shown_price := 0
var _gates_were_open := false
var _ticks := 0
var _results: Array[String] = []


func _initialize() -> void:
	for hz in RATES:
		for speed in SPEEDS:
			for kind in ["line", "repair", "dear"]:
				for afford in [true, false]:
					_cases.append({"hz": hz, "speed": speed, "kind": kind, "afford": afford})
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_ticks += 1
	if _ticks > 120 * 120:
		_report("timeout", false, "stalled at case %d phase %s" % [_idx, _phase])
		return _finish()
	match _phase:
		"boot":
			_game.ctx.calm = true
			_game.player.source = _source
			_game.flow.press_start()
			_game.flow.choose_class(0)
			_build = _game.ctx.build
			_phase = "settle"
		"settle":
			_wait += 1
			if _wait == 10:
				_start_next()
		"approach":
			_game.run.since_damage = 0.0
			if _along() < -1.5:
				_before = _planar()
				_hp_before = _game.run.hp
			if _along() > 0.0:
				_phase = "after"
				_wait = 0
		"after":
			_game.run.since_damage = 0.0
			_wait += 1
			var settle_ticks := maxi(2, roundi(SETTLE_S * float(Engine.physics_ticks_per_second)))
			if _wait >= settle_ticks:
				_check_current()
				_idx += 1
				if _idx >= _cases.size():
					_check_repeat_price()
					_check_repair_sign_states()
					_check_material_reuse()
					_phase = "badge_bounds"
					_wait = 0
					return false
				_start_next()
		"badge_bounds":
			_phase = "badge_bounds_done"
			_check_badge_bounds.call_deferred()
	return false


func _start_next() -> void:
	var c: Dictionary = _cases[_idx]
	Engine.physics_ticks_per_second = int(c["hz"])
	_build.fabricators.clear()
	_build.scrap.clear()
	_build.gates.close()
	var at: Vector3 = _game.ctx.terrain.drop_point(LANE_X, HOOP_Z, 0.0)
	var facing := Vector3(0.0, 0.0, 1.0)
	var kind := String(c["kind"])
	if kind == "repair":
		_fab = _build.fabricators.add_repair_ring(at, facing, 1)
		_game.run.hp = _game.run.max_hp * 0.4
		_game.run.since_damage = 0.0
	elif kind == "dear":
		_fab = _build.fabricators.add_dear_ring(at, facing, RELIC, 1)
		_build.gates.open(["hot_rivets", "slag_rounds"], at + Vector3(-16.0, 0.0, 0.0), facing, _game.run.parts)
	else:
		_fab = _build.fabricators.add_at(at, facing, PART, 1)
	_shown_price = int(_build.fabricators.price_of(_fab, _game.run.parts))
	if bool(c["afford"]):
		_game.run.cogs = _shown_price + 25
	else:
		_game.run.cogs = maxi(0, _shown_price - 1)
	_cogs_before = _game.run.cogs
	_hp_before = _game.run.hp
	_parts_before = _game.run.parts.size()
	_gates_were_open = _build.gates.is_open()
	var start := at - facing * APPROACH
	var spawn_at: Vector3 = _game.ctx.terrain.drop_point(start.x, start.z, 1.05)
	_game.player.reset_to(spawn_at, facing * float(c["speed"]))
	_game.player.body().global_position = spawn_at
	_game.camera.snap(facing)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	_before = float(c["speed"])
	_phase = "approach"


func _check_current() -> void:
	var c: Dictionary = _cases[_idx]
	var after := _planar()
	var pct := (after - _before) / maxf(0.1, _before) * 100.0
	var speed_ok := _before > 0.1 and absf(after - _before) / _before <= TOLERANCE
	var kind := String(c["kind"])
	var afford := bool(c["afford"])
	var tag := "%dHz %.0fm/s %s %s" % [int(c["hz"]), float(c["speed"]), kind, "buy" if afford else "poor"]
	var econ_ok := false
	var extra := ""
	if afford:
		econ_ok = _game.run.cogs == _cogs_before - _shown_price
		if kind == "repair":
			var want_hp := minf(_game.run.max_hp, _hp_before + _game.run.max_hp * RingRows.REPAIR_SHARE)
			econ_ok = econ_ok and absf(_game.run.hp - want_hp) < 0.5 and bool(_fab.get("closed", false))
			extra = "hp %.1f->%.1f" % [_hp_before, _game.run.hp]
		elif kind == "dear":
			econ_ok = econ_ok and _game.run.parts.size() == _parts_before + 1 and bool(_fab.get("closed", false)) and (_gates_were_open and _build.gates.is_open())
			extra = "gates_still_open=%s" % str(_build.gates.is_open())
		else:
			econ_ok = econ_ok and _game.run.parts.size() == _parts_before + 1 and float(_fab.get("restock", 0.0)) > 0.0
			extra = "restock=%.2f" % float(_fab.get("restock", 0.0))
	else:
		econ_ok = _game.run.cogs == _cogs_before and _game.run.parts.size() == _parts_before
		if kind == "repair":
			econ_ok = econ_ok and absf(_game.run.hp - _hp_before) < 0.01
		extra = "no_debit=true"
	var ok := speed_ok and econ_ok
	var line := "%s | %.2f -> %.2f m/s (%+.1f%%) | cogs %d->%d (price %d) | %s" % [tag, _before, after, pct, _cogs_before, _game.run.cogs, _shown_price, extra]
	_results.append(line)
	_report(tag, ok, line)


func _check_repeat_price() -> void:
	var at: Vector3 = _game.ctx.terrain.drop_point(LANE_X, HOOP_Z, 0.0)
	var fab: Dictionary = _build.fabricators.add_at(at, Vector3(0.0, 0.0, 1.0), PART, 1)
	var p0: int = _build.fabricators.price_of(fab, [])
	_build.fabricators.sold(fab)
	var p1: int = _build.fabricators.price_of(fab, [])
	var expected := int(round(float(p0) * RingRows.LINE_REPEAT_GROWTH))
	_report("line repeat 1.6x", p0 == 300 and p1 == expected, "price %d -> %d (expected %d)" % [p0, p1, expected])
	_report("stage 6 has no dear ring", RingRows.dear_price(6) == 0, "stage 6 dear_price=%d" % RingRows.dear_price(6))
	# Planted teleport across ring plane from +35m to -120m must not phantom-buy.
	_build.fabricators.clear()
	var tele_fab: Dictionary = _build.fabricators.add_at(at, Vector3(0.0, 0.0, 1.0), PART, 1)
	_build.fabricators.step(at + Vector3(0.0, 0.0, 35.0), 0.011, 500, [])
	_build.fabricators.step(at + Vector3(0.0, 0.0, 35.0), 0.011, 500, [])
	var phantom: Array = _build.fabricators.step(at + Vector3(0.0, 0.0, -120.0), 0.011, 500, [])
	_report("teleport across plane does not phantom-buy", phantom.is_empty(), "crossings=%d" % phantom.size())


func _check_repair_sign_states() -> void:
	_build.fabricators.clear()
	var at: Vector3 = _game.ctx.terrain.drop_point(LANE_X, HOOP_Z, 0.0)
	var fab: Dictionary = _build.fabricators.add_repair_ring(at, Vector3(0.0, 0.0, 1.0), 1)
	_build.fabricators.step(at + Vector3(0.0, 0.0, -25.0), 0.016, 5000, [], 100.0, 100.0)
	var full_flag := bool(fab.get("full_hull", false))
	var full_state: String = Fabricators.sign_state(fab)
	_report("repair sign state hull full", full_flag and full_state == "full",
		"cogs=5000 hp=100/100 -> full_hull=%s sign_state=%s" % [str(full_flag), full_state])
	_build.fabricators.step(at + Vector3(0.0, 0.0, -25.0), 0.016, 5000, [], 50.0, 100.0)
	var buy_flag := bool(fab.get("full_hull", false))
	var buy_state: String = Fabricators.sign_state(fab)
	_report("repair sign state can buy", (not buy_flag) and buy_state == "buy",
		"cogs=5000 hp=50/100 -> full_hull=%s sign_state=%s" % [str(buy_flag), buy_state])
	_build.fabricators.step(at + Vector3(0.0, 0.0, -25.0), 0.016, 0, [], 50.0, 100.0)
	var poor_flag := bool(fab.get("full_hull", false))
	var poor_state: String = Fabricators.sign_state(fab)
	_report("repair sign state too poor", (not poor_flag) and poor_state == "poor",
		"cogs=0 hp=50/100 -> full_hull=%s sign_state=%s" % [str(poor_flag), poor_state])


func _check_material_reuse() -> void:
	_build.fabricators.clear()
	var at: Vector3 = _game.ctx.terrain.drop_point(LANE_X, HOOP_Z, 0.0)
	var fab: Dictionary = _build.fabricators.add_at(at, Vector3(0.0, 0.0, 1.0), PART, 1)
	_build.fabricators.step(at + Vector3(0.0, 0.0, -25.0), 0.016, 0, [])
	var topper: MeshInstance3D = (fab["topper_meshes"] as Array)[0]
	var chevron: MeshInstance3D = (fab["chevrons"] as Array)[0]
	var mat0: int = topper.material_override.get_instance_id()
	var chev0: int = chevron.material_override.get_instance_id()
	for c in [1, 5, 25, 100, 299]:
		_build.fabricators.step(at + Vector3(0.0, 0.0, -25.0), 0.016, c, [])
	var mat_poor: int = topper.material_override.get_instance_id()
	var chev_poor: int = chevron.material_override.get_instance_id()
	_build.fabricators.step(at + Vector3(0.0, 0.0, -25.0), 0.016, 500, [])
	var mat_buy: int = topper.material_override.get_instance_id()
	var chev_buy: int = chevron.material_override.get_instance_id()
	_build.fabricators.step(at + Vector3(0.0, 0.0, -25.0), 0.016, 900, [])
	var mat_buy2: int = topper.material_override.get_instance_id()
	_report("materials reused across cog changes", mat0 == mat_poor and chev0 == chev_poor and mat_buy != mat0 and chev_buy != chev0 and mat_buy == mat_buy2,
		"poor %d==%d chev %d==%d, buy %d!=%d buy2 %d==%d" % [mat0, mat_poor, chev0, chev_poor, mat_buy, mat0, mat_buy2, mat_buy])


func _check_badge_bounds() -> void:
	var sizes := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(2560, 1080)]
	for sz in sizes:
		var sv := SubViewport.new()
		sv.size = sz
		sv.own_world_3d = true
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(sv)
		var cam := Camera3D.new()
		cam.fov = 62.0
		cam.current = true
		sv.add_child(cam)
		var fabs := Fabricators.new()
		sv.add_child(fabs)
		await process_frame
		var at := Vector3.ZERO
		var fab: Dictionary = fabs.add_at(at, Vector3(0.0, 0.0, 1.0), PART, 1)
		var topper_y := Fabricators.RING * 2.0 - Fabricators.SINK + 1.85
		var anchor_y := Fabricators.RING * 2.0 - Fabricators.SINK + 5.5
		# Close view: topper is visible near top, unprojected anchor sits inside/above top band.
		var cam_close := Vector3(0.0, 3.8, -11.5)
		cam.global_position = cam_close
		cam.look_at(Vector3(0.0, 4.8, 0.0), Vector3.UP)
		fabs.step(cam_close, 0.016, 500, [])
		var canvas: Control = fabs.get_node("RingSignLayer/RingSigns")
		var top_band_end: float = ScreenRegions.rect("top", Vector2(sz)).end.y
		canvas.queue_redraw()
		await process_frame
		await process_frame
		var rect: Rect2 = fabs.sign_rect(fab)
		var anchor_screen: Vector2 = cam.unproject_position(at + Vector3.UP * anchor_y)
		var topper_screen: Vector2 = cam.unproject_position(at + Vector3.UP * topper_y)
		var close_ok := rect.size.x > 0.0 and rect.size.y > 0.0 and rect.position.y >= top_band_end and rect.end.y <= float(sz.y) and anchor_screen.y < top_band_end + 30.0
		_report("badge below top band %dx%d" % [sz.x, sz.y], close_ok,
			"rect=%s top_band_end=%.1f anchor_y=%.1f topper_y=%.1f" % [rect, top_band_end, anchor_screen.y, topper_screen.y])
		# Too close: topper leaves top edge of screen -> badge must hide.
		var cam_past := Vector3(0.0, 3.8, -4.0)
		cam.global_position = cam_past
		cam.look_at(Vector3(0.0, 3.8, 0.0), Vector3.UP)
		fabs.step(cam_past, 0.016, 500, [])
		canvas.queue_redraw()
		await process_frame
		await process_frame
		var hidden_rect: Rect2 = fabs.sign_rect(fab)
		_report("badge hides when topper offscreen %dx%d" % [sz.x, sz.y], hidden_rect.size == Vector2.ZERO,
			"rect=%s topper_y=%.1f" % [hidden_rect, cam.unproject_position(at + Vector3.UP * topper_y).y])
		sv.queue_free()
	await process_frame
	_badge_keeps_off_cards()
	_finish()


# The price badge is drawn over the HUD, so it steps off any card, and a card never hides it.
func _badge_keeps_off_cards() -> void:
	var screen := Vector2(1600.0, 900.0)
	var want := Rect2(700.0, 200.0, 180.0, 60.0)
	var clear: Dictionary = Fabricators.beside_cards(want, screen, [Rect2(20.0, 600.0, 300.0, 80.0)], 0)
	_report("badge stays put with no card in the way", clear["rect"] == want and clear["side"] == 0, str(clear))
	var card := Rect2(650.0, 150.0, 300.0, 120.0)
	var moved: Dictionary = Fabricators.beside_cards(want, screen, [card], 0)
	var spot: Rect2 = moved["rect"]
	_report("badge steps off a card", spot.has_area() and not spot.intersects(card) and Rect2(Vector2.ZERO, screen).encloses(spot), str(moved))
	var past := Rect2(Vector2(want.position.x, card.end.y + 10.0), want.size)
	var held: Dictionary = Fabricators.beside_cards(past, screen, [card], int(moved["side"]))
	var fresh: Dictionary = Fabricators.beside_cards(past, screen, [card], 0)
	_report("badge holds its side until well clear", held["side"] != 0 and fresh["side"] == 0, "held %s, fresh %s" % [held, fresh])
	var whole: Dictionary = Fabricators.beside_cards(want, screen, [Rect2(Vector2.ZERO, screen)], 0)
	_report("badge hides under a card that takes the whole screen", not (whole["rect"] as Rect2).has_area(), str(whole))


func _planar() -> float:
	return _game.player.planar_velocity().length()


func _along() -> float:
	return (_game.player.ball_position() - (_fab["at"] as Vector3)).dot(_fab["facing"])


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _finish() -> bool:
	print("ring_speed_test: %s (%d cases)" % ["PASS" if _failures == 0 else "FAIL (%d)" % _failures, _cases.size()])
	_game.free()
	quit(0 if _failures == 0 else 1)
	return true
