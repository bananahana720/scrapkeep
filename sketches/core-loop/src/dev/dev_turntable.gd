extends Node

const ClassDef := preload("res://src/core/class_def.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Roster := preload("res://src/combat/roster.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const ActiveFx := preload("res://src/combat/actives/active_fx.gd")
const ActiveRack := preload("res://src/combat/actives/active_rack.gd")
const BossRules := preload("res://src/boss/boss_rules.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const WakingAttacks := preload("res://src/boss/waking_attacks.gd")
const Arena := preload("res://src/boss/arena.gd")
const CampHub := preload("res://src/world/camp_hub.gd")
const VictoryLap := preload("res://src/world/victory_lap.gd")
const Screens := preload("res://src/ui/screens.gd")
const CampScrapbook := preload("res://src/ui/camp_scrapbook.gd")
const Companion := preload("res://src/core/companion.gd")
const ScrapbookStore := preload("res://src/core/scrapbook_store.gd")
const ItemGen := preload("res://src/build/item_gen.gd")

const STUDIO_BG_SRGB := Color(0.50, 0.50, 0.50)
const STUDIO_FLOOR_SRGB := Color(0.41, 0.41, 0.41)
const STUDIO_HIDE_NAMES := ["Badge", "WardenRing", "Trail", "SpeedLines", "Indicator", "VelocityTrail", "BallTrail", "SynergyRing"]
const CRATER_MOUNT_POS := Vector3(0.0, 2000.0, 0.0)
const CRATER_LOOK_OFFSET := Vector3(0.0, -18.0, 0.0)
const CRATER_EYE_OFFSET := Vector3(0.0, 6.0, -14.0)
const STUDIO_PITCH_DEG := -18.0
const STUDIO_FOV := 36.0
const STUDIO_MIN_FOV := 14.0
const STUDIO_MIN_DIST := 5.2
const STUDIO_LENS_CLEARANCE := 4.6
const STUDIO_PAD := 0.90
const STUDIO_ACTOR_MESH_MAX_EXTENT := 12.0
const STUDIO_ENEMY_MESH_MAX_EXTENT := 48.0
const STUDIO_BOSS_MESH_MAX_EXTENT := 140.0

const BOSS_ARENA_ROWS := {
	"brindle": {"map": "park_slag_bowl", "radius": Arena.FLOOR_R, "phase_labels": ["Requisition", "Furnace", "Scuttle", "Chase"]},
	"waking": {"map": "waking_arena", "radius": 36.0, "phase_labels": ["Spoil", "Seam", "Bedrock", "Pit"]},
	"mind": {"map": "mind_arena", "radius": 36.0, "phase_labels": ["Lane", "Split Lane", "Rush", "Plate"]},
}

const EXCLUDED_UI_PAGES := ["meta_page", "comic_page"]
const EXTRA_UI_SCREENS := [
	{"id": "settings", "source": "res://src/ui/settings_pages.gd"},
	{"id": "camp_menu", "source": "res://src/ui/camp_menu.gd"},
	{"id": "scrapbook", "source": "res://src/ui/camp_scrapbook.gd"},
	{"id": "companion", "source": "res://src/ui/companion_panel.gd"},
	{"id": "pause", "source": "res://src/ui/pause_menu.gd"},
	{"id": "start_pick", "source": "res://src/ui/start_pick_card.gd"},
	{"id": "tree_pick", "source": "res://src/ui/tree_pick.gd"},
	{"id": "shop_counter", "source": "res://src/ui/shop_counter.gd"},
	{"id": "ending", "source": "res://src/ui/ending_sequence.gd"},
]

const PAGE_TO_SCREEN_ID := {
	"achievements_page": "achievements",
	"customize_page": "customize",
	"help_page": "help",
	"jukebox_page": "jukebox",
	"logbook_page": "logbook",
	"radio_page": "radio",
	"work_orders_page": "work_orders",
}

const SCREEN_NOTES := "21 UI screens: 5 Screens.MENU_STATES (title, class_select, dead, victory, summary) + 7 live *_page.gd (achievements, customize, help, jukebox, logbook, radio, work_orders; excl. unmounted meta_page and embedded comic_page) + 9 runtime modals/camp stations (settings, camp_menu, scrapbook, companion, pause, start_pick, tree_pick, shop_counter, ending)"

var game
var console
var _studio_active := false
var _vantage_active := false
var _cam: Camera3D
var _prev_cam: Camera3D
var _studio_env: Environment
var _studio_rig: Node3D
var _studio_floor: MeshInstance3D
var _studio_prop: Node3D
var _crater_node: Node3D
var _crater_saved_player := {}
var _scrapbook_page: Control
var _studio_keeps: Array[Node] = []
var _studio_subject_hidden: Array = []
var _hidden_nodes: Array = []
var _hidden_lights: Array = []
var _hidden_layers: Array = []
var _hidden_hud := false
var _studio_center := Vector3.ZERO
var _studio_dist := 8.0
var _studio_pitch := STUDIO_PITCH_DEG
var _studio_fov := STUDIO_FOV
var _studio_aabb_size := Vector3.ONE
var _studio_target_label := ""


func setup(game_ref, console_ref) -> void:
	game = game_ref
	console = console_ref
	name = "DevTurntable"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cam = Camera3D.new()
	_cam.name = "TurntableCamera"
	_cam.far = 3000.0
	add_child(_cam)
	_build_studio_rig()


func _exit_tree() -> void:
	studio_off()
	vantage_off()
	crater_off()
	if is_instance_valid(_scrapbook_page):
		if _scrapbook_page.get_parent() != null:
			_scrapbook_page.get_parent().remove_child(_scrapbook_page)
		_scrapbook_page.queue_free()
		_scrapbook_page = null


func register(commands) -> void:
	commands.add("catalog", "[kind]", "dump JSON catalog of enumerable dailies subjects from game data", _cmd_catalog)
	commands.add("studio", "<on [target] [arg]|yaw <deg>|pitch <deg>|dist <m>|subject <on|off>|off|state>", "stage an actor in a neutral mid-grey studio turntable rig", _cmd_studio)
	commands.add("vantage", "<target [yaw] [pitch] [dist] [fov]|at <cx> <cy> <cz> <yaw> <pitch> <dist> [fov]|off>", "place a fixed world-space vantage camera under default lighting", _cmd_vantage)
	commands.add("active", "<rack|fire|drop|clear> [id]", "equip, trigger, drop, or clear an active slot module", _cmd_active)
	commands.add("crater", "<on|off>", "mount or remove the VictoryLap Meteor Crater space for vantage stills", _cmd_crater)
	commands.add("ui", "<screen_id|list|off>", "open a UI or meta screen cleanly for screenshot capture", _cmd_ui)


func _build_studio_rig() -> void:
	_studio_env = Environment.new()
	_studio_env.background_mode = Environment.BG_COLOR
	_studio_env.background_color = STUDIO_BG_SRGB
	_studio_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_studio_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_studio_env.ambient_light_color = Color.WHITE
	_studio_env.ambient_light_energy = 0.24
	_studio_env.fog_enabled = false
	_studio_env.volumetric_fog_enabled = false
	_studio_env.ssao_enabled = false
	_studio_env.glow_enabled = false
	_studio_env.adjustment_enabled = false

	_studio_rig = Node3D.new()
	_studio_rig.name = "StudioRig"
	_studio_rig.visible = false
	add_child(_studio_rig)

	var key := DirectionalLight3D.new()
	key.name = "StudioKey"
	key.light_color = Color(1.0, 0.98, 0.95)
	key.light_energy = 1.25
	key.rotation_degrees = Vector3(-38.0, 35.0, 0.0)
	key.shadow_enabled = true
	_studio_rig.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.name = "StudioFill"
	fill.light_color = Color(0.92, 0.96, 1.0)
	fill.light_energy = 0.55
	fill.rotation_degrees = Vector3(-18.0, -135.0, 0.0)
	fill.shadow_enabled = false
	_studio_rig.add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.name = "StudioRim"
	rim.light_color = Color(1.0, 1.0, 1.0)
	rim.light_energy = 0.35
	rim.rotation_degrees = Vector3(15.0, 180.0, 0.0)
	rim.shadow_enabled = false
	_studio_rig.add_child(rim)

	_studio_floor = MeshInstance3D.new()
	_studio_floor.name = "StudioFloor"
	var disc := CylinderMesh.new()
	disc.top_radius = 12.0
	disc.bottom_radius = 12.0
	disc.height = 0.04
	disc.radial_segments = 64
	_studio_floor.mesh = disc
	var floor_mat := StandardMaterial3D.new()
	floor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	floor_mat.albedo_color = STUDIO_FLOOR_SRGB
	floor_mat.roughness = 1.0
	floor_mat.metallic = 0.0
	_studio_floor.material_override = floor_mat
	_studio_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_studio_rig.add_child(_studio_floor)


func build_catalog() -> Dictionary:
	var spaces: Array = []
	for i in ParkDefs.PARKS.size():
		var row: Dictionary = ParkDefs.PARKS[i]
		spaces.append({
			"id": String(row["map"]),
			"space_type": "park",
			"stage": i + 1,
			"world": ParkDefs.world_of(i + 1),
			"radius": 90.0,
		})
	for wrow in Worlds.ROWS:
		var world_id := int(wrow["id"])
		var boss_id := String(wrow["boss"])
		var arena_row: Dictionary = BOSS_ARENA_ROWS.get(boss_id, {})
		if arena_row.is_empty():
			continue
		spaces.append({
			"id": String(arena_row["map"]),
			"space_type": "arena",
			"boss": boss_id,
			"stage": ParkDefs.first_of(world_id),
			"world": world_id,
			"radius": float(arena_row["radius"]),
		})
	spaces.append({"id": "camp", "space_type": "camp", "stage": 0, "world": 0, "radius": 42.0})
	spaces.append({"id": "meteor_crater", "space_type": "crater", "stage": 0, "world": 0, "radius": 180.0})

	var pilots: Array = []
	var classes := ClassDef.all()
	for i in classes.size():
		var def = classes[i]
		pilots.append({
			"id": String(def.id),
			"name": String(def.display_name),
			"index": i + 1,
		})

	var enemies: Array = []
	for kind in Roster.ROWS:
		var row: Dictionary = Roster.ROWS[kind]
		enemies.append({
			"id": String(kind),
			"name": Roster.name_of(String(kind)),
			"source": "roster",
			"world": int(row.get("world", 0)),
		})
	for kind in Rogue.ROWS:
		var row: Dictionary = Rogue.ROWS[kind]
		enemies.append({
			"id": String(kind),
			"name": String(row.get("name", kind)),
			"source": "rogue",
			"world": int(row.get("world", 0)),
		})

	var affixes: Array = []
	for id in EliteAffixes.ROWS:
		var row: Dictionary = EliteAffixes.ROWS[id]
		affixes.append({
			"id": String(id),
			"name": String(row.get("name", id)),
			"biome": int(row.get("biome", 1)),
		})

	var wardens: Array = []
	var seen_wardens := {}
	for def in ParkDefs.DEFS:
		var family := String(def.get("warden_family", ""))
		var variant := String(def.get("warden_variant", ""))
		var wid := family if variant.is_empty() else "%s:%s" % [family, variant]
		if seen_wardens.has(wid):
			continue
		seen_wardens[wid] = true
		wardens.append({
			"id": wid,
			"family": family,
			"variant": variant,
			"stage": int(def.get("stage", 1)),
			"name": Roster.warden_name(family, variant),
		})

	var bosses: Array = []
	for wrow in Worlds.ROWS:
		var world_id := int(wrow["id"])
		var boss_id := String(wrow["boss"])
		var meta: Dictionary = Worlds.BOSSES.get(boss_id, {})
		var arena_row: Dictionary = BOSS_ARENA_ROWS.get(boss_id, {})
		var count := _boss_phase_count(boss_id)
		var labels: Array = arena_row.get("phase_labels", [])
		for phase in range(1, count + 1):
			var label := String(labels[phase - 1]) if phase - 1 < labels.size() else "Phase %d" % phase
			bosses.append({
				"id": "%s:p%d" % [boss_id, phase],
				"boss": boss_id,
				"name": String(meta.get("name", boss_id)),
				"stage": ParkDefs.first_of(world_id),
				"world": world_id,
				"phase": phase,
				"phase_label": label,
			})

	var actives: Array = []
	for id in ActiveDefs.ROWS:
		var row: Dictionary = ActiveDefs.ROWS[id]
		var kind_script = row.get("kind")
		var has_model: bool = kind_script != null and kind_script.has_method("instantiate_model")
		actives.append({
			"id": String(id),
			"name": String(row.get("name", id)),
			"rarity": String(row.get("rarity", "rare")),
			"has_model": has_model,
		})

	var ui_screens: Array = _enumerate_ui_screens()

	return {
		"spaces": spaces,
		"pilots": pilots,
		"enemies": enemies,
		"affixes": affixes,
		"wardens": wardens,
		"bosses": bosses,
		"actives": actives,
		"ui_screens": ui_screens,
		"ui_screen_rule": SCREEN_NOTES,
		"counts": {
			"spaces": spaces.size(),
			"pilots": pilots.size(),
			"enemies": enemies.size(),
			"affixes": affixes.size(),
			"wardens": wardens.size(),
			"bosses": bosses.size(),
			"actives": actives.size(),
			"ui_screens": ui_screens.size(),
		},
	}


func _boss_phase_count(boss_id: String) -> int:
	match boss_id:
		"brindle":
			return BossRules.PHASE_NAMES.size() + 1
		"waking":
			return WakingAttacks.PIT_PHASE
		"mind":
			return MindAttacks.phase_cap()
	return 3


func _enumerate_ui_screens() -> Array:
	var out: Array = []
	var seen := {}
	for state_id in Screens.MENU_STATES:
		var id := String(state_id)
		seen[id] = true
		out.append({"id": id, "source": "res://src/ui/screens.gd", "group": "menu_state"})
	var ui_dir := DirAccess.open("res://src/ui")
	if ui_dir != null:
		var files := Array(ui_dir.get_files()).filter(func(f): return String(f).ends_with("_page.gd"))
		files.sort()
		for file_name in files:
			var base := String(file_name).trim_suffix(".gd")
			if base in EXCLUDED_UI_PAGES:
				continue
			var id := String(PAGE_TO_SCREEN_ID.get(base, base.trim_suffix("_page")))
			if seen.has(id):
				continue
			seen[id] = true
			out.append({"id": id, "source": "res://src/ui/" + String(file_name), "group": "page"})
	for row in EXTRA_UI_SCREENS:
		var id := String(row["id"])
		if seen.has(id):
			continue
		seen[id] = true
		out.append({"id": id, "source": String(row["source"]), "group": "overlay"})
	return out


func _cmd_catalog(args: Array[String]):
	var cat := build_catalog()
	if args.is_empty():
		return {"ok": true, "text": "catalog: %s" % JSON.stringify(cat["counts"]), "data": cat}
	var want := args[0].to_lower()
	if not cat.has(want):
		return "!unknown catalog kind '%s' (%s)" % [want, ", ".join(cat.keys())]
	return {"ok": true, "text": "%s: %d" % [want, cat[want].size() if cat[want] is Array else 1], "data": cat[want]}


func _cmd_studio(args: Array[String]):
	if args.is_empty():
		return "!studio <on [player|enemy|boss|active <id>]|yaw <deg>|pitch <deg>|dist <m>|off|state>"
	var sub := args[0].to_lower()
	match sub:
		"off":
			studio_off()
			return {"ok": true, "text": "studio off", "data": {"active": false}}
		"state":
			return {"ok": true, "text": "studio %s (%s)" % ["on" if _studio_active else "off", _studio_target_label], "data": _studio_state()}
		"yaw":
			if not _studio_active:
				return "!studio is not active"
			if args.size() < 2 or not args[1].is_valid_float():
				return "!studio yaw <deg>"
			_place_orbit_cam(_studio_center, args[1].to_float(), _studio_pitch, _studio_dist, _studio_fov)
			return {"ok": true, "text": "studio yaw %.1f" % args[1].to_float(), "data": _studio_state()}
		"pitch":
			if not _studio_active:
				return "!studio is not active"
			if args.size() < 2 or not args[1].is_valid_float():
				return "!studio pitch <deg>"
			_studio_pitch = clampf(args[1].to_float(), -88.0, 45.0)
			return {"ok": true, "text": "studio pitch %.1f" % _studio_pitch, "data": _studio_state()}
		"dist":
			if not _studio_active:
				return "!studio is not active"
			if args.size() < 2 or not args[1].is_valid_float():
				return "!studio dist <m>"
			_studio_dist = clampf(args[1].to_float(), 1.5, 250.0)
			return {"ok": true, "text": "studio dist %.2f" % _studio_dist, "data": _studio_state()}
		"subject":
			if not _studio_active:
				return "!studio is not active"
			if args.size() < 2 or not (args[1].to_lower() in ["on", "off"]):
				return "!studio subject <on|off>"
			var show := args[1].to_lower() == "on"
			_set_studio_subject_visible(show)
			return {"ok": true, "text": "studio subject %s" % ("on" if show else "off"), "data": {"subject_visible": show}}
		"on":
			var target_kind := args[1].to_lower() if args.size() >= 2 else "player"
			var extra := args[2] if args.size() >= 3 else ""
			return _studio_on(target_kind, extra)
	return "!studio <on [target] [arg]|yaw <deg>|pitch <deg>|dist <m>|subject <on|off>|off|state>"


func _studio_state() -> Dictionary:
	var pilot_id := ""
	if is_instance_valid(game) and game.player != null and game.player.class_def != null:
		pilot_id = String(game.player.class_def.id)
	return {
		"active": _studio_active,
		"target": _studio_target_label,
		"pilot": pilot_id,
		"center": [_studio_center.x, _studio_center.y, _studio_center.z],
		"aabb_size": [_studio_aabb_size.x, _studio_aabb_size.y, _studio_aabb_size.z],
		"distance": _studio_dist,
		"pitch": _studio_pitch,
		"fov": _studio_fov,
		"height": _studio_center.y + sin(deg_to_rad(-_studio_pitch)) * _studio_dist,
	}


func _studio_on(target_kind: String, extra: String) -> Dictionary:
	studio_off()
	vantage_off()
	var keeps: Array[Node] = []
	var label := target_kind
	match target_kind:
		"player":
			if game.player == null:
				return {"ok": false, "text": "!no player mounted", "data": {}}
			if game.presentation != null and game.presentation.get("hero_assets") != null and game.presentation.hero_assets.has_method("sync_players"):
				game.presentation.hero_assets.sync_players()
			keeps.append(game.player)
			if game.player.class_def != null:
				label = "player:%s" % String(game.player.class_def.id)
		"enemy":
			var enemy := _find_target_enemy(extra)
			if enemy == null:
				return {"ok": false, "text": "!no living enemy matching '%s'" % extra, "data": {}}
			keeps.append(enemy)
			label = "enemy:%s" % String(enemy.kind if "kind" in enemy else enemy.name)
		"boss":
			var boss_nodes := _find_boss_nodes()
			if boss_nodes.is_empty():
				return {"ok": false, "text": "!no active boss mounted", "data": {}}
			keeps.append_array(boss_nodes)
			label = "boss"
		"active":
			var prop := _build_active_studio_prop(extra)
			if prop == null:
				return {"ok": false, "text": "!unknown active '%s'" % extra, "data": {}}
			_studio_prop = prop
			var anchor: Vector3 = game.player.shown_position() + Vector3.UP * 80.0 if game.player != null else Vector3(0.0, 80.0, 0.0)
			_studio_rig.add_child(_studio_prop)
			_studio_prop.global_position = anchor
			keeps.append(_studio_prop)
			label = "active:%s" % extra
		_:
			return {"ok": false, "text": "!unknown studio target '%s'" % target_kind, "data": {}}

	_studio_keeps = keeps.duplicate()
	_studio_subject_hidden.clear()
	_isolate_nodes(keeps)
	for k in keeps:
		if not is_instance_valid(k):
			continue
		for skip_name in STUDIO_HIDE_NAMES:
			for sub in k.find_children(skip_name, "Node3D", true, false):
				if (sub as Node3D).visible:
					_hidden_nodes.append([sub, true])
					(sub as Node3D).visible = false
	var max_extent := STUDIO_BOSS_MESH_MAX_EXTENT if target_kind == "boss" else (STUDIO_ENEMY_MESH_MAX_EXTENT if target_kind == "enemy" else STUDIO_ACTOR_MESH_MAX_EXTENT)
	var aabb := _merged_aabb(keeps, max_extent)
	var has_bounds := aabb.size.length() > 0.001
	if not has_bounds:
		var origin: Vector3 = (keeps[0] as Node3D).global_position if keeps[0] is Node3D else Vector3.ZERO
		aabb = AABB(origin - Vector3.ONE, Vector3.ONE * 2.0)
	_studio_aabb_size = aabb.size
	_studio_center = aabb.get_center()
	var radius := maxf(aabb.size.length() * 0.5, 0.50)
	_studio_pitch = STUDIO_PITCH_DEG
	var ideal_dist := (radius * STUDIO_PAD) / sin(deg_to_rad(STUDIO_FOV * 0.5))
	_studio_dist = maxf(STUDIO_MIN_DIST, maxf(STUDIO_LENS_CLEARANCE + radius, ideal_dist))
	_studio_fov = clampf(rad_to_deg(2.0 * asin(clampf((radius * STUDIO_PAD) / _studio_dist, 0.05, 0.95))), STUDIO_MIN_FOV, STUDIO_FOV)

	_studio_rig.visible = true
	var floor_r := clampf(radius * 2.0, 2.5, 40.0)
	var cyl := _studio_floor.mesh as CylinderMesh
	cyl.top_radius = floor_r
	cyl.bottom_radius = floor_r
	_studio_floor.global_position = Vector3(_studio_center.x, aabb.position.y - 0.025, _studio_center.z)

	_prev_cam = get_viewport().get_camera_3d()
	_cam.environment = _studio_env
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.current = true
	var hud = game.get("hud")
	if hud != null and hud.visible:
		_hidden_hud = true
		hud.visible = false
	_suppress_overlays()
	_studio_active = true
	_studio_target_label = label
	_place_orbit_cam(_studio_center, 0.0, _studio_pitch, _studio_dist, _studio_fov)
	return {"ok": true, "text": "studio on %s (dist=%.1f)" % [label, _studio_dist], "data": _studio_state()}


func _set_studio_subject_visible(show: bool) -> void:
	if not show:
		if not _studio_subject_hidden.is_empty():
			return
		for k in _studio_keeps:
			if is_instance_valid(k) and k is Node3D and (k as Node3D).visible:
				_studio_subject_hidden.append([k, true])
				(k as Node3D).visible = false
		return
	for pair in _studio_subject_hidden:
		var node = pair[0]
		if is_instance_valid(node):
			node.visible = bool(pair[1])
	_studio_subject_hidden.clear()


func studio_off() -> void:
	_set_studio_subject_visible(true)
	_studio_keeps.clear()
	if is_instance_valid(_studio_prop):
		_studio_prop.queue_free()
	_studio_prop = null
	if _studio_rig != null:
		_studio_rig.visible = false
	for pair in _hidden_nodes:
		var node = pair[0]
		if is_instance_valid(node):
			node.visible = bool(pair[1])
	_hidden_nodes.clear()
	for pair in _hidden_lights:
		var light = pair[0]
		if is_instance_valid(light):
			light.visible = bool(pair[1])
	_hidden_lights.clear()
	if _hidden_hud and is_instance_valid(game) and game.get("hud") != null:
		game.hud.visible = true
	_hidden_hud = false
	_restore_layers()
	if _studio_active:
		_studio_active = false
		_studio_target_label = ""
		_restore_camera()


func _isolate_nodes(keeps: Array[Node]) -> void:
	_hidden_nodes.clear()
	_hidden_lights.clear()
	var keep_set := {}
	var ancestor_set := {}
	for k in keeps:
		if not is_instance_valid(k):
			continue
		keep_set[k.get_instance_id()] = true
		var cur := k.get_parent()
		while cur != null:
			ancestor_set[cur.get_instance_id()] = true
			if cur == get_tree().root:
				break
			cur = cur.get_parent()
	_hide_siblings_walk(get_tree().root, keep_set, ancestor_set)


func _hide_siblings_walk(node: Node, keep_set: Dictionary, ancestor_set: Dictionary) -> void:
	var iid := node.get_instance_id()
	if iid == get_instance_id() or iid == console.get_instance_id():
		return
	if keep_set.has(iid):
		return
	if ancestor_set.has(iid):
		for child in node.get_children():
			_hide_siblings_walk(child, keep_set, ancestor_set)
		return
	if node is Node3D:
		if (node as Node3D).visible:
			_hidden_nodes.append([node, true])
			(node as Node3D).visible = false
		return
	if node is Light3D:
		if (node as Light3D).visible:
			_hidden_lights.append([node, true])
			(node as Light3D).visible = false
		return
	for child in node.get_children():
		_hide_siblings_walk(child, keep_set, ancestor_set)


func _merged_aabb(roots: Array[Node], max_mesh_extent := STUDIO_BOSS_MESH_MAX_EXTENT) -> AABB:
	var found := false
	var acc := AABB()
	for r in roots:
		if not is_instance_valid(r):
			continue
		var list: Array = []
		if r is MeshInstance3D:
			list.append(r)
		list.append_array(r.find_children("*", "MeshInstance3D", true, false))
		for n in list:
			var mi := n as MeshInstance3D
			if mi == null or not mi.is_visible_in_tree() or mi.mesh == null:
				continue
			if mi.mesh is ImmediateMesh:
				continue
			if _under_studio_hidden(mi, r):
				continue
			var local := mi.get_aabb()
			if not local.size.is_finite() or local.size.length() < 0.001:
				continue
			var world_box := mi.global_transform * local
			if not world_box.size.is_finite() or world_box.size.length() > max_mesh_extent:
				continue
			if not found:
				acc = world_box
				found = true
			else:
				acc = acc.merge(world_box)
	return acc if found else AABB()


func _under_studio_hidden(node: Node, stop_at: Node) -> bool:
	var cur := node
	while cur != null and cur != stop_at:
		if String(cur.name) in STUDIO_HIDE_NAMES:
			return true
		cur = cur.get_parent()
	return false


func _find_target_enemy(want_kind: String) -> Node3D:
	var found: Node3D = null
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or e.is_queued_for_deletion() or not (e is Node3D):
			continue
		if want_kind.is_empty():
			found = e
			continue
		var ekind := String(e.kind if "kind" in e else e.name)
		if ekind == want_kind:
			found = e
	return found


func _find_boss_nodes() -> Array[Node]:
	var out: Array[Node] = []
	var b = game.ctx.boss if game.ctx != null and "boss" in game.ctx else null
	if b == null or not is_instance_valid(b):
		return out
	var ship = b.get("ship")
	var scooter = b.get("scooter")
	var state_text := String(b.state_name()) if b.has_method("state_name") else ""
	if state_text == "eject" or (is_instance_valid(scooter) and scooter is Node3D and scooter.is_visible_in_tree()):
		out.append(scooter)
	elif is_instance_valid(ship) and ship is Node3D:
		out.append(ship)
	var warden = b.get("warden")
	if is_instance_valid(warden) and warden is Node3D:
		out.append(warden)
	for dress_name in ["WakingDress", "MindDress"]:
		var dress: Node = b.get_node_or_null(dress_name)
		if is_instance_valid(dress) and dress is Node3D:
			out.append(dress)
	var hands = b.get("hands")
	if hands is Array:
		for h in hands:
			if is_instance_valid(h) and h is Node3D:
				out.append(h)
	return out


func _build_active_studio_prop(id: String) -> Node3D:
	var row := ActiveDefs.row(id)
	if row.is_empty():
		return null
	var root := Node3D.new()
	root.name = "ActiveStudio_%s" % id
	var kind_script = row.get("kind")
	var model: Node3D = null
	if kind_script != null and kind_script.has_method("instantiate_model"):
		model = kind_script.instantiate_model()
	elif kind_script != null and kind_script.has_method("build_buoy_mesh"):
		var mi := MeshInstance3D.new()
		mi.mesh = kind_script.build_buoy_mesh()
		var tint: Color = ItemGen.RARITY.get(ItemGen.resolve_rarity(String(row.get("rarity", "rare"))), ItemGen.RARITY["rare"])["color"]
		mi.material_override = ActiveFx.hardware_material(tint, 0.45, false)
		model = mi
	else:
		var pod := MeshInstance3D.new()
		pod.mesh = ActiveRack.build_drop_pod_mesh()
		var tint: Color = ItemGen.RARITY.get(ItemGen.resolve_rarity(String(row.get("rarity", "rare"))), ItemGen.RARITY["rare"])["color"]
		pod.material_override = ActiveFx.hardware_material(tint, 0.45, id in ["glass_lance", "lift_pulse"])
		model = pod
	if model != null:
		root.add_child(model)
	return root


func _cmd_vantage(args: Array[String]):
	if args.is_empty():
		return "!vantage <target [yaw] [pitch] [dist] [fov]|at <cx> <cy> <cz> <yaw> <pitch> <dist> [fov]|off>"
	var sub := args[0].to_lower()
	if sub == "off":
		vantage_off()
		return {"ok": true, "text": "vantage off", "data": {"active": false}}
	if sub == "crater_eye":
		if not is_instance_valid(_crater_node):
			return "!crater is not mounted"
		var fov := args[1].to_float() if args.size() >= 2 and args[1].is_valid_float() else 58.0
		var entry: Vector3 = _crater_node.entry_point()
		var look_at: Vector3 = _crater_node.centre() + CRATER_LOOK_OFFSET
		_engage_vantage_look(entry + CRATER_EYE_OFFSET, look_at, fov)
		return {"ok": true, "text": "vantage crater_eye fov=%.0f" % fov,
			"data": {"target": "crater_eye", "entry": [entry.x, entry.y, entry.z], "look_at": [look_at.x, look_at.y, look_at.z], "fov": fov}}
	if sub == "ball_eye":
		if game.player == null:
			return "!no player mounted"
		var fov := args[1].to_float() if args.size() >= 2 and args[1].is_valid_float() else 58.0
		var at: Vector3 = game.player.shown_position() + Vector3.UP * 0.9
		var heading := Vector3.FORWARD
		if game.ctx != null and game.ctx.terrain != null and game.ctx.run != null:
			var h: Vector3 = game.ctx.terrain.entry_heading(game.ctx.run.stage)
			h.y = 0.0
			if h.length() > 0.01:
				heading = h.normalized()
			else:
				var lp: Vector3 = game.ctx.terrain.landmark_point(game.ctx.run.stage)
				if lp.is_finite():
					var to_lp := lp - at
					to_lp.y = 0.0
					if to_lp.length() > 0.01:
						heading = to_lp.normalized()
		var eye := at - heading * 8.5 + Vector3.UP * 3.2
		var look_at := at + heading * 32.0 + Vector3.UP * 0.5
		_engage_vantage_look(eye, look_at, fov)
		return {"ok": true, "text": "vantage ball_eye fov=%.0f" % fov,
			"data": {"target": "ball_eye", "eye": [eye.x, eye.y, eye.z], "look_at": [look_at.x, look_at.y, look_at.z], "fov": fov}}
	if sub == "at":
		if args.size() < 7:
			return "!vantage at <cx> <cy> <cz> <yaw> <pitch> <dist> [fov]"
		var center := Vector3(args[1].to_float(), args[2].to_float(), args[3].to_float())
		var yaw := args[4].to_float()
		var pitch := args[5].to_float()
		var dist := args[6].to_float()
		var fov := args[7].to_float() if args.size() >= 8 else 55.0
		_engage_vantage(center, yaw, pitch, dist, fov)
		return {"ok": true, "text": "vantage at (%.1f, %.1f, %.1f)" % [center.x, center.y, center.z], "data": {"center": [center.x, center.y, center.z], "yaw": yaw, "pitch": pitch, "dist": dist, "fov": fov}}
	var target := _resolve_vantage_center(sub)
	if not target.center.is_finite():
		return "!could not resolve vantage target '%s'" % sub
	var yaw := args[1].to_float() if args.size() >= 2 else 0.0
	var pitch := args[2].to_float() if args.size() >= 3 else -28.0
	var dist := args[3].to_float() if args.size() >= 4 else float(target.dist)
	var fov := args[4].to_float() if args.size() >= 5 else 55.0
	_engage_vantage(target.center, yaw, pitch, dist, fov)
	return {"ok": true, "text": "vantage %s yaw=%.0f pitch=%.0f dist=%.1f" % [sub, yaw, pitch, dist],
		"data": {"target": sub, "center": [target.center.x, target.center.y, target.center.z], "yaw": yaw, "pitch": pitch, "dist": dist, "fov": fov}}


func _resolve_vantage_center(target_name: String) -> Dictionary:
	var c = game.ctx
	match target_name:
		"spawn":
			if c != null and c.terrain != null and c.run != null:
				return {"center": c.terrain.spawn_point(c.run.stage) + Vector3.UP * 2.0, "dist": 65.0}
		"beacon":
			if c != null and c.terrain != null and c.run != null:
				return {"center": c.terrain.beacon_point(c.run.stage) + Vector3.UP * 3.0, "dist": 70.0}
		"landmark":
			if c != null and c.terrain != null and c.run != null:
				var lp: Vector3 = c.terrain.landmark_point(c.run.stage)
				if lp.is_finite():
					return {"center": lp + Vector3.UP * 8.0, "dist": 120.0}
		"arena":
			var b = c.boss if c != null and "boss" in c else null
			if is_instance_valid(b):
				if b.has_method("arena_center"):
					return {"center": b.arena_center() + Vector3.UP * 6.0, "dist": 76.0}
				var arena_node = b.get("arena")
				if is_instance_valid(arena_node) and arena_node is Node3D:
					return {"center": (arena_node as Node3D).global_position + Vector3.UP * 6.0, "dist": 76.0}
				var pad_node = b.get("pad")
				if is_instance_valid(pad_node) and pad_node is Node3D:
					return {"center": (pad_node as Node3D).global_position + Vector3.UP * 6.0, "dist": 76.0}
			return {"center": Vector3(0.0, 6.0, 0.0), "dist": 76.0}
		"boss":
			var bnodes := _find_boss_nodes()
			if not bnodes.is_empty():
				var bbox := _merged_aabb(bnodes)
				var bcenter := bbox.get_center() if bbox.size.length() > 0.001 else (bnodes[0] as Node3D).global_position + Vector3.UP * 3.0
				return {"center": bcenter, "dist": maxf(24.0, bbox.size.length() * 1.4)}
			var b2 = c.boss if c != null and "boss" in c else null
			if is_instance_valid(b2) and b2.has_method("arena_center"):
				return {"center": b2.arena_center() + Vector3.UP * 6.0, "dist": 40.0}
		"enemy":
			var enemy := _find_target_enemy("")
			if enemy != null:
				var ebox := _merged_aabb([enemy])
				var center := ebox.get_center() if ebox.size.length() > 0.001 else enemy.global_position + Vector3.UP * 1.5
				return {"center": center, "dist": maxf(10.0, ebox.size.length() * 2.2)}
		"player":
			if game.player != null:
				return {"center": game.player.shown_position() + Vector3.UP * 0.9, "dist": 6.5}
		"camp":
			return {"center": CampHub.HUB_ORIGIN + Vector3(0.0, 4.0, 0.0), "dist": 72.0}
		"crater":
			var base: Vector3 = _crater_node.centre() if is_instance_valid(_crater_node) else CRATER_MOUNT_POS
			return {"center": base + CRATER_LOOK_OFFSET, "dist": 260.0}
	return {"center": Vector3.INF, "dist": 65.0}


func _engage_vantage(center: Vector3, yaw_deg: float, pitch_deg: float, dist: float, fov_deg: float) -> void:
	studio_off()
	if not _vantage_active:
		_prev_cam = get_viewport().get_camera_3d()
		_vantage_active = true
	_suppress_overlays()
	_cam.environment = null
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.current = true
	_place_orbit_cam(center, yaw_deg, pitch_deg, dist, fov_deg)


func _engage_vantage_look(eye: Vector3, look_at: Vector3, fov_deg: float) -> void:
	studio_off()
	if not _vantage_active:
		_prev_cam = get_viewport().get_camera_3d()
		_vantage_active = true
	_suppress_overlays()
	_cam.environment = null
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.current = true
	_cam.fov = fov_deg
	_cam.global_position = eye
	_cam.look_at(look_at, Vector3.UP)


func vantage_off() -> void:
	if not _vantage_active:
		return
	_vantage_active = false
	_restore_layers()
	_restore_camera()


func _suppress_overlays() -> void:
	var flourish = game.find_child("FlourishPlayer", true, false) if is_instance_valid(game) else null
	if is_instance_valid(flourish) and flourish.has_method("stop_all"):
		flourish.stop_all()
	var seen := {}
	for pair in _hidden_layers:
		if is_instance_valid(pair[0]):
			seen[pair[0].get_instance_id()] = true
	for cl in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if cl == console or cl == self or console.is_ancestor_of(cl) or is_ancestor_of(cl):
			continue
		if seen.has(cl.get_instance_id()):
			continue
		if (cl as CanvasLayer).visible:
			_hidden_layers.append([cl, true])
			(cl as CanvasLayer).visible = false


func _restore_layers() -> void:
	for pair in _hidden_layers:
		var node = pair[0]
		if is_instance_valid(node):
			node.visible = bool(pair[1])
	_hidden_layers.clear()


func _place_orbit_cam(center: Vector3, yaw_deg: float, pitch_deg: float, dist: float, fov_deg: float) -> void:
	var yr := deg_to_rad(yaw_deg)
	var pr := deg_to_rad(clampf(pitch_deg, -89.0, 89.0))
	var horiz := cos(pr) * dist
	var pos := center + Vector3(sin(yr) * horiz, sin(-pr) * dist, cos(yr) * horiz)
	_cam.fov = fov_deg
	_cam.global_position = pos
	var up := Vector3.UP if absf(sin(-pr)) < 0.99 else Vector3.FORWARD
	_cam.look_at(center, up)


func _restore_camera() -> void:
	var chase = game.camera.cam if is_instance_valid(game) and game.camera != null and is_instance_valid(game.camera) else null
	if is_instance_valid(_prev_cam) and _prev_cam != _cam:
		_prev_cam.current = true
	elif chase != null:
		chase.current = true
	_prev_cam = null


func _cmd_active(args: Array[String]):
	if game.combat == null or game.combat.actives == null:
		return "!no active rack mounted"
	var rack = game.combat.actives
	var action := args[0].to_lower() if args.size() >= 1 else "state"
	var id := args[1] if args.size() >= 2 else ""
	match action:
		"clear":
			rack.reset()
			return {"ok": true, "text": "actives cleared", "data": {}}
		"rack":
			if not rack.rack(id, true):
				return "!unknown active '%s'" % id
			return {"ok": true, "text": "racked active %s" % id, "data": {"id": id, "charges": rack.charges}}
		"fire":
			if id != "" and not rack.rack(id, true):
				return "!unknown active '%s'" % id
			rack.lock(0.0)
			var err: String = rack.press()
			return {"ok": err == "", "text": "fired active %s" % rack.active_id if err == "" else "!active %s refused: %s" % [rack.active_id, err],
				"data": {"id": rack.active_id, "winding": rack.winding, "charges": rack.charges, "reason": err}}
		"drop":
			if id == "" or ActiveDefs.row(id).is_empty():
				return "!unknown active '%s'" % id
			var at: Vector3 = game.player.ball_position() if game.player != null else Vector3.ZERO
			if rack.active_id == "":
				rack.rack(id, true)
			var other := ""
			for key in ActiveDefs.ROWS:
				if String(key) != id:
					other = String(key)
					break
			rack.rack(id, true)
			rack.take(other, at)
			return {"ok": true, "text": "dropped active %s" % id, "data": {"id": id, "dropped": rack.dropped.size()}}
	return {"ok": true, "text": "active %s (%d charges)" % [rack.active_id, rack.charges], "data": {"id": rack.active_id, "charges": rack.charges}}


func _cmd_crater(args: Array[String]):
	var mode := args[0].to_lower() if args.size() >= 1 else "on"
	if mode == "off":
		crater_off()
		return {"ok": true, "text": "crater off", "data": {"active": false}}
	crater_off()
	var lap: Node3D = VictoryLap.new()
	lap.position = CRATER_MOUNT_POS
	game.add_child(lap)
	if not lap.build(game.ctx):
		lap.get_parent().remove_child(lap)
		lap.queue_free()
		return {"ok": false, "text": "!VictoryLap failed to build Meteor Crater", "data": {}}
	_crater_node = lap
	var entry: Vector3 = lap.entry_point()
	if game.player != null:
		_crater_saved_player = {
			"pos": game.player.ball_position(),
			"vel": game.player.state.velocity,
			"frozen": game.player.frozen(),
		}
		game.player.set_frozen(true)
		game.player.reset_to(entry, Vector3.ZERO)
	return {
		"ok": true,
		"text": "crater mounted (VictoryLap)",
		"data": {
			"active": true,
			"entry_point": [entry.x, entry.y, entry.z],
			"has_vent": lap.get_node_or_null("Vent") != null,
		},
	}


func crater_off() -> bool:
	var had := false
	if is_instance_valid(_crater_node):
		had = true
		if _crater_node.get_parent() != null:
			_crater_node.get_parent().remove_child(_crater_node)
		_crater_node.queue_free()
		_crater_node = null
	if not _crater_saved_player.is_empty() and is_instance_valid(game) and game.player != null:
		var saved_pos: Vector3 = _crater_saved_player.get("pos", Vector3.ZERO)
		var saved_vel: Vector3 = _crater_saved_player.get("vel", Vector3.ZERO)
		var saved_frozen := bool(_crater_saved_player.get("frozen", false))
		game.player.set_frozen(saved_frozen)
		game.player.reset_to(saved_pos, saved_vel)
	_crater_saved_player.clear()
	return had


func _cmd_ui(args: Array[String]):
	if args.is_empty() or args[0].to_lower() == "list":
		var screens := _enumerate_ui_screens()
		return {"ok": true, "text": "ui screens: %s" % ", ".join(screens.map(func(r): return String(r["id"]))), "data": screens}
	var id := args[0].to_lower()
	if id == "off":
		_close_ui()
		return {"ok": true, "text": "ui closed", "data": {}}
	return _open_ui(id)


func _close_ui() -> void:
	if console != null and console.fight != null and console.fight.frozen():
		console.fight.set_time(1.0)
	var pause_menu = game.get_node_or_null("PauseMenu")
	if pause_menu != null and pause_menu.is_open():
		pause_menu.close()
	if game.has_method("notes_held") and game.notes_held():
		game.hold_notes(false)
	var ws = game.get_node_or_null("Workshop")
	if ws != null:
		ws.close_all()
		if ws.companion_panel != null and ws.companion_panel.is_open():
			ws.companion_panel.close()
		if ws.brief != null:
			ws.brief.visible = false
		if ws.bubble != null:
			ws.bubble.visible = false
	if game.build != null and game.build.get("shop") != null and game.build.shop.inside:
		game.build.shop.leave()
	if game.flow != null and game.flow.get("start_card") != null:
		game.flow.start_card.hide_card()
	if game.presentation != null:
		var ceremony = game.presentation.get("ceremony")
		if ceremony != null:
			if ceremony.has_method("skip"):
				ceremony.skip()
			if ceremony.has_method("flush_pending"):
				ceremony.flush_pending()
			var rview = ceremony.get("view")
			if rview != null and is_instance_valid(rview):
				rview.visible = false
	if game.screens != null:
		if is_instance_valid(game.screens.ending_sequence):
			game.screens.ending_sequence.cancel()
			game.screens.ending_sequence.queue_free()
			game.screens.ending_sequence = null
		if game.screens.walk_page() != null:
			game.screens.close_walk_page()
		if is_instance_valid(_scrapbook_page):
			if _scrapbook_page.get_parent() != null:
				_scrapbook_page.get_parent().remove_child(_scrapbook_page)
			_scrapbook_page.queue_free()
			_scrapbook_page = null
		if game.screens.camp_open():
			var camp = game.screens.camp_page()
			if camp != null and camp.customize != null and camp.customize.visible:
				camp.customize.close()
		if game.screens.jukebox_open():
			game.screens.toggle_jukebox()
		if game.screens.radio_open():
			game.screens.toggle_radio()
		if game.screens.help_open():
			game.screens.toggle_help()
		if game.screens.achievements_open():
			game.screens.toggle_achievements()
		if game.screens.work_orders_open():
			game.screens.toggle_work_orders()
		if game.screens.logbook_open():
			game.screens.toggle_logbook()
		if game.screens.settings_open():
			game.screens.toggle_settings()
		if game.screens.walking():
			game.screens.toggle_camp()
	if game.has_method("sync_holds"):
		game.sync_holds()


func _ensure_clean_play_for_ui(keep_pick := false, keep_start_card := false) -> bool:
	if not game.flow.in_play():
		game.flow.show_title()
		if not game.flow.launch_from_title(game.flow.classes[0]):
			return false
	if game.hud != null:
		game.hud.visible = true
	var ws = game.get_node_or_null("Workshop")
	if not keep_pick:
		if console != null and console.has_method("take_owed_kit"):
			console.take_owed_kit(0)
		if ws != null and ws.pick != null and ws.pick.is_open():
			ws.close_pick()
	if not keep_start_card:
		if game.flow.get("start_card") != null:
			game.flow.start_card.hide_card()
		if ws != null:
			if ws.brief != null:
				ws.brief.visible = false
			ws.sync_briefing()
	return game.flow.in_play()


func _open_ui(id: String) -> Dictionary:
	if game.flow == null or game.screens == null:
		return {"ok": false, "text": "!flow or screens not mounted", "data": {}}
	studio_off()
	vantage_off()
	if game.has_meta(&"intro_hold"):
		game.remove_meta(&"intro_hold")
	if game.presentation != null:
		var tstage = game.presentation.get("title_stage")
		if tstage != null:
			if tstage.has_method("skip_deck"):
				tstage.skip_deck()
			if tstage.has_method("release_intro"):
				tstage.release_intro()
	if game.screens.has_method("unseal_title"):
		game.screens.unseal_title(1.0)
	_close_ui()
	match id:
		"title":
			game.flow.show_title()
			if game.screens.has_method("unseal_title"):
				game.screens.unseal_title(1.0)
		"class_select":
			game.flow.show_title()
			game.flow.open_class_select()
		"dead":
			if not _ensure_clean_play_for_ui():
				return {"ok": false, "text": "!could not enter play for dead screen", "data": {}}
			game.flow.death_cause = "Slag press"
			game.flow.state = game.flow.DEAD
			game.events.flow_changed.emit("dead")
		"victory":
			if not _ensure_clean_play_for_ui():
				return {"ok": false, "text": "!could not enter play for victory screen", "data": {}}
			game.flow.victory_veil = 0.0
			game.flow.state = game.flow.VICTORY
			game.events.flow_changed.emit("victory")
		"summary":
			if not _ensure_clean_play_for_ui():
				return {"ok": false, "text": "!could not enter play for summary screen", "data": {}}
			var was_god: bool = console != null and console.fight != null and console.fight.god
			if was_god:
				console.fight.set_god(false)
			for _hit in 2:
				if not game.run.alive():
					break
				game.run.damage(99999.0, "Slag press")
			if game.flow.state != game.flow.SUMMARY:
				game.flow.death_cause = "Slag press"
				game.flow.end_run_summary(false)
			if was_god:
				console.fight.set_god(true)
			if game.flow.state != game.flow.SUMMARY:
				return {"ok": false, "text": "!summary screen failed to open", "data": {}}
		"help":
			game.flow.show_title()
			if not game.screens.help_open():
				game.screens.toggle_help()
			if not game.screens.help_open():
				return {"ok": false, "text": "!help page failed to open", "data": {}}
		"achievements":
			game.flow.show_title()
			if not game.screens.achievements_open():
				game.screens.toggle_achievements()
			if not game.screens.achievements_open():
				return {"ok": false, "text": "!achievements page failed to open", "data": {}}
		"work_orders":
			game.flow.show_title()
			if not game.screens.work_orders_open():
				game.screens.toggle_work_orders()
			if not game.screens.work_orders_open():
				return {"ok": false, "text": "!work_orders page failed to open", "data": {}}
		"logbook":
			game.flow.show_title()
			if not game.screens.logbook_open():
				game.screens.toggle_logbook()
			if not game.screens.logbook_open():
				return {"ok": false, "text": "!logbook page failed to open", "data": {}}
		"settings":
			game.flow.show_title()
			if not game.screens.settings_open():
				game.screens.toggle_settings()
			if not game.screens.settings_open():
				return {"ok": false, "text": "!settings page failed to open", "data": {}}
		"camp_menu":
			game.flow.show_title()
			if game.hud != null:
				game.hud.visible = true
			if not game.screens.walking():
				game.screens.toggle_camp()
			if not game.screens.walking():
				return {"ok": false, "text": "!camp_menu failed to open", "data": {}}
		"customize":
			game.flow.show_title()
			if game.hud != null:
				game.hud.visible = true
			if not game.screens.walking():
				game.screens.toggle_camp()
			game.screens.walk_customize()
			var camp = game.screens.camp_page()
			if camp == null or camp.customize == null or not camp.customize.visible:
				return {"ok": false, "text": "!customize page failed to open", "data": {}}
		"jukebox":
			game.flow.show_title()
			if game.hud != null:
				game.hud.visible = true
			if not game.screens.walking():
				game.screens.toggle_camp()
			if not game.screens.jukebox_open():
				game.screens.toggle_jukebox()
			if not game.screens.jukebox_open():
				return {"ok": false, "text": "!jukebox page failed to open", "data": {}}
		"radio":
			game.flow.show_title()
			if game.hud != null:
				game.hud.visible = true
			if not game.screens.walking():
				game.screens.toggle_camp()
			if not game.screens.radio_open():
				game.screens.toggle_radio()
			if not game.screens.radio_open():
				return {"ok": false, "text": "!radio page failed to open", "data": {}}
		"scrapbook":
			game.flow.show_title()
			if game.hud != null:
				game.hud.visible = true
			if not game.screens.walking():
				game.screens.toggle_camp()
			if not game.screens.walk_live():
				return {"ok": false, "text": "!could not enter camp walk for scrapbook", "data": {}}
			if game.run_moments != null and game.run_moments.has_method("saved_path"):
				game.run_moments.saved_path()
			var dir: String = game.storage_dir if game.get("storage_dir") != null else "user://"
			var store := ScrapbookStore.new(dir)
			var pages: Array = store.summaries()
			if pages.is_empty():
				pages = [_sample_scrapbook_page()]
			var book := CampScrapbook.new()
			book.name = "CampScrapbook"
			book.store = store
			book.show_pages(pages)
			_scrapbook_page = book
			game.screens.open_walk_page(book)
			if game.screens.walk_page() != book or not book.visible:
				return {"ok": false, "text": "!scrapbook page failed to open", "data": {}}
		"companion":
			game.flow.show_title()
			if game.hud != null:
				game.hud.visible = true
			if not game.screens.walking():
				game.screens.toggle_camp()
			if game.ctx != null and game.ctx.profile != null and game.flow.profile_companion().is_empty():
				var comp := Companion.new()
				for piece_id in ["primer_coil", "ram_prow", "escape_vent"]:
					comp.acquire(piece_id)
				comp.assemble(["primer_coil", "ram_prow"])
				game.ctx.profile.set_companion(comp.to_dict())
			game.screens.walk_companion()
			var ws_comp = game.get_node_or_null("Workshop")
			if ws_comp == null or ws_comp.companion_panel == null or not ws_comp.companion_panel.is_open():
				return {"ok": false, "text": "!companion panel failed to open", "data": {}}
		"pause":
			if not _ensure_clean_play_for_ui():
				return {"ok": false, "text": "!could not enter play for pause screen", "data": {}}
			var menu = game.get_node_or_null("PauseMenu")
			if menu == null:
				return {"ok": false, "text": "!no PauseMenu", "data": {}}
			menu.open()
			if not menu.is_open():
				return {"ok": false, "text": "!PauseMenu refused to open", "data": {}}
		"start_pick":
			if not _ensure_clean_play_for_ui(false, true):
				return {"ok": false, "text": "!could not enter play for start_pick screen", "data": {}}
			var ws = game.get_node_or_null("Workshop")
			var card = game.flow.get("start_card")
			if ws == null or card == null:
				return {"ok": false, "text": "!no Workshop or start_card mounted", "data": {}}
			if game.run.stage != 1:
				game.flow.show_title()
				if not game.flow.launch_from_title(game.flow.classes[0]):
					return {"ok": false, "text": "!could not launch stage 1 for start_pick", "data": {}}
				if console != null and console.has_method("take_owed_kit"):
					console.take_owed_kit(0)
			ws.armed = true
			if game.run.start_pick is Dictionary:
				game.run.start_pick["taken"] = ""
			card.set_interactive(true)
			card.set_briefing(true)
			card.show_picks(game.run, game.ctx.profile)
			var view := get_viewport().get_visible_rect().size
			card.position = Vector2((view.x - card.size.x) * 0.5, maxf(game.flow.START_CARD_TOP, (view.y - card.size.y) * game.flow.BRIEFING_CENTRE))
			ws.sync_briefing()
			if not game.flow.start_pick_open():
				return {"ok": false, "text": "!start_pick card failed to open", "data": {}}
		"tree_pick":
			game.flow.show_title()
			if not game.flow.launch_from_title(game.flow.classes[0]):
				return {"ok": false, "text": "!could not launch run for tree_pick", "data": {}}
			var ws = game.get_node_or_null("Workshop")
			if ws == null:
				return {"ok": false, "text": "!no Workshop mounted", "data": {}}
			if game.flow.get("start_card") != null:
				game.flow.start_card.hide_card()
			if ws.brief != null:
				ws.brief.visible = false
			ws.armed = true
			ws.open_pick()
			if not ws.pick.is_open():
				return {"ok": false, "text": "!tree_pick failed to open", "data": {}}
		"shop_counter":
			if not _ensure_clean_play_for_ui():
				return {"ok": false, "text": "!could not enter play for shop_counter", "data": {}}
			var ws = game.get_node_or_null("Workshop")
			if ws == null:
				return {"ok": false, "text": "!no Workshop", "data": {}}
			ws.armed = true
			if game.build != null and game.build.shop != null and not game.build.shop.inside:
				game.build.shop.enter()
			ws.open_counter()
			if not ws.counter.is_open():
				return {"ok": false, "text": "!shop_counter failed to open", "data": {}}
		"ending":
			game.flow.show_title()
			game.screens.start_ending_sequence()
			if not game.screens.ending_open():
				return {"ok": false, "text": "!ending sequence failed to open", "data": {}}
		_:
			return {"ok": false, "text": "!unknown ui screen '%s'" % id, "data": {}}
	return {"ok": true, "text": "ui %s" % id, "data": {"screen": id}}


func _sample_scrapbook_page() -> Dictionary:
	return {
		"schema": 1,
		"run_id": "dailies-sample-shift",
		"pilot_name": "Sable",
		"world": 1,
		"world_name": "The Spillway",
		"title": "THE SPILLWAY SHIFT",
		"won": false,
		"outcome": "lost",
		"stage_reached": 1,
		"panels": [
			{"kind": "opening", "caption": "Meanwhile, at The Spillway.", "sfx": "", "size": "wide", "world": 1},
			{"kind": "biggest_hit", "caption": "Impact 48. Paperwork to follow.", "sfx": "KLANG!", "size": "square", "world": 1},
			{"kind": "top_speed", "caption": "28.4 m/s. Over the posted limit.", "sfx": "FWOOSH", "size": "square", "world": 1},
			{"kind": "finale", "caption": "To be continued. Unfortunately.", "sfx": "fzzt", "size": "wide", "world": 1},
		],
	}
