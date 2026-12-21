extends SceneTree

const Companion := preload("res://src/core/companion.gd")
const Launch := preload("res://src/world/launch.gd")
const Rig := preload("res://src/build/jury_rig_synergies.gd")
const Registry := preload("res://src/core/content_registry.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Warden := preload("res://src/combat/warden.gd")
const Game := preload("res://src/game.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const Park := preload("res://src/world/park/park_recipes.gd")
const Trade := preload("res://src/world/trade_pockets.gd")
const Library := preload("res://src/world/pockets/pocket_library.gd")
const Activities := preload("res://src/world/activities.gd")
const Meta := preload("res://src/core/meta_options.gd")
const Story := preload("res://src/core/pilot_story.gd")
const Orders := preload("res://src/ui/work_orders_page.gd")
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")
const Shell := preload("res://src/ui/page_shell.gd")
const Tokens := preload("res://src/ui/ui_tokens.gd")
const Card := preload("res://src/ui/class_card.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Comic := preload("res://src/ui/comic_page.gd")
const Chase := preload("res://src/ui/chase_plate.gd")
const Ending := preload("res://src/ui/ending_sequence.gd")
const Vfx := preload("res://src/presentation/vfx.gd")
const Ink := preload("res://src/presentation/ink_outline.gd")
const Guard := preload("res://src/core/flash_guard.gd")
const Offers := preload("res://src/combat/actives/active_offers.gd")
const Stations := preload("res://src/build/stations.gd")
const Gear := preload("res://src/presentation/pilot_gear_kit.gd")
const Accretion := preload("res://src/build/accretion.gd")
const Customize := preload("res://src/ui/customize_page.gd")
const Banner := preload("res://src/presentation/codex_banner.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Parts := preload("res://src/build/parts.gd")

var results := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var slice := "all"
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--slice="):
			slice = arg.trim_prefix("--slice=")
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	SimClock.ticks = true
	seed(42)
	var errors := Registry.validate(Registry.snapshot())
	if slice in ["all", "4.3"]:
		_world()
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.ctx.calm = true
	game.ctx.spawner = game.combat
	Harness.start_run(game)
	await process_frame
	if slice in ["all", "4.1B"]:
		await _ui(game)
	if slice in ["all", "4.1A"]:
		_forge(game)
	if slice in ["all", "4.2"]:
		_routes(game)
	if slice in ["all", "4.4"]:
		await _encounters(game)
	if slice in ["all", "4.3"]:
		await _ending(game)
	game.queue_free()
	await process_frame
	await process_frame
	SimClock.reset_for_tests()
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file == null or results.is_empty():
		quit(2)
		return
	file.store_string(JSON.stringify({"results": results, "registry_errors": errors}))
	file.close()
	quit()


func _record(id: String, key: String, checks: Dictionary, measurements := {}) -> void:
	var passed := not checks.is_empty() and checks.values().all(func(value): return value == true)
	results.append({"id": "P4-" + id, "probe_key": key, "passed": passed, "checks": checks.keys(), "detail": checks.merged(measurements)})


func _source(path: String) -> String:
	var lines := PackedStringArray()
	for line in FileAccess.get_file_as_string("res://src/" + path).split("\n"):
		lines.append(line.get_slice("//" if path.ends_with("shader") else "#", 0))
	return "\n".join(lines)


func _has(code: String, pattern: String) -> bool:
	return RegEx.create_from_string("(?i)" + pattern).search(code) != null


func _body(code: String, method: String) -> String:
	var start := code.find("func " + method + "(")
	return "" if start < 0 else code.substr(start).get_slice("\nfunc ", 0).get_slice("\nstatic func ", 0)


func _methods(obj, names: Array) -> bool:
	return names.all(func(method): return obj.has_method(method))


func _forge(game) -> void:
	var build = game.build
	var run = game.run
	var terminal = build.economy
	game.flow.enter_stage(1, Vector3.ZERO, false)
	run.add_cogs(1000)
	game.tuning.set_option("actives", "on")
	var rack = game.combat.actives
	rack.rack("scrap_rocket")
	var target := "spillway_works"
	var parts: Array = Parts.rows().keys().filter(func(id): return Parts.maker_of(id) == target)
	for id in parts.slice(0, 2):
		run.add_part(id, "probe")
	var counted: Dictionary = build.maker_counts()
	var before := JSON.stringify([run.to_entrance_doc(), run.parts, rack.active_id, rack.charges])
	var delta := {}
	var maker = null
	if _methods(build, ["preview_change", "maker_target"]):
		maker = build.call("maker_target")
		var args := [Offers.offer_id(rack.active_id), Offers.offer_id("silo_battery")]
		if build.get_method_argument_count("preview_change") == 3:
			args.append(rack.active_id)
		delta = build.callv("preview_change", args)
	var projection := JSON.stringify(delta).to_lower()
	_record("SYS-01", "build_preview_change", {
		"target": counted.get(target, 0) == 3 and target in str(maker), "unchanged": not delta.is_empty() and before == JSON.stringify([run.to_entrance_doc(), run.parts, rack.active_id, rack.charges]),
		"maker": target in projection and _has(projection, r": *3\b") and _has(projection, r": *2\b"),
		"lost_active": "scrap_rocket" in projection and _has(projection, "lost|loss|removed|before"),
		"bonus": "full_pressure" in projection and _has(projection, "lost|loss|removed|before")}, {"projection": delta, "held": parts.slice(0, 2), "racked": rack.active_id, "counts": counted})
	game.world.activities.finish_build()
	var sites: Array = game.world.activities.sites
	var band := []
	var count := 0
	var selected := false
	var quoted := false
	var untouched := false
	if not sites.is_empty():
		var at: Vector3 = sites[0].global_position
		band = _band(game, at)
		game.player.reset_to(at)
		terminal.step()
		var held: Array = run.parts.duplicate()
		var wallet: int = run.cogs
		if _methods(terminal, ["offers", "select_fuel", "select_offer"]):
			var candidates: Array = terminal.call("offers")
			count = candidates.size()
			quoted = candidates.all(func(candidate): return candidate is Dictionary and \
				(candidate.get("net_cogs") is int or candidate.get("cog_delta") is int or candidate.get("net_cost") is int))
			if count >= 2:
				terminal.call("select_fuel", 0)
				var fuel = terminal.fuel()
				terminal.call("select_fuel", 1)
				terminal.call("select_offer", 0)
				var first = terminal.pick
				terminal.call("select_offer", 1)
				selected = fuel != terminal.fuel() and first != terminal.pick and terminal.fuel() in held
			untouched = held == run.parts and wallet == run.cogs and terminal.station == "Salvage"
	_record("SYS-02", "stations_selectable_forge", {"before_scrap": untouched and count >= 2,
		"selection": selected, "quoted": count >= 2 and quoted, "preview": not band.is_empty() and band[0] > Stations.RANGE,
		"hysteresis": not band.is_empty() and band[1] > band[0] and band[0] > Stations.RANGE},
		{"offers": count, "show_hide": band, "sites": sites.size()})
	_meta(game, band)
	var saved := [run.stage, run.companion, run.bonus_cores, game.tuning.option("carry_core")]
	game.tuning.set_option("carry_core", "on")
	var model := Companion.new()
	model.acquire("primer_coil")
	model.acquire("escape_vent")
	model.assemble(["primer_coil", "escape_vent"])
	run.companion = model.to_dict()
	run.bonus_cores = 1
	run.stage = 5
	var available := bool(build.shop.stow_open())
	var displaced := String(run.stow_cost())
	run.stage = 6
	var final_open := bool(build.shop.stow_open())
	run.stage = 5
	var preview := ""
	for method in ["stow_preview", "preview_stow", "core_preview", "preview_core"]:
		for owner in [terminal, build.shop]:
			if owner.has_method(method):
				preview = str(owner.call(method))
	build.shop.stow_core()
	var stowed: bool = run.core_seat == displaced and run.carried_core == 1 and run.companion.sockets == ["primer_coil"]
	run.enter_stage(6)
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	var restored := _restored(run)
	run.restore()
	_record("SYS-03", "carry_core_preview", {
		"preview": displaced == "escape_vent" and displaced in preview,
		"stage_5": available and stowed, "stage_6_hidden": not final_open,
		"single_restore": restored and _restored(run)}, {"piece": displaced})
	run.stage = saved[0]
	run.companion = saved[1]
	run.bonus_cores = saved[2]
	run.arrived_core = 0
	game.tuning.set_option("carry_core", saved[3])
	var workshop = game.get_node("Workshop")
	var strip: Control
	for control in workshop.find_children("*", "Control", true, false):
		if control.get_script() != null and control.get_script().resource_path.ends_with("/station_strip.gd"):
			strip = control
	var captions := []
	if strip != null:
		for label in strip.find_children("*", "Label", true, false):
			captions.append(label.get_theme_font_size("font_size"))
	var source := _source("ui/station_strip.gd") if strip != null else ""
	_record("SYS-04", "station_strip_ui", {
		"mounted": strip != null and not workshop.get("station_prompt") is Label,
		"caption_floor": captions.min() >= 15 if not captions.is_empty() else _has(source, "UiTokens.CAPTION|WordBudget.CAPTION_MIN_PX"),
		"keycaps": _has(source, "keycap|glyph"), "maker": _has(source, "maker")})
	var rig = build.field_rig
	var counts := []
	if _methods(rig, ["recipes", "select_recipe"]):
		for world in [1, 2, 3]:
			game.flow.enter_stage(game.ctx.stages.last_of(world), Vector3.ZERO, false)
			var valid := {}
			var options: Array = rig.call("recipes", world)
			for i in options.size():
				var recipe = options[i]
				var ids = recipe.get("parts", []) if recipe is Dictionary else recipe
				var choice = rig.call("select_recipe", world, i)
				var equipped = choice
				for method in ["equipped_parts", "loadout", "active_recipe", "selected_recipe"]:
					if rig.has_method(method):
						equipped = rig.call(method)
						break
				if equipped is Dictionary:
					equipped = equipped.get("parts", [])
				if not equipped is Array or equipped != ids:
					continue
				var start: int = rig.jury_chains()
				game.player.set_velocity_now(Vector3.RIGHT * 20.0)
				game.events.dashed.emit(Vector3.RIGHT)
				var at: Vector3 = game.player.shown_position()
				game.events.shot_fired.emit("probe", at, at + Vector3.RIGHT)
				rig.slam(at)
				if ids is Array and _dispatches(ids) and rig.jury_chains() > start:
					valid[str(ids)] = true
			counts.append(valid.size())
	_record("SYS-05", "field_rig_selectable", {"live_recipes": counts.size() == 3 and counts.min() >= 2}, {"valid": counts})


func _restored(run) -> bool:
	return run.bonus_cores == 1 and run.arrived_core == 1 and run.carried_core == 0 and run.core_seat == "" and run.companion.sockets == ["primer_coil", "escape_vent"]


func _band(game, at: Vector3) -> Array:
	var terminal = game.build.economy
	var edges := []
	for distances in [range(60, 12, -1), range(13, 61)]:
		for distance in distances:
			game.player.reset_to(at + Vector3.UP * distance)
			terminal.step()
			var shown := false
			for key in ["preview", "previewing", "preview_station", "preview_visible"]:
				var value = terminal.call(key) if terminal.has_method(key) else terminal.get(key)
				if value:
					shown = true
			if shown == edges.is_empty():
				edges.append(distance)
				break
		if edges.is_empty():
			return []
	return edges if edges.size() == 2 else []


func _meta(game, band: Array) -> void:
	var terminal = game.build.economy
	var profile = game.ctx.profile
	var initial: int = terminal.reroll_price()
	for id in Meta.ids():
		if Meta.row(id).effect in ["extra_reroll", "shelf_preview"]:
			profile.earn(Meta.row(id).grant, 1.0)
	game.progress.reconcile_settled()
	var earned: bool = profile.has_option("spare_reroll") and profile.has_option("shelf_preview")
	Meta.open_earned(profile)
	var gates = game.build.gates
	gates.open(Parts.ids().slice(0, 2), game.player.shown_position(), Vector3.FORWARD, game.run.parts)
	game.player.reset_to(gates.offers[0].at)
	terminal.step()
	var balance: int = game.run.cogs
	var price: int = terminal.reroll_price()
	var rerolled: bool = terminal.take("reroll")
	var debit: int = balance - game.run.cogs
	var free: bool = initial > 0 and price == 0 and rerolled and debit == 0
	gates.close()
	var reach := []
	if not game.world.activities.sites.is_empty():
		reach = _band(game, game.world.activities.sites[0].global_position)
	var stock := []
	var samples := []
	for codes in [[], ["code_single_docket"]]:
		game.run.extra["overrides"] = codes
		var matches := 0
		var sampled := 0
		var saved_seed: int = game.run.run_seed
		var saved_override = game.run.run_seed_override
		for sample in 8:
			game.run.run_seed = 42 + sample
			game.run.run_seed_override = game.run.run_seed
			game.flow.enter_stage(1, Vector3.ZERO, false)
			game.world.activities.finish_build()
			if game.world.activities.sites.is_empty():
				continue
			game.player.reset_to(game.world.activities.sites[0].global_position)
			terminal.step()
			if terminal.station == "Salvage" and terminal.pick != "":
				sampled += 1
				if Parts.maker_of(terminal.pick) == "spillway_works":
					matches += 1
		game.run.run_seed = saved_seed
		game.run.run_seed_override = saved_override
		samples.append(sampled)
		stock.append(matches)
	game.run.extra.erase("overrides")
	var story := Story.new()
	var hint = story.call("next_pair_beat", Story.pair_ids()[0], profile) if story.has_method("next_pair_beat") else null
	_record("SYS-06", "meta_options_live", {"earned": earned, "free_reroll": free,
		"preview": not reach.is_empty() and not band.is_empty() and reach[0] > band[0],
		"docket": samples == [8, 8] and stock[1] > stock[0], "pair_beat": hint != null and str(hint).length() >= 10}, {"stock": stock, "sampled": samples, "price": price, "rerolled": rerolled, "debit": debit})


func _dispatches(parts: Array) -> bool:
	var rig := Rig.new()
	var recipe: Array[Resource] = []
	for id in parts:
		var part := Rig.load_part(id)
		if not rig.equip(part).ok:
			return false
		recipe.append(part)
	var reactions := 0
	for part in recipe:
		var event := rig.dispatch(part.trigger, {"speed": 20.0, "ball_speed_mps": 20.0, "origin": Vector3.ZERO})
		reactions += event.reactions.size()
		if event.capped or event.depth_capped or not event.fired.any(func(hit): return hit.part_id == part.id):
			return false
	return reactions > 0 and rig.equipped_parts().size() == parts.size()


func _panel_center(panel: Control) -> Color:
	var style := panel.get_theme_stylebox("panel")
	var color := Color.TRANSPARENT
	if style is ScrapFrame:
		if style.textured and style.bg_color.a > 0.0:
			var frame := style as ScrapFrame
			style = Tokens.nine_patch(frame.hand)
			style.modulate_color = Color(Color.WHITE, frame.fade)
		else:
			color = style.bg_color * Color(Color.WHITE, style.fade)
	if style is StyleBoxFlat and style.draw_center:
		color = style.bg_color
	elif style is StyleBoxTexture and style.draw_center and style.texture != null:
		var image: Image = style.texture.get_image()
		if image.is_compressed():
			image.decompress()
		color = image.get_pixelv(image.get_size() / 2) * style.modulate_color
	return color * panel.modulate * panel.self_modulate


func _dark_panel(center: Color) -> bool:
	return center.a > 0.0 and center.get_luminance() < 0.25


func _words(node: Node, visible_only := false) -> String:
	var words := PackedStringArray()
	for child in node.find_children("*", "Control", true, false):
		if visible_only and not child.is_visible_in_tree():
			continue
		if child is Label or child is Button or child is RichTextLabel:
			words.append(child.text)
	return " ".join(words)


func _veil(node: Node) -> float:
	for rect in node.find_children("*", "ColorRect", true, false):
		if rect.anchor_right == 1.0 and rect.anchor_bottom == 1.0:
			return rect.color.a
	return -1.0


func _ui(game) -> void:
	var workshop = game.get_node("Workshop")
	var menu = game.find_child("PauseMenu", true, false)
	var pick = workshop.pick
	var cards: Array = pick.cards()
	if cards.is_empty() and game.flow.start_card != null:
		game.flow.start_card.set_interactive(true)
		game.flow.start_card.show_picks(game.run, game.ctx.profile)
		cards = [game.flow.start_card] if not game.flow.start_card.tiles().is_empty() else []
	var shown := cards.filter(func(card): return card.is_visible_in_tree())
	menu.open()
	var alpha := _veil(menu)
	var pause_plate := menu.find_child("PauseDeckPlate", true, false) as Control
	var center := _panel_center(pause_plate).a if pause_plate != null else 0.0
	var hush := not shown.is_empty() and shown.all(func(card):
		return not card.is_visible_in_tree() or card.modulate.a <= 0.15)
	var opened: bool = menu.is_open()
	var settings = menu.settings_page()
	var words := _words(menu) + _words(game.screens)
	menu.press("settings")
	var settings_words := _words(settings, true)
	menu.close()
	game.flow.start_card.hide_card()
	var tree = workshop.tree()
	var choices: Array = tree.offered(tree.class_id, 1)
	pick.open(tree.class_id, 1, choices, [], game.run.class_def.color, tree.offer_kind(1))
	for i in 60:
		if pick.cards().all(func(card): return card.modulate.a > 0.95):
			break
		await process_frame
	var visible_cards: Array = pick.cards().filter(func(card): return card.is_visible_in_tree() and card.modulate.a > 0.5)
	menu.open()
	var quiet: bool = menu.is_open() and not visible_cards.is_empty() and visible_cards.all(func(card):
		return not card.is_visible_in_tree() or card.modulate.a <= 0.15)
	_record("UI-03", "ui_pause_settings", {"opaque": opened and (alpha >= 0.88 or (center >= 0.94 and hush and quiet)),
		"hush": opened and hush, "tree_hush": quiet,
		"plain": "Breath" not in words and "music dynamics" in words.to_lower(),
		"debug_only": not settings_words.is_empty() and "Dev build" not in settings_words},
		{"alpha": alpha, "center_alpha": center, "start_cards": shown.size(), "tree_cards": visible_cards.size()})
	menu.close()
	pick.close()
	var page := Customize.new()
	root.add_child(page)
	page.open(game.ctx.profile, game.progress)
	page.refresh_preview(false)
	var pivot := page.preview_rec().get("pilot") as Node3D
	var facing := -pivot.global_basis.z.normalized().z if pivot != null else -1.0
	var lit := false
	for world in page.find_children("*", "WorldEnvironment", true, false):
		var env = world.environment
		lit = env != null and (env.background_color.s > 0.2 or env.sky != null) and not page.find_children("*", "Light3D", true, false).is_empty()
	page.free()
	var paint := _source("ui/customize_page.gd")
	_record("UI-04", "ui_customize_hero", {"forward": facing > 0.2, "lit": lit,
		"swatches": _has(paint, "pinstripe|draw_line[(]|draw_colored_polygon|GradientTexture")}, {"forward_z": facing})
	var model := Companion.new()
	model.acquire("primer_coil")
	model.acquire("escape_vent")
	model.assemble(["primer_coil", "escape_vent"])
	var original = game.run.companion
	game.run.companion = model.to_dict()
	var panel = workshop.companion_panel
	panel.open()
	var opacity := _veil(panel)
	_record("UI-05", "ui_companion_schematic", {"veil": opacity >= 0.0 and opacity <= 0.70,
		"schematic": panel.socket_icons().size() == 2 and "SPIL-9" in _words(panel),
		"clear": "clear sockets" in (_words(panel) + panel.empty_cap()).to_lower()}, {"alpha": opacity})
	panel.close()
	game.run.companion = original
	var mixed := 0
	for page_id in ["work_orders_page", "achievements_page", "launch_card"]:
		if "Hand.OLD_WORKS" in _source("ui/" + page_id + ".gd"):
			mixed += 1
	var orders := Orders.new()
	root.add_child(orders)
	orders.refresh(game.ctx.profile)
	var header := orders.get_child(0) as PanelContainer
	var header_box := header.get_theme_stylebox("panel") if header != null else null
	var thin := 0
	for button in orders.order_rows.values():
		var box: StyleBox = button.get_theme_stylebox("normal")
		var plated: bool = button.get_children(true).any(func(child): return child is Shell.PlateBacking)
		if not plated and box is StyleBoxFlat and maxi(box.border_width_top, box.border_width_left) <= 2 and box.get_margin(SIDE_LEFT) >= 8:
			thin += 1
	_record("UI-01", "ui_frame_grammar", {
		"unified": mixed == 0 and header_box != null and header_box.get("hand") == Tokens.Hand.KEEPER,
		"inset": thin > 0 and thin == orders.order_rows.size()},
		{"old_headers": mixed, "rows": orders.order_rows.size(), "thin": thin})
	orders.free()
	game.events.flow_changed.emit("dead")
	var ledger = game.screens.find_child("RunLedger", true, false)
	var paper := _panel_center(ledger)
	var chase := Chase.new(Chase.reading(game.ctx.profile, 1, func(_id): return false))
	var margin := chase.get_theme_stylebox("panel").get_margin(SIDE_TOP)
	chase.free()
	var box := Rect2(0, 0, 320, 100)
	var ratio := Comic.caption_rect(box, "The last shift is over", 1.0).size.y / box.size.y
	_record("UI-02", "ui_summary_manifest", {"dark_manifest": _dark_panel(paper),
		"clear_header": margin >= 18, "compact": ratio <= 0.35},
		{"luminance": paper.get_luminance(), "margin": margin, "ratio": ratio})
	game.events.flow_changed.emit(game.flow.state_name())
	var book := _source("ui/logbook_page.gd")
	_record("UI-06", "ui_logbook_detail", {"header": _has(book, "stamp|schematic") and _has(book, "progress"),
		"action": _has(book, "next_pair_beat|trigger_hint|pair_hint"), "hush": _has(book, "hush.*(radio|toast)|suppress.*(radio|toast)|mute.*radio|radio.*(hush|mute)")})
	var flourish = game.presentation.flourish
	flourish.stop_all()
	flourish.play("brindle_arrival", 42, {}, "short")
	flourish.advance(0.3)
	await process_frame
	var card := game.find_child("FlourishCard", true, false) as Control
	var dark := false
	var clear := false
	if card != null:
		dark = _dark_panel(_panel_center(card))
		var screen := root.get_visible_rect().size
		var reserved := Rect2(Vector2(0, screen.y * 0.45), Vector2(screen.x * 0.28, screen.y * 0.55))
		clear = card.size.x > 0 and not reserved.intersects(card.get_global_rect())
	flourish.stop_all()
	var camp = game.screens.camp_page()
	var plate = camp.find_child("CampLedgerPlate", true, false)
	var inset: StyleBox = plate.get_theme_stylebox("panel")
	var padding := minf(inset.get_margin(SIDE_LEFT), inset.get_margin(SIDE_TOP))
	var moments := _body(_source("core/run_moments.gd"), "_grab_into")
	var comic := _source("ui/comic_page.gd") + _body(_source("ui/screens.gd"), "_show_comic_page")
	var cannon := _locked_preview("remembered_cannon")
	var sibling := _locked_preview("runner_gunner")
	_record("UI-07", "ui_hud_popups_polish", {"compact": Banner.CARD_HEIGHT <= 190.0,
		"boss": dark and clear, "cannon": cannon.get("dark", false) and sibling.get("dark", false),
		"comic": _has(moments + comic, "tree_pick|TreePick|pick.is_open|card_holds_only") and _has(moments + comic, "defer|pending|await"),
		"camp": padding >= 18.0}, {"height": Banner.CARD_HEIGHT, "inset": padding,
		"boss_dark": dark, "boss_clear": clear, "cannon_view": cannon, "sibling_view": sibling})


func _locked_preview(id: String) -> Dictionary:
	var card := Card.new(ClassDef.by_id(id), "", 340.0, Card.HEIGHT - 40.0)
	root.add_child(card)
	card.set_locked(true)
	var view := card.preview.get_child(0) as SubViewport
	var result := {}
	if view != null and view.get_camera_3d() != null:
		var env := view.get_camera_3d().environment
		var dark := view.transparent_bg or env.background_color.get_luminance() < 0.25
		var bright_props := []
		for prop in view.get_children():
			if not prop is MeshInstance3D or not prop.is_visible_in_tree():
				continue
			var size: Vector3 = prop.get_aabb().size * prop.scale.abs()
			if minf(size.x, size.z) < 1.0:
				continue
			var mat := prop.get_active_material(0) as BaseMaterial3D
			if mat == null or mat.albedo_color.a == 0.0:
				continue
			var light := mat.emission.get_luminance() * mat.emission_energy_multiplier if mat.emission_enabled else 0.0
			if maxf(light, mat.albedo_color.get_luminance()) >= 0.25:
				bright_props.append(prop.name)
		result = {"dark": dark and bright_props.is_empty(), "bright_props": bright_props}
	card.free()
	return result


func _contract_device(game, kind: String):
	var run = game.run
	for key in 64:
		if Trade.contract_for_stage(1, key).id == kind:
			run.run_seed = key
			break
	game.flow.enter_stage(1, Vector3.ZERO, false)
	run.trade_contracts = Trade.empty_contracts(1)
	run.stage_time = 60.0
	run.hp = run.max_hp
	var interact = game.world.interact
	interact.finish_build()
	for device in interact.devices:
		if is_instance_valid(device) and device.get_meta("trade_contract", "") == kind:
			return device
	return null


func _routes(game) -> void:
	var run = game.run
	run.add_cogs(1500)
	var charges := []
	var trade := Trade.new()
	for bid in [40, 90, 160]:
		var device = _contract_device(game, Trade.SALVAGE_AUCTION)
		if device == null:
			continue
		if device.has_method("select_bid"):
			device.call("select_bid", bid)
		else:
			device.spec["bid_cogs"] = bid
		var before: int = run.cogs
		game.world.interact.fire(device)
		game.world.interact.fire(device)
		if Trade.contract_status(run).get("auction_spent", false):
			charges.append(before - run.cogs)
	var costs := []
	var outcomes := []
	for end in [90.0, 105.0, 115.0]:
		var device = _contract_device(game, Trade.OVERTIME_CONTRACT)
		if device == null:
			continue
		var hp: float = run.hp
		game.world.interact.fire(device)
		costs.append(hp - run.hp)
		run.stage_time = end
		var result: Dictionary
		if trade.has_method("settle_contract"):
			result = trade.call("settle_contract", run, Trade.OVERTIME_CONTRACT, end)
		else:
			result = trade.call("settle_overtime_contract", run, end)
		if result.get("ok", false):
			outcomes.append(result.get("won"))
	_record("SYS-07", "contracts_single_debit", {"single_debit": charges == [40, 90, 160],
		"no_chest_cost": costs == [0.0, 0.0, 0.0], "relative_deadline": outcomes == [true, true, false]},
		{"charges": charges, "hp_paid": costs, "wins": outcomes})
	var draws := []
	for world in [2, 3]:
		var ids := {}
		for row in Library.rows_for_world(world):
			if row.kind == "trade":
				ids[row.id] = true
		var rng := RandomNumberGenerator.new()
		rng.seed = 42
		var seen := {}
		for i in 128:
			var offer := Trade.draw(Trade.memory(), game.ctx.stages.last_of(world), rng, false)
			var id = offer.get("interior_id", "")
			if ids.has(id):
				seen[id] = true
		draws.append(seen.size())
	var stake := _source("world/stake_devices.gd")
	_record("SYS-08", "world_trade_catalogs", {"both_worlds": draws.min() > 0,
		"metadata": "rarities" in stake and "high_impact" in stake}, {"distinct_counters": draws})
	var pays := {}
	var preserved := true
	for site in ["enemy_camp", "hold_the_relay", "hauler_bounty", "surge_run", "ambush_altar"]:
		var pay: Dictionary = Activities.RULES[site].pay
		preserved = preserved and pay.scrap == 180
		pays[str([pay.get("cogs", 0), pay.get("reward_kind"), pay.get("maker_policy")])] = true
	game.ctx.calm = false
	game.flow.enter_stage(1, Vector3.ZERO, false)
	var merged := {}
	var site_ids := []
	game.world.activities.finish_build()
	for site in game.world.activities.sites:
		site_ids.append(site.id)
		if site.id in ["enemy_camp", "hold_the_relay", "hauler_bounty", "surge_run", "ambush_altar"]:
			var pay: Dictionary = site.rule.pay
			merged[str([pay.get("cogs", 0), pay.get("reward_kind"), pay.get("maker_policy")])] = true
	var overtime := _source("world/overtime.gd")
	var prompt := _source("ui/world_prompt.gd")
	_record("SYS-09", "activities_differentiated_pay", {"mass": preserved, "distinct": pays.size() == 5,
		"merger": merged.size() >= 2, "preview": _has(prompt, "reward_kind|maker_policy|stakes|cogs") and _has(overtime, "pot_for[(]rings *[+] *1|next_reward")},
		{"policies": pays.size(), "live": merged.size(), "sites": site_ids})
	var enabled := []
	var defaults := Tuning.new()
	for key in ["called_shot", "carry_core"]:
		if defaults.option(key) == "on":
			enabled.append(key)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.flow.enter_stage(1, Vector3.ZERO, false)
	game.player.tuning.set_option("called_shot", "on")
	var shot = game.build.called_shot
	var body: RigidBody3D = game.player.body()
	var warden = game.flow.warden
	var active := false
	var unchanged := false
	if is_instance_valid(warden):
		var aim: Vector3 = game.ctx.aim_forward()
		game.player.reset_to(warden.global_position - aim * 30.0, aim * 9.0)
		warden.global_position = game.ctx.aim_origin() + aim * 30.0
		game.player.intent.brake_held = false
		var velocity := body.linear_velocity
		var look: Vector3 = game.ctx.aim_forward()
		game.events.warden_engaged.emit(run.stage)
		var initial: String = shot.state
		var intent = game.player.intent
		for i in 2 * Engine.physics_ticks_per_second:
			shot.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
			if body.linear_velocity != velocity or game.ctx.aim_forward() != look or shot.state == "called":
				break
			if initial != "window" and shot.state == "window":
				break
		if shot.state == initial and body.linear_velocity == velocity and game.ctx.aim_forward() == look:
			for method in ["call_shot", "trigger_call"]:
				if shot.has_method(method) and shot.get_method_argument_count(method) == 0:
					shot.call(method)
					break
			if shot.state == initial:
				var previous_interact: bool = intent.interact_pressed
				intent.interact_pressed = true
				shot.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
				intent.interact_pressed = previous_interact
		active = (shot.state == "called" and shot.called != "") or (initial != "window" and shot.state == "window")
		unchanged = not intent.brake_held and velocity.length() > 0.0 and body.linear_velocity == velocity and game.ctx.aim_forward() == look
	_record("SYS-10", "called_shot_momentum_safe", {"defaults": enabled.size() == 2,
		"no_brake": active, "momentum": active and unchanged}, {"on": enabled, "state": shot.state})


func _grove(kind: String) -> Dictionary:
	var row := {"id": "probe", "element": "anchor_field", "landform": kind, "at": [0, 0],
		"size": [180, 14, 120], "yaw_deg": 0, "recipe": "anchor_hoodoo", "y": null}
	var posts := Park.anchor_posts(row)
	var parent := Node3D.new()
	var field := Park.place_anchor_field(row, parent)
	var meshes := {}
	for view in field.find_children("*", "MultiMeshInstance3D", true, false):
		if view.multimesh != null and view.multimesh.instance_count > 0 and view.visibility_range_begin == 0:
			meshes[view.multimesh.mesh] = true
	var scales := {}
	var turns := {}
	for xf in Park.anchor_draws(row, posts, Callable(), field.transform, true):
		scales[xf.basis.get_scale().snapped(Vector3.ONE * 0.01)] = true
		turns[xf.basis.orthonormalized()] = true
	parent.free()
	var gaps := {}
	var route := [{"a": Vector2(0, -100), "b": Vector2(0, 100), "half": Park.ROUTE_LANE_HALF_M}]
	var offsets := {}
	var clear := true
	for post in Park.anchor_posts(row, route):
		var gap := absf(post.x)
		clear = clear and gap > Park.ROUTE_LANE_HALF_M
		if gap < Park.ROUTE_LANE_HALF_M + Park.ANCHOR_PITCH_M:
			offsets[snappedf(gap, 0.5)] = true
	var uniform := 0
	for i in range(1, posts.size()):
		var nearest := INF
		for other in posts:
			if other != posts[i]:
				nearest = minf(nearest, posts[i].distance_to(other))
		gaps[snappedf(nearest, 0.25)] = true
		if is_equal_approx(nearest, Park.ANCHOR_PITCH_M):
			uniform += 1
	return {"staggered": clear and offsets.size() >= 3, "posts": posts.size(), "spacing_bins": gaps.size(), "regular": uniform, "meshes": meshes.size(),
		"scales": scales.size(), "turns": turns.size()}


func _world() -> void:
	var groves := {}
	var organic := true
	var varied := true
	for kind in ["slickrock", "sky_island"]:
		var m := _grove(kind)
		groves[kind] = m
		organic = organic and m.posts > 2 and m.spacing_bins >= 3 and m.regular < m.posts / 2
		varied = varied and m.meshes >= 2 and m.scales >= 2 and m.turns >= 2
	_record("WORLD-01", "world_anchor_groves", {"organic": organic, "variants": varied,
		"waymarks": groves.slickrock.staggered and groves.sky_island.staggered}, groves)
	var beam := _source("presentation/landmark_beam.gdshader")
	var launch := Launch.new()
	root.add_child(launch)
	launch.setup()
	var target := launch.mark_landing(Vector3.UP * 10.0, Vector3(30, 20, 0), func(_x, _z): return 0.0)
	var projected := false
	for mesh in launch.find_children("*", "MeshInstance3D", true, false):
		if mesh.visible and mesh.global_position.distance_to(target) < 1.0 and mesh.material_override is ShaderMaterial:
			projected = true
	var rings := launch.landing_rings()
	launch.free()
	var activity := _source("world/activity_view.gd")
	_record("WORLD-02", "world_beacons_and_launch", {
		"additive": "blend_add" in beam and not "depth_draw_opaque" in beam,
		"aerial": not "fog_disabled" in beam or _has(beam, "distance.*fade|fade.*distance"),
		"launch": rings == 0 and projected,
		"mast": _has(activity, "mast|plume|flare") and not _has(activity, r"(height|pole|cylinder).*\b[3-9][0-9]\.0")})
	var deck := _body(_source("presentation/highdraft_scenery.gd"), "_net_deck")
	var net := preload("res://src/presentation/highdraft_finishes.gd").catch_floor_material()
	var weave := net.shader.code
	_record("WORLD-03", "world_crown_net_deck", {"net": _has(weave, "METALLIC *=") and _has(weave, "weave|rope|cable") and _has(weave, "ALPHA_SCISSOR_THRESHOLD *=|discard *;"),
		"cutout": _has(weave, "ALPHA_SCISSOR_THRESHOLD *=|discard *;"), "supports": _has(deck, "guy|bollard")})
	var waking := _source("boss/waking_floors.gd") + _source("presentation/arena_waking_dress.gd") + _source("presentation/arena_waking_shaft.gd")
	var mind := _source("boss/mind.gd") + _source("presentation/arena_mind_dress.gd")
	_record("WORLD-05", "world_waking_mind_arenas", {
		"clearance": _has(waking, "skylight|underside") and _has(waking, "rib|shaft"),
		"four": not _has(waking, r"clampi\(.*phase.*, 1, 3\)") and _has(waking, "phase.*4"),
		"pads": _has(mind, "grat|tread") and _has(mind, "copper|slate"), "horizon": _has(mind, "spire") and _has(mind, "stepped|terrace|tiered")})
	var bowl := _source("presentation/arena_bowl_dress.gd")
	var gate := _source("build/reward_gates.gd")
	_record("WORLD-06", "world_bowl_and_gates", {"ramp": _has(bowl, "ramp.*(rivet|cheek)|(rivet|cheek).*ramp"),
		"marks": _has(bowl, "chevron") and _has(gate, "chevron"), "curtain": _has(gate, "shimmer|curtain")})


func _ending(game) -> void:
	var sequence := Ending.new()
	root.add_child(sequence)
	sequence.start(game)
	sequence.advance(Ending.ESTABLISH_SECONDS)
	var camera := sequence.camera
	var crew := sequence.shell.position
	var height := camera.position.y - crew.y
	var overlook := height > 5.0 and camera.is_position_in_frustum(crew)
	sequence.advance(Ending.TOTAL_SECONDS - sequence.elapsed - 1.0)
	for i in 60:
		if sequence.crater.find_children("*", "MeshInstance3D", true, false).size() > 0:
			break
		await process_frame
		sequence.advance(0.0)
	var detail := {}
	for mesh in sequence.crater.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null and mesh.is_visible_in_tree():
			detail[mesh.mesh] = true
	_record("WORLD-04", "world_meteor_ending", {"dressed": detail.size() >= 6,
		"overlook": overlook},
		{"meshes": detail.size(), "height": height})
	sequence.cancel()
	sequence.queue_free()


func _extent(dress: Node3D) -> float:
	var radius := 0.0
	for pattern in ["EscapeWheel*", "HaloVane*"]:
		for mesh in dress.find_children(pattern, "MeshInstance3D", true, false):
			if not mesh.is_visible_in_tree():
				continue
			var box: AABB = mesh.get_aabb()
			for i in 8:
				var p := dress.to_local(mesh.to_global(box.get_endpoint(i)))
				radius = maxf(radius, Vector2(p.x, p.z).length())
	return radius


func _encounters(game) -> void:
	game.flow.enter_stage(game.ctx.stages.last_of(2), Vector3.ZERO, false)
	Harness.enter(game, Vector3.ZERO)
	await physics_frame
	var dress = game.find_child("WakingDress", true, false)
	var waking = dress.get_parent()
	var bell = waking.find_child("BellHousing", true, false)
	var original := float(bell.global_position.y)
	waking.set_physics_process(false)
	waking.phase = 4
	waking.warden.global_position = waking.arena_center() + Vector3.RIGHT * 13.0
	for i in maxi(30, Engine.physics_ticks_per_second / 2):
		await physics_frame
	var drop := original - float(bell.global_position.y)
	var mantle := _source("boss/waking_mantle.gd") + _source("boss/waking_mantle.gdshader")
	var furnace := _source("boss/waking_dress.gd") + mantle
	_record("ENC-01", "enc_waking_phase4", {
		"phase": dress.phase_visual_state().phase == 4 and not _has(mantle, r"clampi\(.*phase.*, 1, 3\)"),
		"collapsed": not bell.is_visible_in_tree() or drop > 1.0,
		"magma": _has(furnace, "magma|incandescent") and _has(furnace, "FlashGuard.(emit|spike)")},
		{"bell_drop": drop, "visual_phase": dress.phase_visual_state().phase})
	waking.exit_arena()
	await physics_frame
	game.flow.enter_stage(game.ctx.stages.last_of(3), Vector3.ZERO, false)
	Harness.enter(game, Vector3.ZERO)
	await physics_frame
	var clockwork = game.find_child("MindDress", true, false)
	var mind = clockwork.get_parent()
	var p1 := _extent(clockwork)
	mind.set_physics_process(false)
	mind.phase = 4
	for i in maxi(30, Engine.physics_ticks_per_second / 2):
		await physics_frame
	var p4 := _extent(clockwork)
	var rider := _source("presentation/brindle_rider.gd")
	_record("ENC-02", "enc_mind_brindle_phase4", {
		"expanded": p1 > 0.0 and p4 > p1 * 1.12 and clockwork.phase_visual_state().phase == 4,
		"finish": "InkOutline" in rider and _has(rider, "weather"),
		"boost": _has(rider, "boost|exhaust") and _has(rider, "phase.*4")},
		{"p1_extent": p1, "p4_extent": p4})
	mind.exit_arena()
	await _wardens(game)
	var pod := Node3D.new()
	var cluster: MeshInstance3D = Gear.mount_cockpit_rig(pod).gauges
	var top := cluster.position.y + cluster.get_aabb().end.y
	var lit := 0
	for i in cluster.mesh.get_surface_count():
		var mat := cluster.get_active_material(i) as StandardMaterial3D
		if mat != null and mat.emission_enabled and mat.emission_energy_multiplier > 0.1:
			lit += 1
	pod.free()
	_record("ENC-04", "enc_cockpit_clearance", {"below_origin": top < 0.0, "lit_clearance": lit > 0 and top < 0.0},
		{"bezel_top": top, "lit_surfaces": lit})
	var ring := Vfx.ring_view(0, Color.WHITE)
	var shader := ring.get_active_material(0) is ShaderMaterial
	ring.free()
	var radii := []
	var shell = game.build.accretion
	shell.set_lattice(true)
	for heft in [1, 2, 3]:
		shell.show_build(game.run.mass, game.run.parts, [], heft)
		for collider in game.player.body().find_children("*", "CollisionShape3D", true, false):
			if collider.shape is SphereShape3D:
				radii.append(collider.shape.radius)
				break
	# Restore synergy halos before panel_gained recomputes the live build.
	game.build.recompute()
	await process_frame
	await process_frame
	var at: Vector3 = game.player.shown_position()
	var before := _effects(game, at)
	game.events.panel_gained.emit("probe", 1, at, false)
	await process_frame
	var ordinary := _effects(game, at)
	game.events.panel_gained.emit("probe", 2, at, true)
	await process_frame
	var jackpot := _effects(game, at)
	_record("ENC-05", "enc_accretion_and_jackpot", {
		"growth": Accretion.LATTICE_SHELL_PER_CLASS > 0.0 and Accretion.shell_scale(3, true) > Accretion.shell_scale(1, true),
		"visual_only": radii.size() == 3 and radii.min() > 0 and radii.min() == radii.max(),
		"shader": shader, "burst": jackpot > ordinary and _has(_source("presentation/panel_fx.gd"), "FlashGuard[.](emit|spike)")},
		{"shell_per_class": Accretion.LATTICE_SHELL_PER_CLASS, "radii": radii, "effects": [before, ordinary, jackpot]})


func _effects(game, at: Vector3) -> int:
	var count := 0
	for view in game.find_children("*", "GeometryInstance3D", true, false):
		if view.is_visible_in_tree() and view.global_position.distance_to(at) < 6.0:
			count += 1
	return count


func _materials(node: Node) -> Array:
	var materials := []
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		for i in mesh.mesh.get_surface_count():
			var material = mesh.get_active_material(i)
			if material != null and not material in materials:
				materials.append(material)
	return materials


func _energy(mat: Material) -> float:
	if mat is BaseMaterial3D and mat.emission_enabled:
		return mat.emission_energy_multiplier * mat.emission.v
	if mat is ShaderMaterial and mat.shader != null:
		for param in mat.shader.get_shader_uniform_list():
			if _has(param.name, "emiss|glow"):
				var value = mat.get_shader_parameter(param.name)
				if value is float:
					return value
	return 0.0


func _wardens(game) -> void:
	game.ctx.calm = true
	game.flow.force_warden = true
	var previous_guard := Guard.on
	Guard.on = true
	var glow := []
	var porcelain := []
	var mounts := []
	for stage in [2, 4, 5, 6]:
		var spec: Dictionary = game.combat.warden_spec(stage)
		spec.stage = stage
		spec.family = {2: "reactor", 4: "swarm", 5: "mind", 6: "mind"}[stage]
		spec.variant = {2: "meltdown", 4: "brood", 5: "", 6: "choir"}[stage]
		var warden := Warden.new()
		game.add_child(warden)
		warden.setup(game.player, game.ctx.terrain, game, func(): return false, 1.0, spec)
		game.events.enemy_spawned.emit(warden, "warden")
		await process_frame
		await process_frame
		var rec: Dictionary = game.presentation.hero_assets.warden_of(warden)
		var tool = rec.get("mantle_tool")
		mounts.append(rec.get("mantle") != null)
		if stage <= 4:
			glow.append(_energy(tool) if tool != null else 0.0)
		else:
			var cream := false
			var brass := false
			for mat in _materials(warden):
				if mat is BaseMaterial3D:
					var color: Color = mat.albedo_color
					cream = cream or (color.get_luminance() > 0.75 and color.r > color.b and color.s < 0.25)
					brass = brass or (mat.metallic > 0.35 and color.r > color.b + 0.2 and color.g > color.b)
			porcelain.append(cream and brass)
		warden.queue_free()
	var heavy = game.combat.spawn_enemy("ballast_heavy", game.player.shown_position() + Vector3.RIGHT * 10.0)
	var ink := false
	if is_instance_valid(heavy):
		ink = heavy.find_child("*InkOutline*", true, false) != null
		for mat in _materials(heavy):
			var pass_mat = mat.next_pass
			while pass_mat != null:
				if pass_mat is ShaderMaterial and pass_mat.shader == Ink.ink("enemy").shader:
					ink = true
				pass_mat = pass_mat.next_pass
	_record("ENC-03", "enc_wardens_and_enemies", {
		"emissive": glow.min() > 0.1 and glow.max() <= Guard.emit(2.0),
		"palette": porcelain == [true, true], "ink": ink},
		{"energy": glow, "contrast": porcelain, "mounts": mounts, "heavy": is_instance_valid(heavy)})
	Guard.on = previous_guard
