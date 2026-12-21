extends SceneTree

const UiTokens := preload("res://src/ui/ui_tokens.gd")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Story := preload("res://src/core/pilot_story.gd")
const Comic := preload("res://src/ui/comic_page.gd")
const Orders := preload("res://src/ui/work_orders_page.gd")
const Customize := preload("res://src/ui/customize_page.gd")
const Companion := preload("res://src/core/companion.gd")
const Shell := preload("res://src/ui/page_shell.gd")

var _t := T.new("collector_ui_screens_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	var profile = game.ctx.profile
	var orders := Orders.new()
	root.add_child(orders)
	orders.refresh(profile)
	_t.check("work orders have inset rows", not orders.order_rows.is_empty() and orders.order_rows.values().all(_inset))
	orders.free()
	var book = game.screens.logbook_page()
	book.refresh(game.codex, profile)
	var corners: Array = game.hud.get_children().filter(func(layer): return layer is CanvasLayer and layer.layer == game.hud.ACH_LAYER and layer.visible)
	book.show()
	_t.check("a take cannot cover the archive header", not corners.is_empty() and corners.all(func(layer): return not layer.visible))
	var dial = game.radio_deck.dial
	_t.check("logbook silences the radio overlay", dial != null and dial.modulate.a == 0.0)
	_t.check("entries have inset rows", not book.rows.is_empty() and book.rows.values().all(_inset))
	book.show_tab("pairs")
	var pair: String = Story.pair_ids()[0]
	book.open_pair(pair)
	var hint := Story.next_pair_beat(pair, profile, game.codex)
	_t.check("chemistry gives the next action", hint != "" and book.detail.text.contains(hint))
	book.hide()
	_t.check("corner cards resume after reading", corners.all(func(layer): return layer.visible))
	_t.check("radio returns after the logbook", dial != null and dial.modulate.a == 1.0)
	var page := Customize.new()
	root.add_child(page)
	page.open(profile)
	page.refresh_preview(false)
	var pilot: Node3D = page.preview_rec().pilot
	_t.check("pilot faces the camera at an angle", -pilot.global_basis.z.normalized().z > 0.2 and absf(pilot.global_basis.z.normalized().x) > 0.2)
	page.free()
	var box := Rect2(0, 0, 320, 100)
	var short := Comic.caption_rect(box, "The last shift is over", 1.0)
	var wrapped := Comic.caption_rect(box, "The last shift is over and the crew are headed home.", 1.0)
	_t.check("one line leaves the scene visible", short.size.y <= 35.0)
	_t.check("wrapped caption reserves both lines", wrapped.size.y > 35.0 and box.encloses(wrapped))
	var camp = game.screens.camp_page().find_child("CampLedgerPlate", true, false)
	_t.check("camp text clears rivets", camp.get_theme_stylebox("panel").get_margin(SIDE_TOP) >= 18)
	game.ctx.calm = true
	game.ctx.spawner = game.combat
	game.flow.press_start()
	game.flow.choose_class(0)
	await process_frame
	var shop = game.workshop()
	var menu = game.get_node("PauseMenu")
	var start = game.flow.start_card
	var reduced := UiTokens.reduced_motion
	UiTokens.reduced_motion = false
	start.set_interactive(true)
	start.show_picks(game.run, profile)
	menu.open()
	_t.check("pause covers the deal", menu.is_open() and not start.is_visible_in_tree() and start.showing())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pause-proof="):
			for frame in 14:
				await RenderingServer.frame_post_draw
			_t.check("deal stays covered after the transition", menu.is_open() and not start.is_visible_in_tree())
			_t.eq("save open pause deck", root.get_texture().get_image().save_png(arg.trim_prefix("--pause-proof=")), OK)
	menu.close()
	for frame in 3:
		await physics_frame
	_t.check("deal stays hidden during close", menu.visible and not start.is_visible_in_tree())
	menu.open()
	_t.check("reopening keeps the deal covered", menu.is_open() and not start.is_visible_in_tree())
	menu.close()
	for frame in 15:
		await physics_frame
	_t.check("resume restores the deal", not menu.visible and start.is_visible_in_tree())
	start.hide_card()
	var tree = shop.tree()
	var pick = shop.pick
	UiTokens.reduced_motion = true
	pick.open(tree.class_id, 1, tree.offered(tree.class_id, 1), [], game.run.class_def.color, tree.offer_kind(1))
	await process_frame
	menu.open()
	_t.check("pause covers the upgrade", menu.is_open() and not pick.is_visible_in_tree() and pick.is_open())
	menu.close()
	_t.check("resume restores the same offer", pick.is_visible_in_tree() and pick.is_open())
	UiTokens.reduced_motion = reduced
	pick.close()
	var model := Companion.new()
	model.acquire("primer_coil")
	model.acquire("escape_vent")
	model.assemble(["primer_coil", "escape_vent"])
	game.run.companion = model.to_dict()
	var panel = shop.companion_panel
	panel.open()
	_t.eq("both pieces are drawn", panel.socket_icons(), ["cmp_primer_coil", "cmp_escape_vent"])
	var clear: Array = panel.find_children("*", "Button", true, false).filter(func(b): return b.text == "Clear sockets")
	_t.eq("one clear action", clear.size(), 1)
	if clear.size() == 1:
		clear[0].pressed.emit()
		_t.eq("both rings empty immediately", panel.socket_icons(), ["", ""])
	panel.close()
	game.free()
	quit(_t.verdict())


func _inset(row: Button) -> bool:
	var box := row.get_theme_stylebox("normal")
	return box is StyleBoxFlat and box.get_margin(SIDE_LEFT) >= 8 and box.border_width_top <= 2 \
		and not row.get_children(true).any(func(child): return child is Shell.PlateBacking)
