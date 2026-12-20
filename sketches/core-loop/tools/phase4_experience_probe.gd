extends SceneTree

const Registry := preload("res://src/core/content_registry.gd")
const Game := preload("res://src/game.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const Park := preload("res://src/world/park/park_recipes.gd")
const Trade := preload("res://src/world/trade_pockets.gd")
const Library := preload("res://src/world/pockets/pocket_library.gd")
const Activities := preload("res://src/world/activities.gd")
const Rig := preload("res://src/build/jury_rig_synergies.gd")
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
	seed(42)
	var errors := Registry.validate(Registry.snapshot())
	if slice in ["all", "4.3"]:
		_world()
	if slice in ["all", "4.1A", "4.1B", "4.2", "4.4"]:
		var game := Game.new()
		game.test_mode = true
		root.add_child(game)
		while game.flow == null:
			await physics_frame
		await physics_frame
		game.ctx.calm = true
		game.ctx.spawner = game.combat
		if slice in ["all", "4.1B"]:
			_ui()
		Harness.start_run(game)
		if slice in ["all", "4.1A"]:
			_forge(game)
		if slice in ["all", "4.2"]:
			_routes(game)
		if slice in ["all", "4.4"]:
			await _encounters(game)
		game.free()
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file == null or results.is_empty():
		quit(2)
		return
	file.store_string(JSON.stringify({"results": results, "registry_errors": errors}))
	file.close()
	quit()


func _record(id: String, key: String, checks: Dictionary, measurements := {}) -> void:
	var passed := not checks.is_empty() and checks.values().all(func(value): return value == true)
	results.append({"id": "P4-" + id, "probe_key": key, "passed": passed, "detail": checks.merged(measurements)})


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
	var stations := _source("build/stations.gd")
	var shop := _source("build/shop.gd")
	var api := _methods(build, ["preview_change", "maker_target"])
	var delta := {}
	var same := false
	if api:
		game.flow.enter_stage(1, Vector3.ZERO, false)
		run.add_cogs(500)
		var ids := Parts.ids()
		run.add_part(ids[0], "probe")
		var before := JSON.stringify([run.parts, run.cogs, run.panels])
		delta = build.call("preview_change", ids[0], ids[1])
		same = before == JSON.stringify([run.parts, run.cogs, run.panels])
	var fields := str(delta.keys()).to_lower()
	_record("SYS-01", "build_preview_change", {
		"api": api, "unchanged": same, "maker": "maker" in fields, "synergy": "synerg" in fields,
		"lost_active": "active" in fields and _has(fields, "loss|lost|removed")}, {"fields": delta.keys()})
	var forge := _methods(terminal, ["offers", "select_fuel", "select_offer", "commit"])
	var count := 0
	var untouched := false
	if forge and api and not game.world.activities.sites.is_empty():
		game.player.reset_to(game.world.activities.sites[0].global_position)
		terminal.step()
		var held: Array = run.parts.duplicate()
		count = terminal.call("offers").size()
		untouched = held == run.parts and terminal.station == "Salvage"
	_record("SYS-02", "stations_selectable_forge", {
		"api": forge, "before_scrap": untouched and count >= 2,
		"preview_range": _has(stations, "preview_(range|radius)|range_preview"),
		"hysteresis": _has(stations, "hysteresis|hide_radius") and _has(stations, "active_range|const range|active_radius"),
		"no_brake": not "brake_held" in stations}, {"offers": count})
	var carry := stations + shop
	var saved := [run.stage, run.companion, run.bonus_cores, game.tuning.option("carry_core")]
	game.tuning.set_option("carry_core", "on")
	run.companion = {"sockets": ["primer_coil", "escape_vent"]}
	run.bonus_cores = 1
	run.stage = 5
	var available := bool(build.shop.stow_open())
	var displaced := String(run.stow_cost())
	run.stage = 6
	var final_open := bool(build.shop.stow_open())
	run.stage = saved[0]
	run.companion = saved[1]
	run.bonus_cores = saved[2]
	game.tuning.set_option("carry_core", saved[3])
	_record("SYS-03", "carry_core_preview", {
		"displaced": displaced == "escape_vent" and "stow_cost(" in carry,
		"preview": _has(carry, "core_preview|preview_core|stow_preview|preview_stow|displaced"),
		"stage_5": available, "stage_6_hidden": not final_open}, {"piece": displaced})
	var workshop := _source("ui/workshop.gd")
	var strip := ""
	if FileAccess.file_exists("res://src/ui/station_strip.gd"):
		strip = _source("ui/station_strip.gd")
	_record("SYS-04", "station_strip_ui", {
		"mounted": "StationStrip.new(" in workshop and not _has(workshop, "station_prompt.*Label.new"),
		"caption_floor": "CAPTION_MIN_PX" in strip and not _has(strip, 'font_size", (?:[0-9]|1[0-4])\\)'),
		"keycaps": _has(strip, "keycap"), "maker": _has(strip, "maker")})
	var rig = build.field_rig
	var selectable := _methods(rig, ["recipes", "select_recipe"])
	var counts := [0, 0, 0]
	if selectable:
		for world in [1, 2, 3]:
			var valid := {}
			for recipe in rig.call("recipes", world):
				var parts = recipe.get("parts", []) if recipe is Dictionary else recipe
				if parts is Array and _dispatches(parts):
					valid[str(parts)] = true
			counts[world - 1] = valid.size()
	_record("SYS-05", "field_rig_selectable", {"api": selectable, "all_worlds": counts.min() >= 2}, {"valid": counts})
	_record("SYS-06", "meta_options_live", {
		"run_effects": "func run_effects(" in _source("core/meta_options.gd") and "run_effects(" in stations,
		"free_reroll": "spare_reroll" in stations and "return 0" in _body(stations, "reroll_price"),
		"preview": "shelf_preview" in stations, "docket": "single_docket" in stations,
		"pair_beat": "func next_pair_beat(" in _source("core/pilot_story.gd")})


func _dispatches(parts: Array) -> bool:
	var rig := Rig.new()
	for id in parts:
		if not rig.equip_by_id(id).ok:
			return false
	for part in rig.equipped_parts():
		var event := rig.dispatch(part.trigger, {"speed": 20.0, "origin": Vector3.ZERO})
		if event.get("fired", []).is_empty() or event.get("reactions", []).is_empty():
			return false
	return not parts.is_empty() and rig.equipped_parts().size() == parts.size()


func _ui() -> void:
	var mixed := 0
	for page_id in ["work_orders_page", "achievements_page", "launch_card"]:
		var source := _source("ui/" + page_id + ".gd")
		if "Hand.OLD_WORKS" in source:
			mixed += 1
	var shell := _source("ui/page_shell.gd") + _source("ui/scrap_frame.gd")
	_record("UI-01", "ui_frame_grammar", {"unified": mixed == 0,
		"inset": _has(shell, "func .*inset.*(row|strip)|func .*strip.*inset")}, {"old_headers": mixed})
	var ledger := _body(_source("ui/screens.gd"), "_run_ledger")
	_record("UI-02", "ui_summary_manifest", {"no_cream_fill": not _has(ledger, "bg_color.*LEDGER_CREAM"),
		"dark_manifest": _has(ledger, "slate|charcoal|manifest|keeper|gunmetal")})
	var pause := _source("ui/pause_menu.gd")
	var settings := _source("ui/settings_pages.gd")
	var plate := root.find_child("PauseDeckPlate", true, false) as PanelContainer
	var alpha := -1.0
	if plate != null:
		var style := plate.get_theme_stylebox("panel")
		if style is StyleBoxTexture:
			alpha = style.modulate_color.a
		elif style is StyleBoxFlat:
			alpha = style.bg_color.a
	_record("UI-03", "ui_pause_settings", {"opaque": alpha >= 0.94,
		"hush": _has(pause, "pick.*(hide|visible|hush|modulate)|hush.*pick"),
		"plain": not '"Breath"' in settings and _has(settings, "music dynamics"),
		"debug_only": not "Dev build" in settings or _has(settings, "(debug_build|[.]dev)[^\\n]*\\n[^\\n]*Dev build")}, {"alpha": alpha})
	var page := Customize.new()
	var pivot := page.find_child("Turntable", true, false) as Node3D
	var facing := -pivot.basis.z.z if pivot != null else -1.0
	var lit := false
	for world in page.find_children("*", "WorldEnvironment", true, false):
		lit = world.environment != null and world.environment.ambient_light_energy > 0.0 and not page.find_children("*", "Light3D", true, false).is_empty()
	page.free()
	_record("UI-04", "ui_customize_hero", {"forward": facing > 0.2, "lit": lit}, {"forward_z": facing})
	var companion := _source("ui/companion_panel.gd")
	var veil := RegEx.create_from_string(r"_veil.color\s*=\s*Color\(.*,[ ]*([0-9.]+)\)").search(companion)
	var opacity := veil.get_string(1).to_float() if veil != null else -1.0
	_record("UI-05", "ui_companion_schematic", {"veil": opacity >= 0.0 and opacity <= 0.70,
		"schematic": _has(companion, "schematic|socket_icon|socket_diagram") and "SPIL-9" in companion,
		"clear": "Clear sockets" in companion and not "[U] X" in companion}, {"alpha": opacity})
	var book := _source("ui/logbook_page.gd")
	_record("UI-06", "ui_logbook_detail", {"header": _has(book, "stamp|schematic") and _has(book, "progress"),
		"action": _has(book, "next_pair_beat|trigger_hint|pair_hint"), "hush": _has(book, "hush.*(radio|toast)|suppress.*(radio|toast)|mute.*radio|radio.*(hush|mute)")})
	var boss := _source("presentation/flourish_player.gd")
	var preview := _source("ui/class_preview.gd")
	_record("UI-07", "ui_hud_popups_polish", {"compact": Banner.CARD_HEIGHT <= 190.0,
		"boss": not _has(boss, "bg_color.*PAPER") and _has(boss, "dossier|ScreenRegions|brass"),
		"cannon": _has(preview, "remembered_cannon|locked_backdrop|normalize.*backdrop")}, {"height": Banner.CARD_HEIGHT})


func _routes(game) -> void:
	var trade: Object = Trade.new()
	var api := _methods(trade, ["contract_quote", "accept_contract", "settle_contract", "contract_status"])
	var bids := 0
	var relative := false
	if api:
		var run = game.run
		run.add_cogs(500)
		for bid in [40, 90, 160]:
			run.trade_contracts = Trade.empty_contracts(run.stage)
			var before := int(run.cogs)
			var quote: Dictionary = trade.call("contract_quote", run, Trade.SALVAGE_AUCTION, bid)
			if not quote.get("ok", false) or before != run.cogs:
				continue
			var bought: Dictionary = trade.call("accept_contract", run, Trade.SALVAGE_AUCTION, bid)
			trade.call("accept_contract", run, Trade.SALVAGE_AUCTION, bid)
			if bought.get("ok", false) and before - run.cogs == bid:
				bids += 1
		var wins := []
		for end in [90.0, 105.0, 106.0]:
			run.trade_contracts = Trade.empty_contracts(run.stage)
			var signed_contract: Dictionary = trade.call("accept_contract", run, Trade.OVERTIME_CONTRACT, 0, 60.0)
			var settled: Dictionary = trade.call("settle_contract", run, Trade.OVERTIME_CONTRACT, end)
			if signed_contract.get("ok", false) and settled.get("ok", false):
				wins.append(settled.get("won"))
		relative = wins == [true, true, false]
	_record("SYS-07", "contracts_single_debit", {"api": api, "single_debit": bids == 3,
		"relative_deadline": relative}, {"bids": bids})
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
	var merger := _body(_source("world/activities.gd"), "_build_site")
	_record("SYS-09", "activities_differentiated_pay", {"mass": preserved, "distinct": pays.size() == 5,
		"merger": _has(merger, "reward_kind|maker_policy|cogs|merge\\(spec_pay")}, {"policies": pays.size()})
	var enabled := []
	var defaults := Tuning.new()
	for key in ["called_shot", "carry_core"]:
		if defaults.option(key) == "on":
			enabled.append(key)
	var shot := _source("build/called_shot.gd")
	_record("SYS-10", "called_shot_momentum_safe", {"defaults": enabled.size() == 2,
		"no_brake": not _has(shot, "brake"), "no_hijack": not _has(shot,
		r"(velocity|rotation|aim|yaw|pitch)(\.[xyz])?\s*[-+*/]?=|set_velocity|look_at\(|apply_impulse|reset_to\(")}, {"on": enabled})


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
	var uniform := 0
	for i in range(1, posts.size()):
		if is_equal_approx(posts[i].distance_to(posts[i - 1]), 12.0):
			uniform += 1
	return {"posts": posts.size(), "regular": uniform, "meshes": meshes.size(),
		"scales": scales.size(), "turns": turns.size()}


func _world() -> void:
	var groves := {}
	var organic := true
	var varied := true
	for kind in ["slickrock", "sky_island"]:
		var m := _grove(kind)
		groves[kind] = m
		organic = organic and kind in Park.NATURAL_STANDS and m.posts > 2 and m.regular < 2
		varied = varied and m.meshes >= 2 and m.scales >= 2 and m.turns >= 2
	_record("WORLD-01", "world_anchor_groves", {"organic": organic, "variants": varied}, groves)
	var beam := _source("presentation/landmark_beam.gdshader")
	var launch := _source("world/launch.gd")
	var activity := _source("world/activity_view.gd")
	_record("WORLD-02", "world_beacons_and_launch", {
		"additive": "blend_add" in beam and not "depth_draw_opaque" in beam,
		"aerial": not "fog_disabled" in beam or _has(beam, "distance.*fade|fade.*distance"),
		"launch": not "launch_flight_ring" in launch and _has(launch, "chevron|projection|decal"),
		"mast": _has(activity, "mast|plume|flare") and not _has(activity, r"(height|pole|cylinder).*\b[3-9][0-9]\.0")})
	var deck := _source("presentation/highdraft_finishes.gd") + _source("presentation/highdraft_scenery.gd")
	_record("WORLD-03", "world_crown_net_deck", {"net": "net_deck" in deck and _has(deck, "woven|weave|cable"),
		"cutout": _has(deck, "alpha_scissor|cutout|discard"), "supports": _has(deck, "guy|bollard")})
	var ending := _source("ui/ending_sequence.gd")
	_record("WORLD-04", "world_meteor_ending", {"crater": "meteor_crater" in ending,
		"ejecta": _has(ending, "ejecta|boulder"), "rim": _has(ending, "ridge|slag"),
		"overlook": _has(ending, "overlook|camera_height|landmark_view") and "Camera3D" in ending})
	var waking := _source("boss/waking_floors.gd") + _source("presentation/arena_waking_dress.gd")
	var mind := _source("boss/mind.gd") + _source("presentation/arena_mind_dress.gd")
	_record("WORLD-05", "world_waking_mind_arenas", {
		"clearance": _has(waking, "skylight|underside") and _has(waking, "rib|shaft"),
		"four": not _has(waking, r"clampi\(.*phase.*, 1, 3\)") and _has(waking, "phase.*4"),
		"pads": _has(mind, "grat|tread") and _has(mind, "copper|slate"), "horizon": _has(mind, "spire|mesa")})
	var bowl := _source("presentation/arena_bowl_dress.gd")
	var gate := _source("build/reward_gates.gd")
	_record("WORLD-06", "world_bowl_and_gates", {"ramp": _has(bowl, "ramp") and _has(bowl, "rivet|cheek"),
		"marks": _has(bowl, "chevron") and _has(gate, "chevron"), "curtain": _has(gate, "shimmer|curtain")})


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
	await physics_frame
	var drop := original - float(bell.global_position.y)
	var mantle := _source("boss/waking_mantle.gd")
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
	await physics_frame
	var p4 := _extent(clockwork)
	var rider := _source("presentation/brindle_rider.gd")
	_record("ENC-02", "enc_mind_brindle_phase4", {
		"expanded": p1 > 0.0 and p4 > p1 * 1.12 and clockwork.phase_visual_state().phase == 4,
		"finish": "InkOutline" in rider and _has(rider, "weather"),
		"boost": _has(rider, "boost|exhaust") and _has(rider, "phase.*4")},
		{"p1_extent": p1, "p4_extent": p4})
	mind.exit_arena()
	var hero := _source("presentation/hero_assets.gd")
	var glow := {}
	for family in ["meltdown", "brood"]:
		var energy := 0.0
		for section in hero.split("\nfunc "):
			if not family in section:
				continue
			for hit in RegEx.create_from_string(r"FlashGuard.emit\(([0-9.]+)\)").search_all(section):
				energy = maxf(energy, hit.get_string(1).to_float())
		glow[family] = energy
	_record("ENC-03", "enc_wardens_and_enemies", {
		"emissive": glow.meltdown > 0.1 and glow.brood > 0.1,
		"palette": _has(hero, "porcelain|ivory") and _has(hero, "choir") and _has(hero, "brass"),
		"ink": _has(hero, "(?s)ballast_heavy.{0,500}InkOutline|InkOutline.{0,500}ballast_heavy")}, glow)
	var pod := Node3D.new()
	var cluster: MeshInstance3D = Gear.mount_cockpit_rig(pod).gauges
	var top := cluster.position.y + cluster.get_aabb().end.y
	var lit := 0
	for i in cluster.mesh.get_surface_count():
		var mat := cluster.get_active_material(i) as StandardMaterial3D
		if mat != null and mat.emission_enabled and mat.emission_energy_multiplier > 0.1:
			lit += 1
	pod.free()
	_record("ENC-04", "enc_cockpit_clearance", {"below_origin": top < 0.0, "dials": lit > 0},
		{"bezel_top": top, "lit_surfaces": lit})
	var synergy := _body(_source("presentation/vfx.gd"), "_on_synergy")
	var burst := _source("presentation/panel_fx.gd")
	_record("ENC-05", "enc_accretion_and_jackpot", {
		"growth": Accretion.LATTICE_SHELL_PER_CLASS > 0.0 and Accretion.shell_scale(3, true) > Accretion.shell_scale(1, true),
		"visual_only": not _has(_source("build/accretion.gd"), "CollisionShape3D|shape.radius ="),
		"shader": _has(synergy, "ShaderMaterial|shader|ribbon") and _has(synergy, "time|tween|animate"),
		"burst": _has(burst, "jackpot") and _has(burst, "MeshInstance3D|Particles3D|world_burst") and _has(burst, "FlashGuard.(emit|spike)")},
		{"shell_per_class": Accretion.LATTICE_SHELL_PER_CLASS})
