extends SceneTree

# PLANT --plant-tiny-caption -> [25-item BuildReadout labels meet WordBudget.CAPTION_MIN_PX]
# PLANT --plant-stuck-motion -> [MotionPrefs reset restores reduced_motion default]
# PLANT --plant-visible-ui -> [Presentation.hide_ui hides HUD layers, controls, 3D labels, and FX words]

const T := preload("res://tests/support/t.gd")
const BuildReadout := preload("res://src/ui/build_readout.gd")
const Parts := preload("res://src/build/parts.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Presentation := preload("res://src/presentation/presentation.gd")
const Context := preload("res://src/core/context.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const MachineFx := preload("res://src/presentation/machine_fx.gd")

const STRESS_ITEM_COUNT: int = 25


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("ui_stress_and_motion_contract_test")
	var before_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var keys: Array = Parts.CATALOGUE.keys()
	keys.sort()
	var held: Array[String] = []
	for raw_id: Variant in keys:
		var part_id: String = String(raw_id)
		if held.size() < STRESS_ITEM_COUNT:
			held.append(part_id)
	var _ok: bool = t.eq("25 distinct parts selected for UI stress", held.size(), STRESS_ITEM_COUNT)

	var readout := BuildReadout.new()
	root.add_child(readout)
	readout.show_build(held)

	var text: String = readout.visible_text()
	var snap: Dictionary = readout.snapshot()
	var parts_rows: Array = snap.get("parts", [])
	_ok = t.check("25-item BuildReadout renders player-facing text without internal IDs",
		(not text.is_empty()) and (parts_rows.size() == STRESS_ITEM_COUNT) and (not text.contains("res://")) and (not text.contains("ab_")),
		"parts=%d chars=%d" % [parts_rows.size(), text.length()],
	)

	var labels: Array[Node] = readout.find_children("*", "Label", true, false)
	if T.plant_active("--plant-tiny-caption"):
		for node: Node in labels:
			var planted_label: Label = node as Label
			if planted_label != null and not planted_label.text.strip_edges().is_empty():
				planted_label.add_theme_font_size_override("font_size", WordBudget.CAPTION_MIN_PX - 3)
				break
	var min_px: int = 999
	var label_count: int = 0
	for node: Node in labels:
		var label: Label = node as Label
		if label == null or label.text.strip_edges().is_empty():
			continue
		label_count += 1
		var font_px: int = label.get_theme_font_size("font_size")
		if font_px < min_px:
			min_px = font_px
	_ok = t.check("25-item BuildReadout labels meet WordBudget.CAPTION_MIN_PX",
		(label_count > 0) and (min_px >= WordBudget.CAPTION_MIN_PX),
		"labels=%d min_px=%d floor=%d" % [label_count, min_px, WordBudget.CAPTION_MIN_PX],
	)

	root.remove_child(readout)
	readout.free()

	MotionPrefs.reset_for_tests()
	UiTokens.reduced_motion = true
	_ok = t.check("UiTokens.reduced_motion mirrors MotionPrefs.reduced_motion",
		MotionPrefs.reduced_motion and UiTokens.reduced_motion,
		"motion=%s tokens=%s" % [str(MotionPrefs.reduced_motion), str(UiTokens.reduced_motion)],
	)
	if not T.plant_active("--plant-stuck-motion"):
		MotionPrefs.reset_for_tests()
	_ok = t.check("MotionPrefs reset restores reduced_motion default",
		(not MotionPrefs.reduced_motion) and (not UiTokens.reduced_motion),
		"motion=%s tokens=%s" % [str(MotionPrefs.reduced_motion), str(UiTokens.reduced_motion)],
	)
	MotionPrefs.reset_for_tests()

	var hud_host := Node3D.new()
	hud_host.name = "HudContractHost"
	root.add_child(hud_host)

	var layer := CanvasLayer.new()
	layer.name = "HudLayer"
	var panel := PanelContainer.new()
	panel.name = "HudPanel"
	var status_label := Label.new()
	status_label.text = "Status Ready"
	panel.add_child(status_label)
	layer.add_child(panel)
	var badge := Control.new()
	badge.name = "DirectBadge"
	var badge_label := Label.new()
	badge_label.text = "Wave Active"
	badge.add_child(badge_label)
	var world_tag := Label3D.new()
	world_tag.name = "WorldTag"
	world_tag.text = "Beacon"
	hud_host.add_child(layer)
	hud_host.add_child(badge)
	hud_host.add_child(world_tag)

	var events := GameEvents.new()
	var player := PlayerBall.new()
	var ctx := Context.new()
	ctx.root = hud_host
	ctx.events = events
	ctx.player = player

	var pres := Presentation.new()
	pres.ctx = ctx
	var machine_fx := MachineFx.new()
	pres.add_child(machine_fx)
	machine_fx.setup(ctx)
	pres.machine_fx = machine_fx
	var player_fx := PlayerFx.new()
	pres.add_child(player_fx)
	await player_fx.setup(ctx)
	pres.player_fx = player_fx
	hud_host.add_child(pres)

	var player_words: Node3D = player_fx.root.get_node_or_null("Words") as Node3D
	var machine_words: Node3D = machine_fx.root.get_node_or_null("Words") as Node3D

	var before_words: Dictionary = WordBudget.count(hud_host)
	_ok = t.check("HUD fixture exposes visible words before hide_ui gate",
		(int(before_words.get("hud", 0)) > 0) and world_tag.is_visible_in_tree() and (player_words != null) and player_words.visible and (machine_words != null) and machine_words.visible,
		"hud_words=%d" % int(before_words.get("hud", 0)),
	)

	pres.hide_ui()
	if T.plant_active("--plant-visible-ui"):
		badge.visible = true
		badge.process_mode = Node.PROCESS_MODE_INHERIT

	var after_words: Dictionary = WordBudget.count(hud_host)
	var all_hidden: bool = pres.ui_hidden \
		and (not layer.visible) and (layer.process_mode == Node.PROCESS_MODE_DISABLED) \
		and (not panel.is_visible_in_tree()) and (not status_label.is_visible_in_tree()) \
		and (not badge.is_visible_in_tree()) and (not badge_label.is_visible_in_tree()) and (badge.process_mode == Node.PROCESS_MODE_DISABLED) \
		and (not world_tag.is_visible_in_tree()) \
		and (player_words != null) and (not player_words.visible) \
		and (machine_words != null) and (not machine_words.visible)
	_ok = t.check("Presentation.hide_ui hides HUD layers, controls, 3D labels, and FX words",
		all_hidden and (int(after_words.get("hud", 0)) == 0),
		"ui_hidden=%s hud_words=%d badge_visible=%s world_tag=%s pwords=%s mwords=%s" % [
			str(pres.ui_hidden), int(after_words.get("hud", 0)), str(badge.is_visible_in_tree()),
			str(world_tag.is_visible_in_tree()), str(player_words != null and player_words.visible),
			str(machine_words != null and machine_words.visible),
		],
	)

	root.remove_child(hud_host)
	hud_host.free()
	player.free()
	events.free()
	PlayerFx.reset_for_tests()
	var after_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_ok = t.check("UI and Presentation teardown leaves zero orphan nodes",
		after_orphans == before_orphans,
		"before=%d after=%d" % [before_orphans, after_orphans],
	)
	quit(t.verdict())
