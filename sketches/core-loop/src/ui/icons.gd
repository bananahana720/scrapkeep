extends RefCounted

const IconShapes := preload("res://src/core/icon_shapes.gd")
const ICON_DIR := "res://assets/icons/"
const SIZE := IconShapes.SIZE

const IDS := {
	"cls_sable": "ring_dot", "cls_rivet": "double_chevron", "cls_kest": "star",
	"ab_sable_weapon": "bolt", "ab_sable_move": "hook", "ab_sable_special": "rings", "ab_sable_smash": "slam",
	"ab_sable_vault": "launch", "ab_sable_mount": "turret",
	"ab_rivet_weapon": "barrel", "ab_rivet_move": "double_chevron", "ab_rivet_special": "burst_ring", "ab_rivet_smash": "slam",
	"ab_kest_weapon": "target", "ab_kest_move": "disc_ring", "ab_kest_special": "lane", "ab_kest_smash": "slam",
	"ab_kest_glide": "wing", "ab_kest_cloak": "wave",
	"key_lmb": "mouse_left", "key_rmb": "mouse_right", "key_f": "square", "key_ctrl": "square", "key_space": "square",
	"key_shift": "square", "key_e": "square", "key_q": "square", "key_r": "square", "key_tab": "square",
	"cat_damage": "triangle", "cat_mobility": "double_chevron", "cat_defense": "shield", "cat_utility": "cross",
	"cat_charge": "pips_3", "cat_transform": "wave",
	"el_frost": "burst", "el_arc": "bolt", "el_kinetic": "disc",
	"trg_on_hit": "target", "trg_on_kill": "cross", "trg_on_smash": "smash", "trg_on_rebound": "chevron",
	"trg_on_vault": "launch", "trg_on_charge_release": "ring", "trg_on_cloak_break": "wave", "trg_on_land": "bar",
	"trg_on_speed_tier_up": "chevron_right", "trg_on_pickup": "hoop", "trg_on_damage_taken": "triangle", "trg_timed": "clock",
	"thr_instant": "disc_ring", "thr_wave": "rings", "thr_projectile": "target", "thr_lane": "lane",
	"obj_beacon": "beacon", "obj_warden": "clamp", "obj_gate": "arch", "obj_fabricator": "hoop", "obj_vault": "vault",
	"obj_event": "wave",
	"res_scrap": "cog", "res_heft": "weight", "res_health": "plus", "res_core": "core", "res_timer": "clock",
	"res_difficulty": "bar",
	"fac_fleet": "tag", "fac_reactor": "weight", "fac_swarm": "triangle", "fac_mind": "ring_dot",
}
const PREFIX_FALLBACK := {"ab_": "ring_dot", "cls_": "diamond", "key_": "square", "cat_": "diamond", "el_": "disc",
	"trg_": "square", "thr_": "triangle", "obj_": "square", "res_": "disc", "fac_": "diamond"}
const REEL := "ab_sable_reel"
const EXTRA := {"ab_sable_reel": "reel", "res_mass": "heap", "ab_tarn_weapon": "chevron", "ab_tarn_move": "double_chevron",
	"cls_tarn": "cross", "cls_tally": "square", "cls_cannon": "lane",
	"ab_tarn_special": "clamp", "ab_tarn_smash": "slam",
	"ab_tally_weapon": "tag", "ab_tally_move": "cog", "ab_tally_special": "reel", "ab_tally_smash": "slam",
	"ab_tally_gather": "target", "ab_tally_link": "bolt", "ab_tally_balance": "burst_ring",
	"ab_cannon_weapon": "lane", "ab_cannon_move": "arrow", "ab_cannon_special": "shield", "ab_cannon_smash": "slam",
	"ab_sable_line": "launch", "ab_sable_ult": "turret",
	"ab_rivet_line": "chevron_right", "ab_rivet_ult": "target",
	"ab_kest_line": "ab_kest_line", "ab_kest_ult": "ab_kest_ult",
	"ab_tarn_line": "hook", "ab_tarn_ult": "cross",
	"ab_tally_line": "hook", "ab_tally_ult": "square",
	"ab_cannon_line": "lane",
	"ab_cannon_ult": "burst_ring",
	"cmp_primer_coil": "bolt", "cmp_primer_mesh": "rings", "cmp_ram_prow": "double_chevron",
	"cmp_ram_spring": "disc_ring", "cmp_escape_vent": "launch", "cmp_escape_rail": "arrow",
	"cmp_cog_scoop": "cog", "cmp_cartridge_caddy": "hoop",
	"el_heat": "burst_ring",
	"cons_scrap_dice": "diamond", "cons_duplicator_spool": "rings", "cons_overload_fuse": "bolt",
	"cons_pocket_belt": "pips_2",
	"act_slag_mortar": "burst", "act_magnet_sling": "hook",
	"obj_scrapper": "cog", "obj_part_press": "weight",
	"obj_tri_terminal": "pips_3", "res_scrap_ingot": "weight",
	"part_orbital_flywheel": "rings", "rel_alt_loadout": "tag",
	"lic_spillway_works": "tag", "lic_fleet_surplus": "tag", "lic_redjaw": "tag",
	"lic_highdraft_roosts": "tag", "lic_waking": "tag", "lic_mind_glass": "tag", "lic_moss": "tag",
	"cls_patch": "wave", "ab_patch_weapon": "wave", "ab_patch_move": "hook",
	"ab_patch_special": "rings", "ab_patch_smash": "slam", "ab_patch_line": "lane", "ab_patch_ult": "burst_ring",
	"radio_take": "knob",
}

const SHAPES := IconShapes.SHAPES

static var _cache := {}

static var _from_file := {}


static func texture(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var loaded := _load_svg(id)
	_from_file[id] = loaded != null
	var tex: Texture2D = loaded if loaded != null else IconShapes.raster(glyph_of(id))
	_cache[id] = tex
	return tex


static func tint(id: String, color: Color) -> Color:
	texture(id)
	return Color(1.0, 1.0, 1.0, color.a) if _from_file.get(id, false) else color


static func shape(name: String) -> Texture2D:
	return IconShapes.shape(name)


static func warm_common() -> void:
	for id in IDS:
		if id.begins_with("el_") or id.begins_with("cat_") or id.begins_with("trg_") or id.begins_with("obj_") or id.begins_with("res_") or id.begins_with("fac_"):
			texture(id)
	for id in EXTRA:
		if id.begins_with("cons_") or id.begins_with("el_"):
			texture(id)
	for s_name in SHAPES:
		shape(s_name)


static func _static_init() -> void:
	assert(IDS.size() == 70, "Icons.IDS must keep the 70 canonical ids")


static func has(id: String) -> bool:
	return IDS.has(id)


static func ids() -> Array[String]:
	var out: Array[String] = []
	for id in IDS:
		out.append(id)
	return out


static func glyph_of(id: String) -> String:
	if IDS.has(id):
		return IDS[id]
	if EXTRA.has(id):
		return EXTRA[id]
	for prefix in PREFIX_FALLBACK:
		if id.begins_with(prefix):
			return PREFIX_FALLBACK[prefix]
	return "square"


static func from_file(id: String) -> bool:
	texture(id)
	return _from_file.get(id, false)


static func class_icon_id(class_id: String) -> String:
	return "cls_" + {"pylon_engineer": "sable", "runner_gunner": "rivet", "demolitions_caster": "kest",
		"remembered_cannon": "cannon", "line_splicer": "patch"}.get(class_id, class_id)


static func _load_svg(id: String) -> Texture2D:
	var path := ICON_DIR + id + ".svg"
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			return res
	if FileAccess.file_exists(path):
		var image := Image.new()
		if image.load_svg_from_buffer(FileAccess.get_file_as_bytes(path), 1.0) == OK:
			return ImageTexture.create_from_image(image)
	return null
