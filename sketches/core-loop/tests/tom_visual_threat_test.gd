extends SceneTree

const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const ArmourMarks := preload("res://src/presentation/armour_marks.gd")
const StatusMarks := preload("res://src/presentation/status_marks.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const FieldNotes := preload("res://src/ui/field_notes.gd")
const HelpPage := preload("res://src/ui/help_page.gd")
const ClassCard := preload("res://src/ui/class_card.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Hud := preload("res://src/ui/hud.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const Bindings := preload("res://src/core/bindings.gd")


class FlatGround:
	func height(_x: float, _z: float) -> float:
		return 0.0


class FakeFlow:
	func in_play() -> bool:
		return true


class FakeProfile:
	func uses(_id: String) -> int:
		return 0


class FakeGame:
	var flow := FakeFlow.new()


var _failures := 0
var _world: Node3D
var _ground := FlatGround.new()


func _initialize() -> void:
	Bindings.register_actions()
	_world = Node3D.new()
	root.add_child(_world)


func _process(_delta: float) -> bool:
	_check_threat_winner_and_traps()
	_check_daze_armour_status()
	_check_help_page_glyph_poll()
	_check_class_card_no_jitter()
	_check_hud_polish_and_traps()
	_check_field_notes_clean()
	Threat.reset_for_tests()
	Glyphs.device = "kbm"
	print("tom_visual_threat_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_world.free()
	quit(0 if _failures == 0 else 1)
	return true


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _mark(d: Dictionary, role: String) -> Dictionary:
	for m in Threat.all_marks(d):
		if m["role"] == role:
			return m
	return {}


func _check_threat_winner_and_traps() -> void:
	Threat.reset_for_tests()
	var lit := Telegraph.lane(_world, _ground, Threat.Type.LANE, Vector3(0.0, 0.0, -30.0), Vector3.FORWARD, 10.0, 2.4)
	_report("a red light carries no teeth", Threat.look() == "lamp" and _mark(lit.descriptor(), "teeth").is_empty(), "look %s" % Threat.look())
	lit.free()
	# Teeth belong to the painted tape, which stays a choice.
	Threat.set_look("tape")
	_report("shipping threat constants match Proto V-A",
		is_equal_approx(Threat.HOSTILE_UNDERLAY, 0.12)
			and is_equal_approx(Threat.HOSTILE_AREA_ALPHA, 0.13)
			and is_equal_approx(Threat.EDGE_ALPHA, 0.95),
		"underlay=%.2f area_alpha=%.2f edge_alpha=%.2f" % [Threat.HOSTILE_UNDERLAY, Threat.HOSTILE_AREA_ALPHA, Threat.EDGE_ALPHA])

	var h := Hazard.new()
	h.ground = func(_p: Vector3) -> float: return 0.0
	h.commit_annulus("slag_teeth", Threat.Type.INSTANT, Vector3.ZERO, Vector2(3.2, 7.8), 1.8, 2.5, 4.0)
	_world.add_child(h)
	var d_a: Dictionary = h.descriptor()
	var teeth_tris: PackedVector3Array = _mark(d_a, "teeth").get("tris", PackedVector3Array())
	var teeth_under_tris: PackedVector3Array = _mark(d_a, "teeth_under").get("tris", PackedVector3Array())
	var edge_tris: PackedVector3Array = _mark(d_a, "edge").get("tris", PackedVector3Array())
	var edge_under_tris: PackedVector3Array = _mark(d_a, "edge_under").get("tris", PackedVector3Array())
	var teeth_inside := teeth_tris.size() > 0
	for v: Vector3 in teeth_tris:
		var r := Vector2(v.x, v.z).length()
		if r < 3.2 - 0.05 or r > 7.8 + 0.05:
			teeth_inside = false
			break
	_report("hostile annulus adds inward teeth without shifting edge",
		teeth_inside and teeth_under_tris.size() > 0 and edge_tris.size() > 0 and edge_under_tris.size() > 0,
		"teeth=%d under=%d edge=%d edge_under=%d inside=%s" % [teeth_tris.size(), teeth_under_tris.size(), edge_tris.size(), edge_under_tris.size(), teeth_inside])
	_report("hostile underlay contrast bar holds",
		Threat.HOSTILE_UNDERLAY >= 0.10 and Threat.EDGE_ALPHA >= 0.90 and not _mark(d_a, "edge_under").is_empty(),
		"underlay=%.2f edge_alpha=%.2f" % [Threat.HOSTILE_UNDERLAY, Threat.EDGE_ALPHA])

	var owned := Telegraph.ring(_world, _ground, Threat.Type.INSTANT, Vector3(30.0, 0.0, 0.0), 6.0, 3.5, Palette.AMBER)
	var od: Dictionary = owned.descriptor()
	var owned_teeth: int = _mark(od, "teeth").get("tris", PackedVector3Array()).size()
	_report("owned ring unaffected by hostile teeth", owned_teeth == 0,
		"owned teeth tris=%d" % owned_teeth)

	var lane := Telegraph.lane(_world, _ground, Threat.Type.LANE, Vector3(0.0, 0.0, 30.0), Vector3.FORWARD, 10.0, 2.4)
	var ld: Dictionary = lane.descriptor()
	var lane_teeth: PackedVector3Array = _mark(ld, "teeth").get("tris", PackedVector3Array())
	var lane_teeth_under: PackedVector3Array = _mark(ld, "teeth_under").get("tris", PackedVector3Array())
	var lane_edge: PackedVector3Array = _mark(ld, "edge").get("tris", PackedVector3Array())
	var lane_inside := lane_teeth.size() > 0
	for v: Vector3 in lane_teeth:
		if absf(v.x) > 1.2 + 0.05:
			lane_inside = false
			break
	Threat.reset_for_tests()
	_report("hostile lane adds inward teeth without shifting edge",
		lane_inside and lane_teeth_under.size() > 0 and lane_edge.size() > 0,
		"lane teeth=%d under=%d edge=%d inside=%s" % [lane_teeth.size(), lane_teeth_under.size(), lane_edge.size(), lane_inside])

	h.free()
	owned.free()
	lane.free()


func _check_daze_armour_status() -> void:
	var s := FxLibrary.spec("daze_halo")
	var tint := FxLibrary.colour("daze_halo", "enemy_struck")
	var eff_size: float = float(s["size"]) * float(s["scale"][0])
	var p := FxLibrary.build("daze_halo")
	var pm: ParticleProcessMaterial = p.process_material
	_report("daze_halo bone-white ink crown", tint.is_equal_approx(Palette.SAND)
			and is_equal_approx(pm.emission_ring_radius, 1.35)
			and eff_size >= 1.25 and p.preprocess > 0.0,
		"tint=%s ring_m=%.2f eff_size=%.2f preprocess=%.2f" % [tint.to_html(), pm.emission_ring_radius, eff_size, p.preprocess])
	p.free()

	var old_eff := 0.6 * 0.9
	_report("planted trap: old amber daze_halo fails pop bar", old_eff < 1.0 and not Palette.AMBER.is_equal_approx(Palette.SAND),
		"old_eff=%.2f (< 1.25)" % old_eff)

	_report("armour and status marks boosted", is_equal_approx(ArmourMarks.ICON_SIZE, 0.52)
			and ArmourMarks.ICON_HEIGHT >= 2.4 + ArmourMarks.ICON_SIZE
			and StatusMarks.SIZE_FROM >= 0.9 and StatusMarks.SIZE_TO >= 1.7,
		"armour=%.2f status=%.2f..%.2f" % [ArmourMarks.ICON_SIZE, StatusMarks.SIZE_FROM, StatusMarks.SIZE_TO])


func _check_help_page_glyph_poll() -> void:
	Glyphs.device = "kbm"
	var hp := HelpPage.new()
	hp.visible = false
	root.add_child(hp)
	var hidden_proc := hp.is_processing()
	hp.visible = true
	var visible_proc := hp.is_processing()
	var kbm_text: String = hp.rules["stake"].text()
	Glyphs.device = "pad"
	hp._process(0.016)
	var pad_text: String = hp.rules["stake"].text()
	hp.visible = false
	var rehidden_proc := hp.is_processing()
	_report("help_page polls Glyphs.device only while visible", not hidden_proc and visible_proc and not rehidden_proc and kbm_text != pad_text,
		"proc(hidden=%s,vis=%s,rehidden=%s) kbm='%s' pad='%s'" % [hidden_proc, visible_proc, rehidden_proc, kbm_text, pad_text])
	hp.free()
	Glyphs.device = "kbm"


func _check_class_card_no_jitter() -> void:
	Glyphs.device = "kbm"
	var def := ClassDef.all()[0]
	var card := ClassCard.new(def, "key_1")
	root.add_child(card)
	var kbm_heights: Array[float] = []
	for cell in card._cells:
		if not bool(cell.get("chip", false)):
			kbm_heights.append(float(cell["cap_node"].custom_minimum_size.y))
	Glyphs.device = "pad"
	card.sync_glyphs()
	var pad_heights: Array[float] = []
	for cell in card._cells:
		if not bool(cell.get("chip", false)):
			pad_heights.append(float(cell["cap_node"].custom_minimum_size.y))
	var ok := not kbm_heights.is_empty() and kbm_heights.size() == pad_heights.size()
	for i in kbm_heights.size():
		ok = ok and pad_heights[i] >= kbm_heights[i] - 0.01
	_report("class_card sync_glyphs preserves bar cap min height", ok,
		"kbm=%s pad=%s" % [str(kbm_heights), str(pad_heights)])
	card.free()
	Glyphs.device = "kbm"


func _check_hud_polish_and_traps() -> void:
	var hud := Hud.new()
	hud.game = FakeGame.new()
	hud.profile = FakeProfile.new()
	hud._toasts = VBoxContainer.new()
	hud.add_child(hud._toasts)
	hud._toast_row = HBoxContainer.new()
	hud._toast_icon = TextureRect.new()
	hud._toast_label = Label.new()
	hud._toast_row.add_child(hud._toast_icon)
	hud._toast_row.add_child(hud._toast_label)
	hud._toasts.add_child(hud._toast_row)
	hud.launch_card = preload("res://src/ui/launch_card.gd").new()
	hud._toasts.add_child(hud.launch_card)
	hud.ability_bar = AbilityBar.new()
	hud.add_child(hud.ability_bar)
	root.add_child(hud)

	hud._build_called_shot_cue()
	var badge: PanelContainer = hud._called_shot_row.get_child(0)
	var sb: StyleBox = badge.get_theme_stylebox("panel")
	var fleet_plate: bool = sb is StyleBoxTexture and (sb as StyleBoxTexture).texture == UiTokens.nine_patch_texture(UiTokens.Hand.FLEET)
	var flat_amber: bool = sb is StyleBoxFlat and (sb as StyleBoxFlat).border_color.is_equal_approx(Palette.AMBER) \
		and not (sb as StyleBoxFlat).border_color.is_equal_approx(Palette.BRASS)
	_report("called_shot cue plate uses FLEET nine-patch or AMBER frame", fleet_plate or flat_amber,
		"style=%s" % [sb.get_class() if sb != null else "null"])

	var sable_slots := [
		{"id": "arc_caster", "slot": "weapon", "key": "key_1"},
		{"id": "grapple", "slot": "movement", "key": Glyphs.of("harpoon")},
	]
	hud.ability_bar.slots = sable_slots
	hud._on_verb_failed("harpoon", "no_target", Vector3.ZERO)
	var sable_routed: bool = hud.ability_bar._refusals.has("movement") and not hud.ability_bar._refusals.has(AbilitySlots.AbilityState.LINE)

	hud.ability_bar._refusals.clear()
	hud.ability_bar.slots = [{"id": "rapid_laser", "slot": "weapon", "key": "key_1"}]
	hud._on_verb_failed("harpoon", "no_target", Vector3.ZERO)
	var no_line_no_refuse: bool = hud.ability_bar._refusals.is_empty()

	hud.ability_bar._refusals.clear()
	hud.ability_bar.slots = [
		{"id": "rapid_laser", "slot": "weapon", "key": "key_1"},
		{"id": "line_skill", "slot": AbilitySlots.AbilityState.LINE, "key": "key_3"},
	]
	hud._on_verb_failed("harpoon", "no_target", Vector3.ZERO)
	var line_fallback_ok: bool = hud.ability_bar._refusals.has(AbilitySlots.AbilityState.LINE)
	_report("harpoon verb_failed routes via verb_slot with safe LINE fallback", sable_routed and no_line_no_refuse and line_fallback_ok,
		"sable=%s no_line=%s line_fallback=%s" % [sable_routed, no_line_no_refuse, line_fallback_ok])

	hud.free()


func _check_field_notes_clean() -> void:
	var src := FileAccess.get_file_as_string("res://src/ui/field_notes.gd")
	_report("field_notes removes no-op _diagram.queue_redraw()", not src.contains("_diagram.queue_redraw()"),
		"no-op removed=%s" % (not src.contains("_diagram.queue_redraw()")))
