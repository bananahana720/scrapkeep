extends SceneTree

const Capture := preload("res://tools/hud_contrast_capture.gd")
const Hud := preload("res://src/ui/hud.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")
const PickupLines := preload("res://src/ui/pickup_lines.gd")
const ChainCounter := preload("res://src/ui/chain_counter.gd")
const PartName := preload("res://src/ui/part_name.gd")
const RadioDial := preload("res://src/ui/radio_dial.gd")
const NixieRail := preload("res://src/ui/nixie_rail.gd")
const SpeedGlyph := preload("res://src/ui/speed_glyph.gd")
const LaunchCard := preload("res://src/ui/launch_card.gd")
const ObjectiveView := preload("res://src/ui/objective_view.gd")
const RunStatus := preload("res://src/ui/run_status.gd")
const Gauge := preload("res://src/ui/gauge.gd")
const RestartMeter := preload("res://src/ui/restart_meter.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const AimReticle := preload("res://src/ui/aim_reticle.gd")
const FirstSteps := preload("res://src/ui/first_steps.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

# UA-04 (principle P3): the arithmetic behind tools/hud_contrast_capture.gd, on synthetic frames, no
# GPU. A white word on a dark ground reaches the 4.5 line, a word a few levels from its ground does
# not, a drawn outline counts as what the glyph touches when it fills half the ring, and an empty or unseen element scores nothing.

var _t := T.new("hud_contrast_measure_test")
const AREA := Rect2i(0, 0, 40, 40)


class DummyWarden:
	extends Node3D
	var family := "keeper"
	func fight() -> String:
		return "posture"
	func is_dead() -> bool:
		return false


static func _blend(bg: Color, fg: Color) -> Color:
	return Color(fg.r * fg.a + bg.r * (1.0 - fg.a), fg.g * fg.a + bg.g * (1.0 - fg.a), fg.b * fg.a + bg.b * (1.0 - fg.a), 1.0)


func _outlined_icon_shot(bg: Color, plate_bg: Color, fg: Color) -> Array:
	var ground := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	ground.fill(bg)
	var shot := ground.duplicate()
	shot.fill_rect(Rect2i(9, 9, 22, 22), _blend(bg, Color(0.0, 0.0, 0.0, 0.90)))
	var plate := _blend(bg, plate_bg)
	shot.fill_rect(Rect2i(10, 10, 20, 20), plate)
	shot.fill_rect(Rect2i(14, 14, 12, 12), _blend(plate, fg))
	return [shot, ground]


func _ground() -> Image:
	var image := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(Color8(60, 60, 60))
	return image


func _initialize() -> void:
	_t.near("white against black is 21 to 1", Capture.ratio(Capture.luminance(Color.WHITE), Capture.luminance(Color.BLACK)), 21.0)
	_t.near("white's luminance is 1", Capture.luminance(Color.WHITE), 1.0)
	_t.near("mid grey 119 has luminance 0.184", Capture.luminance(Color8(119, 119, 119)), 0.184, 0.002)

	var ground := _ground()
	var white := _ground()
	white.fill_rect(Rect2i(15, 15, 10, 10), Color.WHITE)
	var good := Capture.measure(white, ground, AREA, Color.WHITE)
	_t.check("a white word on a dark ground is scored", good["scored"], str(good))
	_t.check("and reaches the word line", good["contrast"] >= Capture.WORD_LINE, str(good))
	_t.eq("it found its 100 glyph pixels", good["glyph_px"], 100)

	var close := _ground()
	close.fill_rect(Rect2i(15, 15, 10, 10), Color8(70, 70, 70))
	var bad := Capture.measure(close, ground, AREA, Color8(70, 70, 70))
	_t.check("planted: a word 10 levels from its ground is scored", bad["scored"], str(bad))
	_t.check("planted: and falls under the word line", bad["contrast"] < Capture.WORD_LINE and bad["contrast"] < 1.5, str(bad))
	_t.check("planted: and under the mark line", bad["contrast"] < Capture.MARK_LINE)

	# A slate glyph with a black outline two pixels wide over a mid ground: the outline is what it touches.
	var mid := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	mid.fill(Color8(140, 120, 130))
	var outlined := mid.duplicate()
	outlined.fill_rect(Rect2i(11, 11, 18, 18), Color8(0, 0, 0))
	outlined.fill_rect(Rect2i(13, 13, 14, 14), Color8(111, 127, 143))
	var out_rec := Capture.measure(outlined, mid, AREA, Color8(111, 127, 143))
	var bare := mid.duplicate()
	bare.fill_rect(Rect2i(13, 13, 14, 14), Color8(111, 127, 143))
	var bare_rec := Capture.measure(bare, mid, AREA, Color8(111, 127, 143))
	_t.check("an outlined glyph scores against its outline, above the bare glyph's score", out_rec["scored"] and bare_rec["scored"] and out_rec["contrast"] > bare_rec["contrast"] + 1.0, "%s vs %s" % [out_rec["contrast"], bare_rec["contrast"]])
	_t.check("its ground ratio is the same either way", is_equal_approx(out_rec["ground_contrast"], bare_rec["ground_contrast"]), "%s vs %s" % [out_rec["ground_contrast"], bare_rec["ground_contrast"]])
	_t.eq("a two-pixel outline fills two thirds of the three-pixel ring, so the outline judges", out_rec.get("surround", ""), "outline")
	# A one-pixel outline fills about a third of the ring: the ground shows through, so the whole ring judges.
	var thin := mid.duplicate()
	thin.fill_rect(Rect2i(12, 12, 16, 16), Color8(0, 0, 0))
	thin.fill_rect(Rect2i(13, 13, 14, 14), Color8(111, 127, 143))
	var thin_rec := Capture.measure(thin, mid, AREA, Color8(111, 127, 143))
	_t.eq("a one-pixel outline is judged with the ground around it", thin_rec.get("surround", ""), "ring")
	_t.check("and scores under the full outline's score", thin_rec["contrast"] < out_rec["contrast"] - 1.0, "%s vs %s" % [thin_rec["contrast"], out_rec["contrast"]])
	# A three-pixel outline whose inner two pixels blend slate into black, the way a font rasterises:
	# the blend is not what the eye reads against, so the solid outer pixel judges.
	var soft := mid.duplicate()
	soft.fill_rect(Rect2i(10, 10, 20, 20), Color8(0, 0, 0))
	soft.fill_rect(Rect2i(11, 11, 18, 18), Color8(40, 46, 52))
	soft.fill_rect(Rect2i(12, 12, 16, 16), Color8(75, 86, 97))
	soft.fill_rect(Rect2i(13, 13, 14, 14), Color8(111, 127, 143))
	var soft_rec := Capture.measure(soft, mid, AREA, Color8(111, 127, 143))
	_t.eq("a blended outline is still judged as an outline", soft_rec.get("surround", ""), "outline")
	_t.check("and scores as slate against its solid black (5.1), not against its blend", absf(soft_rec["contrast"] - out_rec["contrast"]) < 0.2 and soft_rec["contrast"] > 4.5, "%s vs solid %s" % [soft_rec["contrast"], out_rec["contrast"]])
	_t.check("its ring ratio is its score", is_equal_approx(thin_rec["contrast"], thin_rec["ring_contrast"]), str(thin_rec))

	# A mark (alpha below zero): every changed pixel is the glyph.
	var mark := Capture.measure(white, ground, AREA, Color(0, 0, 0, -1))
	_t.check("a white mark on a dark ground reaches the 3 line", mark["scored"] and mark["contrast"] >= Capture.MARK_LINE, str(mark))

	_t.check("nothing drawn is not scored", not Capture.measure(ground.duplicate(), ground, AREA, Color.WHITE)["scored"])
	var speck := _ground()
	speck.fill_rect(Rect2i(5, 5, 2, 2), Color.WHITE)
	_t.check("a glyph under 8 pixels is not scored", not Capture.measure(speck, ground, AREA, Color.WHITE)["scored"])
	# A pixel that differs from the ground but not in the word's own colour is not the glyph.
	var other := _ground()
	other.fill_rect(Rect2i(15, 15, 10, 10), Color8(200, 0, 0))
	_t.check("a changed region that is not the word's colour is not scored as the word", not Capture.measure(other, ground, AREA, Color.WHITE)["scored"])

	# W1-118: textured mark with dark backing plate on sand ground holds >= 3:1; bare mark fails.
	var sand := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	sand.fill(Palette.SANDSTONE)
	var bare_mark := sand.duplicate()
	bare_mark.fill_rect(Rect2i(14, 14, 12, 12), Palette.SLATE_INK)
	var bare_mark_rec := Capture.measure(bare_mark, sand, AREA, Color(0, 0, 0, -1))
	_t.check("W1-118: bare slate-ink mark on sandstone fails 3:1",
		bare_mark_rec["scored"] and bare_mark_rec["contrast"] < Capture.MARK_LINE, str(bare_mark_rec))
	var plated_mark := sand.duplicate()
	plated_mark.fill_rect(Rect2i(10, 10, 20, 20), Palette.CHARCOAL)
	plated_mark.fill_rect(Rect2i(14, 14, 12, 12), Palette.SLATE_INK)
	var plated_mark_rec := Capture.measure(plated_mark, sand, AREA, Color(0, 0, 0, -1))
	_t.check("W1-118: plated slate-ink mark isolates foreground from dark backing plate and passes 3:1",
		plated_mark_rec["scored"] and plated_mark_rec.get("surround", "") == "outline" and plated_mark_rec["contrast"] >= Capture.MARK_LINE,
		str(plated_mark_rec))

	# W1-118: custom draw_string palette scoring on dark panel backing.
	var drawn_panel := sand.duplicate()
	drawn_panel.fill_rect(Rect2i(4, 8, 32, 24), Palette.CHARCOAL)
	drawn_panel.fill_rect(Rect2i(8, 12, 8, 8), Palette.SAND)
	drawn_panel.fill_rect(Rect2i(20, 12, 8, 8), Palette.AMBER)
	var drawn_rec := Capture.measure_palette(drawn_panel, sand, AREA, [Palette.SAND, Palette.AMBER])
	_t.check("W1-118: draw_string palette words score against dark panel above 4.5:1",
		drawn_rec["scored"] and drawn_rec["contrast"] >= Capture.WORD_LINE and drawn_rec["glyph_px"] == 128, str(drawn_rec))

	# W1-118: OutlinedIcon preserves TextureRect type, modulate, and attaches backing plate.
	var icon := Hud.OutlinedIcon.new()
	icon.size = Vector2(24, 24)
	icon.modulate = Palette.SLATE_INK
	var plate_child := icon.get_node_or_null("IconPlate")
	var plate_style := (plate_child as Panel).get_theme_stylebox("panel") as StyleBoxFlat
	_t.check("W1-118: OutlinedIcon stays TextureRect with modulate and dark backing plate",
		icon is TextureRect and icon.modulate.is_equal_approx(Palette.SLATE_INK) and plate_child is Panel and (plate_child as Control).show_behind_parent and plate_style != null)

	# W1-118: OutlinedIcon backing plate lifts SLATE, RUST, OLD_VERDIGRIS, SLATE_INK >= 3.0 on all backgrounds; planted CHARCOAL@0.92 + SLATE on BRIGHT_SKY fails.
	var bright_sky := Color("c8dce8")
	var planted_icon := _outlined_icon_shot(bright_sky, Color(Palette.CHARCOAL, 0.92), Palette.SLATE)
	var planted_icon_rec := Capture.measure(planted_icon[0], planted_icon[1], AREA, Color(0, 0, 0, -1))
	_t.check("W1-118: planted legacy CHARCOAL@0.92 IconPlate + SLATE on BRIGHT_SKY falls below 3:1",
		planted_icon_rec["scored"] and planted_icon_rec["contrast"] < Capture.MARK_LINE, str(planted_icon_rec))
	for bg in [Palette.SANDSTONE, bright_sky, Color.WHITE]:
		for fg in [Palette.SLATE, Palette.RUST, Palette.OLD_VERDIGRIS, Palette.SLATE_INK]:
			var shot_pair := _outlined_icon_shot(bg, plate_style.bg_color, fg)
			var fg_rec := Capture.measure(shot_pair[0], shot_pair[1], AREA, Color(0, 0, 0, -1))
			_t.check("W1-118: OutlinedIcon plate keeps %s >= 3:1 over %s" % [fg.to_html(false), bg.to_html(false)],
				fg_rec["scored"] and fg_rec["contrast"] >= Capture.MARK_LINE, str(fg_rec))
	_t.check("W1-118: companion_ready uses OLD_VERDIGRIS (>= 3:1)",
		EventKinds.UI_ROWS["companion_ready"]["color"].is_equal_approx(Palette.OLD_VERDIGRIS))
	icon.free()

	# W1-118: BossPlate and PickupLines expose word_colors() and score cleanly against dark plates.
	var warden := DummyWarden.new()
	var bp := BossPlate.new()
	bp.bind(warden)
	var bp_colors := Capture._word_colors(bp)
	var bp_shot := sand.duplicate()
	bp_shot.fill_rect(Rect2i(4, 8, 32, 24), Palette.CHARCOAL)
	bp_shot.fill_rect(Rect2i(10, 12, 16, 12), UiTokens.HANDS[UiTokens.Hand.OLD_WORKS].ink)
	var bp_rec := Capture.measure_palette(bp_shot, sand, AREA, bp_colors)
	_t.check("W1-118: BossPlate word_colors match OLD_WORKS ink and score >= 4.5:1",
		bp_colors.size() == 1 and bp_colors[0].is_equal_approx(UiTokens.HANDS[UiTokens.Hand.OLD_WORKS].ink) and bp_rec["scored"] and bp_rec["contrast"] >= Capture.WORD_LINE,
		str(bp_rec))
	bp.free()
	warden.free()

	var pl := PickupLines.new()
	pl.show_line("ARC COIL", Palette.ARC, 0, 2.0)
	var pl_colors := Capture._word_colors(pl)
	var pl_shot := sand.duplicate()
	pl_shot.fill_rect(Rect2i(4, 8, 32, 24), UiTokens.INK)
	pl_shot.fill_rect(Rect2i(10, 12, 16, 12), Palette.ARC)
	var pl_rec := Capture.measure_palette(pl_shot, sand, AREA, pl_colors)
	_t.check("W1-118: PickupLines word_colors match ARC tint and score >= 4.5:1",
		pl_colors.size() == 1 and pl_colors[0].is_equal_approx(Palette.ARC) and pl_rec["scored"] and pl_rec["contrast"] >= Capture.WORD_LINE,
		str(pl_rec))
	pl.free()

	# W1-118: Custom _draw() HUD controls & PartName.
	var cc := ChainCounter.new()
	_t.check("W1-118: hidden ChainCounter exposes no drawn_words", cc.drawn_words().is_empty())
	cc.step(0.016, 3)
	var cc_colors := Capture._word_colors(cc)
	_t.check("W1-118: active ChainCounter exposes drawn_words and tier word_colors",
		cc.drawn_words() == PackedStringArray(["×3"]) and cc_colors.size() == 1 and cc_colors[0].is_equal_approx(ChainCounter.tier_color(0)))
	cc.free()

	var cs := Hud.ConsumableSlot.new()
	_t.check("W1-118: empty ConsumableSlot is neither word nor mark", cs.drawn_words().is_empty() and not cs.drawn_marks())
	cs.set_belt(["cap_charge"], 1)
	var cs_colors := Capture._word_colors(cs)
	_t.check("W1-118: active ConsumableSlot exposes keycap words and BONE word_colors",
		cs.drawn_words().size() == 1 and cs_colors.size() == 1 and cs_colors[0].is_equal_approx(NixieRail.BONE) and not cs.drawn_marks())
	cs.free()

	var pn := PartName.new()
	pn.size = Vector2(1600.0, 900.0)
	pn.show_part("boost_coil")
	pn.follow(Vector2(640.0, 360.0))
	var pn_colors := Capture._word_colors(pn)
	_t.check("W1-118: oversized PartName exposes tight rect() and amber word_colors",
		pn.rect().has_area() and pn.rect().size.x < 400.0 and pn_colors.size() == 1 and pn_colors[0].is_equal_approx(EventKinds.role_color("amber")))
	pn.free()

	var rd := RadioDial.new()
	rd.visible = true
	rd.size = rd.target_size()
	rd.set("_read", {"call": "YARD", "dial": "104.2", "line": "Signals hold", "color": "ARC", "off": false, "pinned": true})
	_t.check("W1-118: RadioDial preserves WordBudget by omitting drawn_words()", not rd.has_method("drawn_words"))
	_t.check("W1-118: folded RadioDial exposes drawn_marks() and empty contrast_words()",
		rd.drawn_marks() and rd.contrast_words().is_empty())
	rd.swell()
	rd.size = rd.target_size()
	var rd_colors := Capture._word_colors(rd)
	_t.check("W1-118: active RadioDial exposes contrast_words() and word_colors()",
		not rd.drawn_marks() and rd.contrast_words().size() >= 3 and rd_colors.size() >= 2)
	rd.free()

	var nr := NixieRail.new()
	_t.check("W1-118: empty NixieRail reports drawn_marks() == false", not nr.drawn_marks())
	nr.free()
	var sg := SpeedGlyph.new()
	_t.check("W1-118: visible SpeedGlyph reports drawn_marks() == true", sg.drawn_marks())
	sg.free()

	var lc := LaunchCard.new()
	lc.visible = true
	lc.modulate.a = 1.0
	lc.color = Palette.ARC
	lc.title = "STAGE 1"
	_t.check("W1-118: LaunchCard word_colors uses lightened word_colour()",
		Capture._word_colors(lc)[0].is_equal_approx(LaunchCard.word_colour(Palette.ARC)))
	lc.free()

	var ov := ObjectiveView.new()
	ov.set_objective("res_scrap", "CLEAR SITE", Palette.SAND)
	ov.set_detour("res_scrap", "DETOUR", Palette.AMBER)
	_t.check("W1-118: ObjectiveView word_colors includes main and blended detour colors",
		Capture._word_colors(ov).size() == 2)
	ov.free()

	var rs := RunStatus.new()
	_t.check("W1-118: RunStatus word_colors matches SAND", Capture._word_colors(rs)[0].is_equal_approx(Palette.SAND))
	rs.free()

	var cog := Hud.CogChip.new()
	cog.set_hook(2)
	_t.check("W1-118: CogChip with hook exposes SAND and AMBER word_colors", Capture._word_colors(cog).size() == 2)
	cog.free()

	var gg := Gauge.new("res_health", 120.0, false, "HEALTH")
	gg.set_reading(1.0, Palette.ARC, "100")
	_t.check("W1-118: Gauge word_colors matches gauge color", Capture._word_colors(gg)[0].is_equal_approx(Palette.ARC))
	gg.free()

	var rm := RestartMeter.new()
	rm.set_fraction(0.5)
	_t.check("W1-118: RestartMeter word_colors matches ACCENT", Capture._word_colors(rm)[0].is_equal_approx(UiTokens.ACCENT))
	rm.free()

	var ab := AbilityBar.new()
	ab.slots = [{"id": "a", "key": "key_1", "state": "ready", "selected": true, "icon": "res_scrap", "cooldown_frac": 0.0}]
	_t.check("W1-118: AbilityBar word_colors exposes selected cap ink", not Capture._word_colors(ab).is_empty())
	ab.free()

	var piece := WhyCallout.Piece.new()
	piece.color = Palette.ARC
	piece.label = "WRECK"
	_t.check("W1-118: WhyCallout.Piece word_colors matches lightened color",
		Capture._word_colors(piece)[0].is_equal_approx(Palette.ARC.lightened(0.35)))
	piece.free()

	var ar := AimReticle.new()
	ar.meter_full = true
	_t.check("W1-118: AimReticle word_colors matches meter_rim(true)",
		Capture._word_colors(ar)[0].is_equal_approx(AimReticle.meter_rim(true)))
	ar.free()

	var fs := FirstSteps.new()
	var kg := KeyGlyphs.new()
	var em := EdgeMarkers.new()
	_t.check("W1-118: FirstSteps, KeyGlyphs, EdgeMarkers expose word_rects() and word_colors()",
		fs.has_method("word_rects") and fs.has_method("word_colors") and kg.has_method("word_rects") and kg.has_method("word_colors") and em.has_method("word_rects") and em.has_method("word_colors"))
	fs.free()
	kg.free()
	em.free()

	# W1-118: unscored visible elements fail capture instead of being silently skipped.
	_t.check("W1-118: is_unscored_failure flags unscored visible elements and ignores not-shown/off-screen/scored",
		Capture.is_unscored_failure({"scored": false})
		and Capture.is_unscored_failure({"scored": false, "why": "unscored"})
		and not Capture.is_unscored_failure({"scored": false, "why": "not shown"})
		and not Capture.is_unscored_failure({"scored": false, "why": "off screen"})
		and not Capture.is_unscored_failure({"scored": true, "contrast": 5.0}))
	quit(_t.verdict())
