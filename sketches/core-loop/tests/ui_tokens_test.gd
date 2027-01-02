extends SceneTree

const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const T := preload("res://tests/support/t.gd")

# The UI's tokens (src/ui/ui_tokens.gd): one spacing scale, five type sizes and five colours.
#   - the project theme file matches the tokens it is written from (tools/ui_theme_build.gd);
#   - every literal font size and container gap a UI script writes in src/ui is a step of the scale
#     (a size computed at run time is not read here);
#   - no UI script draws a gradient but the ones counted in GRADIENTS;
#   - every literal corner radius in src/ui is RADIUS, and no plate is charcoal at a hand-set alpha (W1-27);
#   - the HUD in play (HUD_FILES) sets every gap const on the spacing scale, and its marks draw the
#     five colours by their token names, never the palette's sand, charcoal or amber or a literal colour;
#   - the plate edge holds 3:1 on the plate and every word colour holds 4.5:1 (WCAG 2.2 AA, pass 4);
#   - planted bad cases (a literal 13 px, a gap of 10, a Gradient, radius 8, a 0.94 plate, a 14 px gap
#     const, a palette sand mark) are caught by the same scans.

const FONT_LITERAL := "font_size\", (\\d+)\\)|\\blabel\\((\\d+)[,)]|HORIZONTAL_ALIGNMENT_\\w+, [^,]+, (\\d+), |\\b_label\\((?:[^,()\\n]|\\([^()]*\\))+, (\\d+)[,)]"
const GAP_LITERAL := "constant_override\\(\"(?:separation|h_separation|v_separation)\", (\\d+)\\)"
const RADIUS_LITERAL := "set_corner_radius_all\\((\\d+)\\)"
# A plate filled by hand: a StyleBox or frame whose fill is charcoal at its own alpha.
const PLATE_LITERAL := "bg_color :?= Color\\(Palette\\.CHARCOAL, \\d*\\.\\d+\\)"
const GAP_CONST := "const \\w*GAP\\w* := (\\d+(?:\\.\\d+)?)\\b"
# Hazard stays: on the danger mark it is the world's warning colour, a meaning.
const MARK_COLOR := "Palette\\.(?:SAND|CHARCOAL|AMBER)\\b|Color\\(\\d"
# The HUD a player reads in play (W1-27): the skill bar, aim reticle, speed glyph, danger mark,
# the HUD's own layout and the pause menu's build read.
const HUD_FILES := ["ability_bar.gd", "aim_reticle.gd", "danger_mark.gd", "hud.gd", "build_read.gd"]
# Of those, the ones drawn as marks; their colours are the tokens by name.
const MARK_FILES := ["ability_bar.gd", "aim_reticle.gd", "danger_mark.gd"]
# Words laid on a picture need a backing with no edge in it: the ending's foot shade and credits fade.
const GRADIENTS := {"ending_sequence.gd": 2}

var _t := T.new("ui_tokens_test")


func _initialize() -> void:
	_theme_matches()
	_scans()
	_contrast()
	_nine_patch_hands()
	await _world_words()
	quit(_t.verdict())


func _theme_matches() -> void:
	_t.eq("the project theme is the tokens' file", ProjectSettings.get_setting("gui/theme/custom", ""), UiTokens.THEME_PATH)
	var saved: Theme = load(UiTokens.THEME_PATH)
	var made := UiTokens.theme()
	_t.check("the theme file loads", saved != null)
	if saved == null:
		return
	_t.eq("default size is the body step", saved.default_font_size, made.default_font_size)
	for kind in ["Label", "Button"]:
		for color in made.get_color_list(kind):
			_t.eq("%s %s matches the token" % [kind, color], saved.get_color(color, kind), made.get_color(color, kind))
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var a: StyleBoxFlat = saved.get_stylebox(state, "Button")
		var b: StyleBoxFlat = made.get_stylebox(state, "Button")
		_t.check("Button %s plate matches the tokens" % state, a.border_color == b.border_color and a.bg_color == b.bg_color
			and a.border_width_top == b.border_width_top and a.draw_center == b.draw_center, "%s vs %s" % [a.border_color, b.border_color])
	for which in UiTokens.HAND_VARIATIONS:
		var variation: String = UiTokens.HAND_VARIATIONS[which]
		_t.eq("%s base variation is PanelContainer" % variation, saved.get_type_variation_base(variation), &"PanelContainer")
		var a_np := saved.get_stylebox("panel", variation) as StyleBoxTexture
		var b_np := made.get_stylebox("panel", variation) as StyleBoxTexture
		_t.check("%s panel nine-patch matches tokens" % variation,
			a_np != null and b_np != null and a_np.texture != null and b_np.texture != null
			and a_np.texture.resource_path == b_np.texture.resource_path
			and is_equal_approx(a_np.texture_margin_left, b_np.texture_margin_left)
			and a_np.draw_center == b_np.draw_center)
	for vname: String in [
		"StackTight", "StackXS", "StackS", "StackM", "StackL", "StackXL",
		"RowXS", "RowS", "RowM", "RowL", "RowXL", "RowXXXL",
		"GridM", "GridXL", "FlowS", "FlowM",
		"LabelDisplay", "LabelHeading", "LabelLabel", "LabelBody", "LabelCaption", "LabelMonoHeading",
		"HudLabel", "HudLabelCaption", "HudLabelBody", "HudLabelLabel",
		"RowButton", "RowButtonCaption", "ChoiceButtonHeading", "ChoiceButtonBody", "HandTabButton",
		"MeterBar", "HudToastPlate", "HudAchPlate", "HudLorePlate", "HudCallPlate", "HudSandboxPill", "CopperSocket",
	]:
		var _b := _t.eq("%s variation base matches tokens" % vname, saved.get_type_variation_base(vname), made.get_type_variation_base(vname))
		for cname in made.get_constant_list(vname):
			var _c := _t.eq("%s %s constant matches tokens" % [vname, cname], saved.get_constant(cname, vname), made.get_constant(cname, vname))
		for fsname in made.get_font_size_list(vname):
			var _f := _t.eq("%s %s font_size matches tokens" % [vname, fsname], saved.get_font_size(fsname, vname), made.get_font_size(fsname, vname))
		for colname in made.get_color_list(vname):
			var _col := _t.eq("%s %s color matches tokens" % [vname, colname], saved.get_color(colname, vname), made.get_color(colname, vname))
		for sbname in made.get_stylebox_list(vname):
			var _sb := _t.check("%s %s stylebox saved" % [vname, sbname], saved.has_stylebox(sbname, vname))


# A word in the world without a font of its own stands in the one family, not in the engine's face.
func _world_words() -> void:
	var widths := {}
	for row in [["bare", null], ["family", UiFonts.bold()], ["spare", load(UiFonts.SPARE_PATH)]]:
		var label := Label3D.new()
		label.text = "Find the Warden 128"
		label.font_size = 96
		if row[1] != null:
			label.font = row[1]
		root.add_child(label)
		for i in 3:
			await process_frame
		widths[row[0]] = snappedf(label.get_aabb().size.x, 0.001)
		label.free()
	_t.check("a word in the world is set in the one family", widths.bare > 0.0 and widths.bare == widths.family, str(widths))
	_t.check("another face would show", widths.bare != widths.spare, str(widths))


func _scans() -> void:
	var fonts := RegEx.create_from_string(FONT_LITERAL)
	var gaps := RegEx.create_from_string(GAP_LITERAL)
	_t.eq("planted: a literal 13 px size is found", _font_misses(fonts, 'x.add_theme_font_size_override("font_size", 13)'), ["13"])
	_t.eq("planted: a word label at 24 px is found", _font_misses(fonts, 'x.add_child(_label(read["name"], 24, c))'), ["24"])
	_t.eq("planted: a gap of 10 is found", _gap_misses(gaps, 'x.add_theme_constant_override("separation", 10)'), ["10"])
	_t.check("planted: a Gradient is found", _gradient_miss("hud.gd", "var g := Gradient.new()"))
	_t.check("planted: a third texture on a counted file's gradient is found",
		_gradient_miss("ending_sequence.gd", "Gradient.new() ".repeat(2) + "GradientTexture2D.new() ".repeat(3)))
	var radii := RegEx.create_from_string(RADIUS_LITERAL)
	var plates := RegEx.create_from_string(PLATE_LITERAL)
	var gap_consts := RegEx.create_from_string(GAP_CONST)
	var marks := RegEx.create_from_string(MARK_COLOR)
	_t.eq("planted: a radius of 8 is found", _radius_misses(radii, "box.set_corner_radius_all(8)"), ["8"])
	_t.check("planted: a 0.94 charcoal plate is found", plates.search("x.bg_color = Color(Palette.CHARCOAL, 0.94)") != null)
	_t.eq("planted: a 14 px gap const is found", _gap_misses(gap_consts, "const GAP := 14.0"), ["14.0"])
	_t.eq("planted: a token gap const passes", _gap_misses(gap_consts, "const GAP := float(UiTokens.GAP_M)"), [])
	_t.check("planted: a palette sand mark is found", marks.search("draw_circle(c, 3.0, Palette.SAND)") != null)
	_t.check("planted: a literal colour mark is found", marks.search("Color(0.8, 0.82, 0.85, 0.22)") != null)
	var radius_bad := []
	var plate_bad := []
	var hud_gap_bad := []
	var mark_bad := []
	var font_bad := []
	var gap_bad := []
	var gradient_bad := []
	for file in DirAccess.get_files_at("res://src/ui/"):
		if not file.ends_with(".gd"):
			continue
		var text := FileAccess.get_file_as_string("res://src/ui/" + file)
		for size in _font_misses(fonts, text):
			font_bad.append("%s %s" % [file, size])
		for gap in _gap_misses(gaps, text):
			gap_bad.append("%s %s" % [file, gap])
		if _gradient_miss(file, text):
			gradient_bad.append(file)
		for radius in _radius_misses(radii, text):
			radius_bad.append("%s %s" % [file, radius])
		for found in plates.search_all(text):
			plate_bad.append("%s %s" % [file, found.get_string()])
		if file in HUD_FILES:
			for gap in _gap_misses(gap_consts, text):
				hud_gap_bad.append("%s %s" % [file, gap])
		if file in MARK_FILES:
			for found in marks.search_all(text):
				mark_bad.append("%s %s" % [file, found.get_string()])
	_t.eq("every literal font size in src/ui is a type step", font_bad, [])
	_t.eq("every literal gap in src/ui is a step of the spacing scale", gap_bad, [])
	_t.eq("no UI script draws a gradient", gradient_bad, [])
	_t.eq("every literal corner radius in src/ui is RADIUS", radius_bad, [])
	_t.eq("no StyleBox or frame fill in src/ui is charcoal at a hand-set alpha", plate_bad, [])
	_t.eq("every gap const in the HUD is a step of the spacing scale", hud_gap_bad, [])
	_t.eq("the HUD's marks name the token colours", mark_bad, [])


func _font_misses(regex: RegEx, text: String) -> Array:
	var out := []
	for found in regex.search_all(text):
		for i in range(1, 5):
			var size := found.get_string(i)
			if size != "" and not int(size) in UiTokens.TYPE:
				out.append(size)
	return out


func _gap_misses(regex: RegEx, text: String) -> Array:
	var out := []
	for found in regex.search_all(text):
		var value := float(found.get_string(1))
		if value != floorf(value) or not int(value) in UiTokens.SPACE:
			out.append(found.get_string(1))
	return out


func _radius_misses(regex: RegEx, text: String) -> Array:
	var out := []
	for found in regex.search_all(text):
		if int(found.get_string(1)) != UiTokens.RADIUS:
			out.append(found.get_string(1))
	return out


func _gradient_miss(file: String, text: String) -> bool:
	var allowed: int = GRADIENTS.get(file, 0)
	return text.count("Gradient.new()") != allowed or text.count("GradientTexture") != allowed


func _contrast() -> void:
	_t.check("the plate's edge holds 3:1 on the plate", UiTokens.contrast(UiTokens.LINE, UiTokens.INK) >= 3.0, "%.2f" % UiTokens.contrast(UiTokens.LINE, UiTokens.INK))
	for pair in [["text", UiTokens.TEXT], ["accent", UiTokens.ACCENT], ["alert", UiTokens.ALERT]]:
		var ratio := UiTokens.contrast(pair[1], UiTokens.INK)
		_t.check("%s words hold 4.5:1 on the plate" % pair[0], ratio >= 4.5, "%.2f" % ratio)
	_t.check("the primary plate's words (ink on accent) hold 4.5:1", UiTokens.contrast(UiTokens.INK, UiTokens.ACCENT) >= 4.5, "%.2f" % UiTokens.contrast(UiTokens.INK, UiTokens.ACCENT))
	_t.check("planted: slate words on the plate fail 4.5:1", UiTokens.contrast(Color("6f7f8f"), UiTokens.INK) < 4.5)


func _nine_patch_hands() -> void:
	var names := {
		UiTokens.Hand.KEEPER: "KEEPER",
		UiTokens.Hand.FLEET: "FLEET",
		UiTokens.Hand.OLD_WORKS: "OLD_WORKS",
		UiTokens.Hand.ROGUE: "ROGUE",
	}
	for which in [UiTokens.Hand.KEEPER, UiTokens.Hand.FLEET, UiTokens.Hand.OLD_WORKS, UiTokens.Hand.ROGUE]:
		var label: String = names[which]
		var row: Dictionary = UiTokens.HANDS[which]
		var fill_c: Color = row.fill
		var edge_c: Color = row.edge
		var ink_c: Color = row.ink
		var quiet_c: Color = row.quiet
		var ink_cr := UiTokens.contrast(ink_c, fill_c)
		var quiet_cr := UiTokens.contrast(quiet_c, fill_c)
		var edge_cr := UiTokens.contrast(edge_c, fill_c)
		_t.check("%s ink holds 4.5:1 WCAG AA on fill (%.2f)" % [label, ink_cr], ink_cr >= 4.5, "%.2f" % ink_cr)
		_t.check("%s quiet holds 4.5:1 WCAG AA on fill (%.2f)" % [label, quiet_cr], quiet_cr >= 4.5, "%.2f" % quiet_cr)
		_t.check("%s edge holds 3.0:1 UI contrast on fill (%.2f)" % [label, edge_cr], edge_cr >= 3.0, "%.2f" % edge_cr)

		var box := UiTokens.nine_patch(which)
		var outline_box := UiTokens.nine_patch(which, UiTokens.FOCUS_EDGE, false)
		_t.check("%s nine_patch loads Texture2D with symmetric margins" % label,
			box is StyleBoxTexture and box.texture != null
			and is_equal_approx(box.texture_margin_left, UiTokens.NINE_PATCH_MARGIN)
			and is_equal_approx(box.texture_margin_right, UiTokens.NINE_PATCH_MARGIN)
			and is_equal_approx(box.texture_margin_top, UiTokens.NINE_PATCH_MARGIN)
			and is_equal_approx(box.texture_margin_bottom, UiTokens.NINE_PATCH_MARGIN)
			and box.draw_center)
		_t.check("%s nine_patch respects fill=false and FOCUS_EDGE expand" % label,
			not outline_box.draw_center and is_equal_approx(outline_box.expand_margin_left, float(UiTokens.FOCUS_EDGE - UiTokens.EDGE)))
		if box.texture == null:
			continue
		var img := box.texture.get_image()
		if img != null and img.is_compressed():
			img.decompress()
		_t.check("%s plate image is 256x256" % label, img != null and img.get_width() == 256 and img.get_height() == 256)
		if img == null:
			continue
		var m := int(UiTokens.NINE_PATCH_MARGIN)
		var probes := [Vector2i(128, 128), Vector2i(m + 4, m + 4), Vector2i(255 - m - 4, m + 4),
			Vector2i(m + 4, 255 - m - 4), Vector2i(255 - m - 4, 255 - m - 4)]
		var max_err := 0.0
		var min_alpha := 1.0
		for pt: Vector2i in probes:
			var px := img.get_pixelv(pt)
			max_err = maxf(max_err, maxf(absf(px.r - fill_c.r), maxf(absf(px.g - fill_c.g), absf(px.b - fill_c.b))))
			min_alpha = minf(min_alpha, px.a)
		_t.check("%s plate interior is flat opaque fill (err=%.4f, alpha=%.2f)" % [label, max_err, min_alpha],
			max_err <= 0.01 and min_alpha >= 0.99, "err=%.4f alpha=%.2f" % [max_err, min_alpha])
		var px_center := img.get_pixel(128, 128)
		_t.check("%s rendered plate center holds 4.5:1 against ink (%.2f)" % [label, UiTokens.contrast(ink_c, px_center)],
			UiTokens.contrast(ink_c, px_center) >= 4.5)
		if which == UiTokens.Hand.OLD_WORKS:
			var seam_hits := 0
			for y in m:
				for x in m:
					var c := img.get_pixel(x, y)
					if c.a > 0.5 and c.g > 0.55 and c.g - c.b > 0.25:
						seam_hits += 1
			_t.check("OLD_WORKS wears the same steel as the others, with no glowing seam (%d px)" % seam_hits, seam_hits == 0, "%d px" % seam_hits)
		var rail_max_delta := 0.0
		for y in m:
			var ref_px := img.get_pixel(128, y)
			for x in range(m, 256 - m):
				var px := img.get_pixel(x, y)
				rail_max_delta = maxf(rail_max_delta, maxf(absf(px.r - ref_px.r), maxf(absf(px.g - ref_px.g), maxf(absf(px.b - ref_px.b), absf(px.a - ref_px.a)))))
		_t.check("%s stretchable middle rail [32..223] is horizontally invariant (delta=%.4f)" % [label, rail_max_delta],
			rail_max_delta <= 0.015, "delta=%.4f" % rail_max_delta)
		var cached_a := UiTokens.nine_patch_cached(which)
		var cached_b := UiTokens.nine_patch_cached(which)
		_t.check("%s nine_patch_cached reuses the same StyleBoxTexture instance" % label, cached_a == cached_b and cached_a.texture != null)
	var rust_raw := UiTokens.Palette.RUST
	var fleet_fill: Color = UiTokens.HANDS[UiTokens.Hand.FLEET].fill
	_t.check("planted: raw RUST fails 4.5:1 WCAG AA on FLEET fill (%.2f)" % UiTokens.contrast(rust_raw, fleet_fill),
		UiTokens.contrast(rust_raw, fleet_fill) < 4.5)
	var rust_lifted := UiTokens.lift_contrast(rust_raw, fleet_fill, 4.5)
	_t.check("lift_contrast raises muted RUST to >= 4.5:1 on FLEET fill (%.2f)" % UiTokens.contrast(rust_lifted, fleet_fill),
		UiTokens.contrast(rust_lifted, fleet_fill) >= 4.5, "%.2f" % UiTokens.contrast(rust_lifted, fleet_fill))
	_t.check("planted: dim 2.0:1 edge on OLD_WORKS fails 3.0:1 edge check", UiTokens.contrast(Color("244248"), UiTokens.HANDS[UiTokens.Hand.OLD_WORKS].fill) < 3.0)
