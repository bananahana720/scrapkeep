extends SceneTree
# guards: src/dev/dev_turntable.gd build_catalog _enumerate_ui_screens

const Game := preload("res://src/game.gd")
const DevConsole := preload("res://src/dev/dev_console.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Roster := preload("res://src/combat/roster.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const Screens := preload("res://src/ui/screens.gd")
const BossRules := preload("res://src/boss/boss_rules.gd")
const WakingAttacks := preload("res://src/boss/waking_attacks.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("dev_turntable_test")


func _initialize() -> void:
	_run.call_deferred()


# The catalogue holds each row of the game's own lists once, and nothing else. What was added to the game yesterday is in it
# today, so no number stands here.
func _check_rows(cat: Dictionary, counts: Dictionary) -> void:
	var boss_ids: Array = Worlds.ROWS.map(func(row: Dictionary) -> String: return String(row["boss"]))
	var want := {
		"pilots": ClassDef.all().map(func(def: ClassDef) -> String: return String(def.id)),
		"enemies": Roster.ROWS.keys() + Rogue.ROWS.keys(),
		"affixes": EliteAffixes.ROWS.keys(),
		"actives": ActiveDefs.ROWS.keys(),
	}
	for kind: String in want:
		var ids := _ids(cat, kind)
		var rows_of: Array = want[kind]
		var listed: Array = rows_of.map(func(id: Variant) -> String: return String(id))
		ids.sort()
		listed.sort()
		var _c1: bool = _t.eq("catalog %s are the game's own" % kind, ids, listed)
	var parks: Array = ParkDefs.PARKS.map(func(row: Dictionary) -> String: return String(row["map"]))
	var spaces := _ids(cat, "spaces")
	var _c2: bool = _t.check("catalog spaces hold every park, each world's arena, the camp and the crater",
		parks.all(func(id: String) -> bool: return id in spaces) and "camp" in spaces and "meteor_crater" in spaces
		and spaces.size() == parks.size() + boss_ids.size() + 2, str(spaces))
	for def: Dictionary in ParkDefs.DEFS:
		var rows: Array = cat["wardens"]
		var _c3: bool = _t.check("catalog has the Warden of %s" % def["map"], rows.any(func(row: Dictionary) -> bool:
			return row["family"] == def.get("warden_family", "") and row["variant"] == def.get("warden_variant", "")))
	# The last phase of each boss. One that names no list of its own has three.
	var last := {"brindle": BossRules.PHASE_NAMES.size() + 1, "waking": WakingAttacks.PIT_PHASE, "mind": MindAttacks.phase_cap()}
	for boss: String in boss_ids:
		var phases := _ids(cat, "bosses").filter(func(id: String) -> bool: return id.begins_with(boss + ":"))
		var want_phases: Array = range(1, int(last.get(boss, 3)) + 1).map(func(n: int) -> String: return "%s:p%d" % [boss, n])
		var _c4: bool = _t.eq("catalog has every phase of %s" % boss, phases, want_phases)
	var screens := _ids(cat, "ui_screens")
	var _c5: bool = _t.check("catalog has every screen of the menu", Screens.MENU_STATES.all(func(id: String) -> bool: return id in screens), str(screens))
	for kind: String in counts:
		var ids := _ids(cat, kind)
		var once := {}
		for id: String in ids:
			once[id] = true
		var _c6: bool = _t.check("catalog counts its %s, none of them twice" % kind, int(counts[kind]) == ids.size() and once.size() == ids.size() and not ids.is_empty(), str(ids))


func _ids(cat: Dictionary, kind: String) -> Array:
	var rows: Array = cat[kind]
	return rows.map(func(row: Dictionary) -> String: return String(row["id"]))


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()
	var console := DevConsole.new()
	game.add_child(console)
	console.setup(game)
	var cmds = console.commands

	var cat_res: Dictionary = cmds.run_one_detailed("catalog")
	_t.check("catalog succeeds", bool(cat_res.get("ok", false)), String(cat_res.get("text", "")))
	var cat: Dictionary = cat_res.get("data", {})
	var counts: Dictionary = cat.get("counts", {})
	_check_rows(cat, counts)

	var bad_cat: Dictionary = cmds.run_one_detailed("catalog nonsense")
	_t.check("unknown catalog kind fails", not bool(bad_cat.get("ok", true)), "")

	_t.check("studio fails before enemy exists", not bool(cmds.run_one_detailed("studio on enemy chaser").get("ok", true)), "")

	for p in cat.get("pilots", []):
		var pid := String(p["id"])
		cmds.run_one("ui title")
		var p_res: Dictionary = cmds.run_one_detailed("pilot %s" % pid)
		_t.check("pilot %s launches cleanly" % pid, bool(p_res.get("ok", false)), String(p_res.get("text", "")))
		_t.eq("player class_def switches to %s" % pid, String(game.player.class_def.id) if game.player.class_def != null else "", pid)
		var st_p: Dictionary = cmds.run_one_detailed("studio on player")
		_t.check("studio on player %s succeeds" % pid, bool(st_p.get("ok", false)), String(st_p.get("text", "")))
		_t.eq("studio reports active pilot %s" % pid, String(st_p.get("data", {}).get("pilot", "")), pid)
		cmds.run_one("studio off")

	game.ctx.calm = true
	for i in 4:
		await physics_frame

	cmds.run_one("clear hard")
	await process_frame
	var sp_biome: Dictionary = cmds.run_one_detailed("spawn chaser 1 slag_wake")
	_t.check("spawn accepts biome affix slag_wake", bool(sp_biome.get("ok", false)), String(sp_biome.get("text", "")))
	var enemies: Array = console.fight.living()
	_t.check("biome affix stamped on spawned enemy", enemies.any(func(e): return String(e.get_meta("elite_affix", "")) == "slag_wake"), "")

	var sp_bad: Dictionary = cmds.run_one_detailed("spawn chaser 1 fake_affix")
	_t.check("spawn rejects invalid affix", not bool(sp_bad.get("ok", true)), "")

	var st_on: Dictionary = cmds.run_one_detailed("studio on enemy chaser")
	_t.check("studio on enemy succeeds", bool(st_on.get("ok", false)), String(st_on.get("text", "")))
	var st_data: Dictionary = st_on.get("data", {})
	_t.check("studio reports positive distance", float(st_data.get("distance", 0.0)) > 0.0, "")
	var st_sub_off: Dictionary = cmds.run_one_detailed("studio subject off")
	_t.check("studio subject off succeeds", bool(st_sub_off.get("ok", false)), String(st_sub_off.get("text", "")))
	_t.check("studio subject off hides enemy", not enemies[0].visible, "")
	var st_sub_on: Dictionary = cmds.run_one_detailed("studio subject on")
	_t.check("studio subject on succeeds", bool(st_sub_on.get("ok", false)), String(st_sub_on.get("text", "")))
	_t.check("studio subject on restores enemy", enemies[0].visible, "")
	var st_yaw: Dictionary = cmds.run_one_detailed("studio yaw 90")
	_t.check("studio yaw succeeds", bool(st_yaw.get("ok", false)), "")
	cmds.run_one("studio off")
	var st_state: Dictionary = cmds.run_one_detailed("studio state").get("data", {})
	_t.check("studio off clears active flag", not bool(st_state.get("active", true)), "")

	var act_res: Dictionary = cmds.run_one_detailed("studio on active scrap_rocket")
	_t.check("studio on active prop succeeds", bool(act_res.get("ok", false)), String(act_res.get("text", "")))
	cmds.run_one("studio off")

	var v_res: Dictionary = cmds.run_one_detailed("vantage spawn 0 -28 60 55")
	_t.check("vantage spawn succeeds", bool(v_res.get("ok", false)), String(v_res.get("text", "")))
	var be_res: Dictionary = cmds.run_one_detailed("vantage ball_eye 58")
	_t.check("vantage ball_eye succeeds", bool(be_res.get("ok", false)), String(be_res.get("text", "")))
	cmds.run_one("vantage off")

	var crater_on: Dictionary = cmds.run_one_detailed("crater on")
	_t.check("crater on mounts VictoryLap", bool(crater_on.get("ok", false)), String(crater_on.get("text", "")))
	_t.check("crater builds central vent", bool(crater_on.get("data", {}).get("has_vent", false)), str(crater_on.get("data", {})))
	var lap_node := game.get_node_or_null("VictoryLap")
	_t.check("VictoryLap node mounted on game", lap_node != null, "")
	if lap_node != null:
		_t.check("VictoryLap has static collider", not lap_node.find_children("Collider", "StaticBody3D", true, false).is_empty(), "")
	var eye_res: Dictionary = cmds.run_one_detailed("vantage crater_eye 58")
	_t.check("vantage crater_eye succeeds", bool(eye_res.get("ok", false)), String(eye_res.get("text", "")))
	cmds.run_one("vantage off")
	cmds.run_one("crater off")
	await process_frame
	_t.check("crater off removes VictoryLap cleanly", game.get_node_or_null("VictoryLap") == null, "")

	var ui_rows: Array = cat.get("ui_screens", [])
	var ui_ids: Array = ui_rows.map(func(r): return String(r["id"]))
	_t.check("ui catalog includes companion", ui_ids.has("companion"), str(ui_ids))
	_t.check("ui catalog includes scrapbook", ui_ids.has("scrapbook"), str(ui_ids))
	_t.check("ui catalog excludes bare hud and field_notes", not ui_ids.has("hud") and not ui_ids.has("field_notes"), str(ui_ids))
	for row in ui_rows:
		var sid := String(row["id"])
		var ui_res: Dictionary = cmds.run_one_detailed("ui %s" % sid)
		_t.check("ui %s opens cleanly" % sid, bool(ui_res.get("ok", false)), String(ui_res.get("text", "")))
		if sid == "companion":
			var ws_c = game.get_node_or_null("Workshop")
			_t.check("ui companion opens visible CompanionPanel", ws_c != null and ws_c.companion_panel.is_open() and ws_c.companion_panel.visible, "")
		elif sid == "scrapbook":
			var book = game.screens.walk_page()
			_t.check("ui scrapbook opens visible CampScrapbook", book != null and book.name == "CampScrapbook" and book.visible, "")
		elif sid == "summary":
			_t.check("ui summary ends run into SUMMARY", game.run.over and game.flow.state == game.flow.SUMMARY, "")
	cmds.run_one("ui off")
	var pause_menu = game.get_node_or_null("PauseMenu")
	_t.check("ui off closes pause menu", pause_menu == null or not pause_menu.is_open(), "")
	_t.check("ui off closes scrapbook walk page", game.screens.walk_page() == null, "")
	var ws = game.get_node_or_null("Workshop")
	_t.check("ui off closes workshop pick and companion", ws == null or (not ws.pick.is_open() and not ws.companion_panel.is_open()), "")
	_t.check("ui off closes ending sequence", not game.screens.ending_open(), "")

	var ui_bad: Dictionary = cmds.run_one_detailed("ui does_not_exist")
	_t.check("ui unknown rejects", not bool(ui_bad.get("ok", true)), "")

	var _run_on: Variant = cmds.run_one("run 1")
	await process_frame
	for id: String in _ids(cat, "enemies"):
		var _cleared: Variant = cmds.run_one("clear hard")
		await process_frame
		var shown: Dictionary = cmds.run_one_detailed("spawn %s 1" % id)
		var standing: Array = console.fight.living()
		var _shown: bool = _t.check("the machine %s can be shown" % id, bool(shown.get("ok", false)) and not standing.is_empty(), String(shown.get("text", "")))

	game.queue_free()
	await process_frame
	quit(_t.verdict())
