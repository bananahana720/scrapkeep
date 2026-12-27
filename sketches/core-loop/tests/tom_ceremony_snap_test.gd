extends SceneTree


const RewardView := preload("res://src/ui/reward_view.gd")
const RewardCeremony := preload("res://src/presentation/reward_ceremony.gd")
const PanelFx := preload("res://src/presentation/panel_fx.gd")
const MenuSounds := preload("res://src/presentation/menu_sounds.gd")
const TreeCard := preload("res://src/ui/tree_card.gd")
const ShopTile := preload("res://src/ui/shop_tile.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

const MIN_SNAP_S := 0.095
const MAX_SNAP_S := 0.120

var _t := T.new("tom_ceremony_snap_test")


func _in_snap_band(seconds: float) -> bool:
	return seconds >= MIN_SNAP_S and seconds <= MAX_SNAP_S


func _reset_motion() -> void:
	RewardView.reduced_motion = false
	UiTokens.reduced_motion = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_reset_motion()
	_check_reward_view_cadence()
	await _check_tree_card_snap()
	await _check_shop_tile_snap()
	_check_menu_sounds_and_panel_fx()
	_check_why_callout_and_ceremony()
	_reset_motion()
	quit(_t.verdict())


func _check_reward_view_cadence() -> void:
	_t.check("RV-1 focus/stamp/rim cadences sit in 95-120 ms band",
		_in_snap_band(RewardView.FOCUS_SNAP_S) and _in_snap_band(RewardView.STAMP_SNAP_S) and _in_snap_band(RewardView.RIM_POP_S),
		"focus=%.3f stamp=%.3f rim=%.3f" % [RewardView.FOCUS_SNAP_S, RewardView.STAMP_SNAP_S, RewardView.RIM_POP_S])
	var mid := RewardView.spring_snap(0.65, false)
	var end := RewardView.spring_snap(1.0, false)
	_t.check("RV-2 spring_snap gives subtle overshoot and settles cleanly to 1.0",
		mid > 0.95 and mid <= 1.08 and is_equal_approx(end, 1.0),
		"mid=%.4f end=%.4f" % [mid, end])
	var stamp_mid := RewardView.stamp_scale(RewardView.FOCUS_SNAP_S * 0.45, RewardView.FOCUS_SNAP_S, false)
	var stamp_done := RewardView.stamp_scale(RewardView.FOCUS_SNAP_S * 0.45 + RewardView.STAMP_SNAP_S, RewardView.FOCUS_SNAP_S, false)
	_t.check("RV-3 stamp slams from >1.15 down to 1.0 over STAMP_SNAP_S",
		stamp_mid >= 1.18 and is_equal_approx(stamp_done, 1.0),
		"start=%.3f done=%.3f" % [stamp_mid, stamp_done])
	var pop_peak := RewardView.rim_pop(RewardView.FOCUS_SNAP_S, RewardView.FOCUS_SNAP_S, false)
	var pop_after := RewardView.rim_pop(RewardView.FOCUS_SNAP_S + RewardView.RIM_POP_S + 0.01, RewardView.FOCUS_SNAP_S, false)
	_t.check("RV-4 rarity rim pop peaks at land and clears after RIM_POP_S",
		is_equal_approx(pop_peak, 1.0) and is_equal_approx(pop_after, 0.0),
		"peak=%.3f after=%.3f" % [pop_peak, pop_after])
	UiTokens.reduced_motion = true
	var rm_snap := RewardView.spring_snap(0.0, RewardView.is_reduced_motion())
	var rm_stamp := RewardView.stamp_scale(0.0, RewardView.FOCUS_SNAP_S, RewardView.is_reduced_motion())
	var rm_pop := RewardView.rim_pop(RewardView.FOCUS_SNAP_S, RewardView.FOCUS_SNAP_S, RewardView.is_reduced_motion())
	_t.check("RV-5 reduced_motion settles at 0 ms with zero pop",
		RewardView.is_reduced_motion() and is_equal_approx(rm_snap, 1.0) and is_equal_approx(rm_stamp, 1.0) and is_equal_approx(rm_pop, 0.0),
		"snap=%.3f stamp=%.3f pop=%.3f" % [rm_snap, rm_stamp, rm_pop])
	UiTokens.reduced_motion = false
	_t.check("RV-trap floaty 350 ms cadence is rejected", not _in_snap_band(0.35), "0.35 s outside [0.095, 0.120]")


func _check_tree_card_snap() -> void:
	var row := {"id": "test_snap", "name": "Arc Coil", "effect": "Hits chain +1 bolt.", "icon": "cat_weapon", "key": "weapon"}
	var card := TreeCard.new(row, "key_1", Palette.AMBER, 2, false, false)
	root.add_child(card)
	await process_frame
	_t.check("TC-1 cadence constants in 95-120 ms band",
		_in_snap_band(TreeCard.FOCUS_SNAP_S) and _in_snap_band(TreeCard.STAMP_SNAP_S),
		"focus=%.3f stamp=%.3f" % [TreeCard.FOCUS_SNAP_S, TreeCard.STAMP_SNAP_S])
	card.grab_focus()
	card._process(TreeCard.FOCUS_SNAP_S * 0.5)
	var mid_lift := card.focus_lift()
	card._process(TreeCard.FOCUS_SNAP_S * 0.6)
	var full_lift := card.focus_lift()
	_t.check("TC-2 focus settles within 115 ms and applies socket focus pop without mutating Control.scale",
		mid_lift > 0.35 and mid_lift < 0.9 and is_equal_approx(full_lift, 1.0) and card.focus_pop_scale() > 1.03 and card.scale == Vector2.ONE,
		"mid=%.3f full=%.3f pop=%.3f scale=%s" % [mid_lift, full_lift, card.focus_pop_scale(), card.scale])
	card.mark_taken()
	card._process(TreeCard.STAMP_SNAP_S + 0.01)
	_t.check("TC-3 mark_taken stamp settles cleanly within STAMP_SNAP_S",
		card.is_taken() and is_equal_approx(card.stamp_progress(), 1.0),
		"taken=%s stamp=%.3f" % [card.is_taken(), card.stamp_progress()])
	var rm_card := TreeCard.new(row, "key_2", Palette.AMBER, 1, false, false)
	root.add_child(rm_card)
	await process_frame
	UiTokens.reduced_motion = true
	rm_card.grab_focus()
	rm_card._process(0.001)
	rm_card.mark_taken()
	_t.check("TC-4 reduced_motion settles focus and stamp at 0 ms with pop 1.0 and scale 1.0",
		is_equal_approx(rm_card.focus_lift(), 1.0) and is_equal_approx(rm_card.focus_pop_scale(), 1.0) and rm_card.scale == Vector2.ONE and is_equal_approx(rm_card.stamp_progress(), 1.0),
		"lift=%.3f pop=%.3f scale=%s stamp=%.3f" % [rm_card.focus_lift(), rm_card.focus_pop_scale(), rm_card.scale, rm_card.stamp_progress()])
	var trap_scale_ok := rm_card.scale.is_equal_approx(Vector2.ONE) and is_equal_approx(rm_card.focus_pop_scale(), 1.0)
	_t.check("TC-trap reduced_motion has zero decorative scale overshoot", trap_scale_ok, "scale=%s pop=%.3f" % [rm_card.scale, rm_card.focus_pop_scale()])
	UiTokens.reduced_motion = false
	card.queue_free()
	rm_card.queue_free()


func _check_shop_tile_snap() -> void:
	var rec := {"id": "arc_coil", "name": "Arc Coil", "kind": "shelf", "rarity": "relic", "icon": "cat_weapon", "price": 120, "state": "ok"}
	var tile := ShopTile.new(rec)
	root.add_child(tile)
	await process_frame
	_t.check("ST-1 cadence constants in 95-120 ms band",
		_in_snap_band(ShopTile.FOCUS_SNAP_S) and _in_snap_band(ShopTile.STAMP_SNAP_S),
		"focus=%.3f stamp=%.3f" % [ShopTile.FOCUS_SNAP_S, ShopTile.STAMP_SNAP_S])
	tile.grab_focus()
	tile._process(0.016)
	var pop_on_focus := tile.rim_pop_strength()
	tile._process(ShopTile.FOCUS_SNAP_S)
	_t.check("ST-2 focus pops rarity rim and settles within 115 ms",
		pop_on_focus > 0.5 and is_equal_approx(tile.focus_lift(), 1.0) and tile.price_shown() and tile.drawn_words() == PackedStringArray(["120"]),
		"pop=%.3f lift=%.3f words=%s" % [pop_on_focus, tile.focus_lift(), tile.drawn_words()])
	tile.stamp_confirm()
	_t.check("ST-3 stamp_confirm triggers tactile rim pop",
		tile.rim_pop_strength() >= 0.95, "rim_pop=%.3f" % tile.rim_pop_strength())
	UiTokens.reduced_motion = true
	tile.release_focus()
	tile._process(0.001)
	tile.grab_focus()
	tile._process(0.001)
	_t.check("ST-4 reduced_motion settles at 0 ms with zero rim pop",
		is_equal_approx(tile.focus_lift(), 1.0) and is_equal_approx(tile.rim_pop_strength(), 0.0),
		"lift=%.3f pop=%.3f" % [tile.focus_lift(), tile.rim_pop_strength()])
	UiTokens.reduced_motion = false
	tile.queue_free()


func _check_menu_sounds_and_panel_fx() -> void:
	var ms := MenuSounds.new()
	ms.step(false, false, false, true)
	ms.focus_moved()
	var c1 := ms.step(true, false, false, true)
	var p1 := ms.tactile_pitch("menu_move")
	ms.focus_moved()
	var c2 := ms.step(true, false, false, true)
	var p2 := ms.tactile_pitch("menu_move")
	_t.check("MS-1 consecutive focus moves lift tactile pitch cleanly",
		c1 == ["menu_move"] and c2 == ["menu_move"] and p2 > p1 and ms.move_streak() == 2,
		"c1=%s c2=%s p1=%.3f p2=%.3f streak=%d" % [c1, c2, p1, p2, ms.move_streak()])
	ms.stamp_confirm()
	var c3 := ms.step(false, false, false, true)
	_t.check("MS-2 stamp_confirm fires one menu_confirm and resets streak",
		c3 == ["menu_confirm"] and ms.move_streak() == 0 and ms.last_cue() == "menu_confirm",
		"c3=%s streak=%d last=%s" % [c3, ms.move_streak(), ms.last_cue()])
	ms.stamp_confirm()
	ms.refused()
	var c_ref := ms.step(false, false, false, true)
	ms.stamp_confirm()
	var c_both := ms.step(false, true, false, true)
	_t.check("MS-trap refused suppresses confirm and accept+stamp never double-fires",
		c_ref.is_empty() and c_both == ["menu_confirm"],
		"refused=%s both=%s" % [c_ref, c_both])
	_t.check("PF-1 PanelFx settle_s respects normal vs reduced_motion and pentatonic pitch climbs",
		_in_snap_band(PanelFx.settle_s()) and PanelFx.confirm_pitch(4) > PanelFx.confirm_pitch(0),
		"settle=%.3f p0=%.3f p4=%.3f" % [PanelFx.settle_s(), PanelFx.confirm_pitch(0), PanelFx.confirm_pitch(4)])
	UiTokens.reduced_motion = true
	_t.check("PF-2 PanelFx settle_s is 0.0 under reduced_motion",
		is_equal_approx(PanelFx.settle_s(), 0.0), "settle=%.3f" % PanelFx.settle_s())
	UiTokens.reduced_motion = false


func _check_why_callout_and_ceremony() -> void:
	_t.check("WC-1 WhyCallout SNAP_S in 95-120 ms band",
		_in_snap_band(WhyCallout.SNAP_S), "snap=%.3f" % WhyCallout.SNAP_S)
	var src := FileAccess.get_file_as_string("res://src/ui/why_callout.gd")
	var literal := RegEx.create_from_string("Color\\(\\s*[-0-9.]+\\s*,\\s*[-0-9.]+\\s*,\\s*[-0-9.]+")
	_t.check("WC-2 WhyCallout holds zero Palette references and zero 3-float Color literals (WY2-7)",
		literal.search(src) == null and not src.contains("Palette."),
		"palette=%s literal=%s" % [src.contains("Palette."), literal.search(src) != null])
	_t.check("RC-1 RewardCeremony snap_cadence_ms matches normal (105 ms) and reduced_motion (0 ms)",
		RewardCeremony.snap_cadence_ms() == 105, "normal=%d" % RewardCeremony.snap_cadence_ms())
	UiTokens.reduced_motion = true
	_t.check("RC-2 RewardCeremony snap_cadence_ms is 0 under reduced_motion",
		RewardCeremony.snap_cadence_ms() == 0, "rm=%d" % RewardCeremony.snap_cadence_ms())
	UiTokens.reduced_motion = false
