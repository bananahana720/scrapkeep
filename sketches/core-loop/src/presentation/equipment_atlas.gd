extends RefCounted

const ItemGen := preload("res://src/build/item_gen.gd")

# The small emblem is identical on a card, in a discovery and on the fitted kit.
const MARKS := preload("res://assets/ui/kit_marks.svg")
const COLUMNS := 6
const ROWS := 8
enum {
	VAULT_ARC, AIR_STEP, REACH, HOLD, BOLT_PAIR, TRAIL,
	BLAST, DOUBLE, SCATTER, KEG, TRAP, BANK,
	GLIDE, GHOST, CLAWS, CLEAVE, LONG_CLAW, GRIP,
	SPIKES, JACKPOT, SPOOL, BEACON, FOCUS, SALVO,
	SHELLS, TWIN, HOOK, SLAM, CHAIN, JET,
	FAN, VORTEX, CROSS, MAGNET, SHIELD, COGS,
	CORE, RIVETS, BARREL, TRIGGER, FEED, SLAG,
	FLARE, RAM, SENTRY, SURGE, WATER, RICOCHET,
}

const STARTERS := {
	"chain_arc": CHAIN, "hot_rivets": RIVETS, "long_barrel": BARREL,
	"rivet_plating": SHIELD, "cogs": COGS, "core": CORE,
	"loose_trigger": TRIGGER, "double_feed": FEED, "focus_lens": FOCUS,
	"slag_rounds": SLAG, "cross_split": CROSS, "magnet_spool": MAGNET,
	"spiral_wave": VORTEX,
}

# Resolve at the point of fitting or dealing. Keep the tile on the view until its item changes.
const SHEET := preload("res://assets/ui/equipment_marks.svg")
const TOOLS := {
	"pump_relay": preload("res://assets/icons/pump_relay.svg"),
	"quarry_bellows": preload("res://assets/icons/quarry_bellows.svg"),
	"mooring_reel": preload("res://assets/icons/mooring_reel.svg"),
}
# Pieces with a picture file of their own.
const OWN := {
	"wrong_way_down": preload("res://assets/icons/part_wrong_way_down.svg"),
	"no_floor": preload("res://assets/icons/part_no_floor.svg"),
	"ramrod": preload("res://assets/icons/part_ramrod.svg"),
	"the_pot": preload("res://assets/icons/part_the_pot.svg"),
}
const EQUIPMENT_COLUMNS := 16
const TILE := 112
const FRAMES := {
	# Parts and items
	"anchor_spring": 0,
	"arc_coil": 1,
	"backwash": 2,
	"ballast_drum": 3,
	"barbed_reel": 4,
	"barrage_spring": 5,
	"basalt_ram": 6,
	"beacon_lamp": 7,
	"boomerang_spool": 8,
	"boost_coil": 9,
	"brace_frame": 10,
	"brass_drum": 11,
	"cache_key": 12,
	"cap_relay": 13,
	"cell_movement": 14,
	"cell_smash": 15,
	"cell_special": 16,
	"cell_weapon": 17,
	"clean_break": 18,
	"cloak_flask": 19,
	"crush_guard": 20,
	"dash_vane": 21,
	"debt_collector": 22,
	"deflect_plate": 23,
	"domino_wire": 24,
	"drop_weight": 25,
	"echo_charge": 26,
	"echo_locator": 27,
	"fan_spread": 28,
	"fast_hands": 29,
	"faultline_cap": 30,
	"feedback_loop": 31,
	"flywheel": 32,
	"frost_barb": 33,
	"frost_vane": 34,
	"galvanic_rounds": 35,
	"gatling_heart": 36,
	"glide_vane": 37,
	"grapple_coil": 38,
	"grip_tread": 39,
	"gutter_guard": 40,
	"hairline_fracture": 41,
	"halo_rig": 42,
	"heavy_breech": 43,
	"helix_drill": 44,
	"horizon_optic": 45,
	"impact_driver": 46,
	"jet_vent": 47,
	"last_word": 48,
	"light_frame": 49,
	"live_line": 50,
	"load_dividend": 51,
	"long_lane": 52,
	"long_leash": 53,
	"long_spool": 54,
	"low_rider": 55,
	"magnet_coil": 56,
	"momentum_thief": 57,
	"orbital_flywheel": 58,
	"overcharge_coil": 59,
	"overpressure": 60,
	"par_chip": 61,
	"patch_tether": 62,
	"pin_setter": 63,
	"prism_splitter": 64,
	"pylon_capacitor": 65,
	"quick_spool": 66,
	"ram_plow": 67,
	"re_rack": 68,
	"rebound_skin": 69,
	"relay_convergence": 70,
	"reserve_tank": 71,
	"rime_heart": 72,
	"rime_rounds": 73,
	"ring_wave": 74,
	"rivet_seam": 75,
	"runner_overclock": 76,
	"salvage_drone": 77,
	"scrap_armor": 78,
	"scrap_geyser": 79,
	"scrap_gravity": 80,
	"second_bell": 81,
	"shock_liner": 82,
	"slag_furnace": 83,
	"slag_pike": 84,
	"slipstream": 85,
	"spare_cell": 86,
	"spare_frame": 87,
	"spring_hull": 88,
	"spring_shims": 89,
	"sprint_cell": 90,
	"static_burr": 91,
	"storm_capacitor": 92,
	"strike_pocket": 93,
	"sunforged_core": 94,
	"synergy_lens": 95,
	"tempest_core": 96,
	"ten_pin": 97,
	"tracer_round": 98,
	"tread_plating": 99,
	"tumbler_bearing": 100,
	"vault_battery": 101,
	"vent_baffle": 102,
	"warden_ward": 103,
	"warhead_slug": 104,
	"winch_pawl": 105,
	# Active gadgets
	"active:cutting_torch": 106,
	"active:glass_lance": 107,
	"active:lift_pulse": 108,
	"active:magnet_sling": 109,
	"active:quake_knock": 110,
	"active:scrap_rocket": 111,
	"active:silo_battery": 112,
	"active:slag_mortar": 113,
	# Evolved
	"arc_prism": 114,
	"bladestorm_rotor": 115,
	"breaker_drive": 116,
	"command_grid": 117,
	"fault_hammer": 118,
	"furnace_core": 119,
	"grapeshot_press": 120,
	"grounding_spike": 121,
	"gyro_foundry": 122,
	"hoar_barrel": 123,
	"storm_mast": 124,
	"whiplash_spool": 125,
	# Tricks
	"ballast_rig": 126,
	"glacier_hull": 127,
	"hair_trigger": 128,
	"lightning_rod": 129,
	"linked_spiral": 130,
	"live_wire": 131,
	"pack_relay": 132,
	"pinwheel": 133,
	"shatter_crew": 134,
	"shrapnel_bloom": 135,
	"slag_vent": 136,
	"storm_front": 137,
	"storm_lattice": 138,
	"tesla_pylon": 139,
	"thermal_shock": 140,
	"wrecking_ball": 141,
	# Cross-system tricks
	"catalyst_cartridge": 142,
	"demolition_derby": 143,
	"ghost_conductor": 144,
	"gravity_ledger": 145,
	"heavy_dividend": 146,
	"orbital_furnace": 147,
	"overclocked_circuit": 148,
	"pendulum_tesla": 149,
	"railgun_ricochet": 150,
	"ricochet_canyon": 151,
	"scrap_magnetron": 152,
	"thermobaric_dunk": 153,
	# Makers
	"maker:fleet_surplus": 154,
	"maker:highdraft_roosts": 155,
	"maker:mind_glass": 156,
	"maker:moss": 157,
	"maker:redjaw": 158,
	"maker:spillway_works": 159,
	"maker:waking": 160,
	# Panels
	"cell_bracket": 161,
	"dunk_tank": 162,
	"fin_plate": 163,
	"hull_tile": 164,
	"punch_rivet": 165,
	"ram_bumper": 166,
	"range_sight": 167,
	"ratchet_collar": 168,
	"rope_spool": 169,
	"splash_skirt": 170,
	"vent_louvre": 171,
	"winch_drum": 172,
	# Relics
	"relic:arc_sling": 173,
	"relic:audit_loop": 174,
	"relic:brace_pin": 175,
	"relic:brace_spring": 176,
	"relic:brass_governor": 177,
	"relic:brass_loop": 178,
	"relic:crater_heart": 179,
	"relic:crown_cell": 180,
	"relic:deep_satchel": 181,
	"relic:double_entry": 182,
	"relic:double_spool": 183,
	"relic:drill_auger": 184,
	"relic:fan_cylinder": 185,
	"relic:fault_tap": 186,
	"relic:flare_cluster": 187,
	"relic:fuse_train": 188,
	"relic:gutter_heart": 189,
	"relic:halo_coil": 190,
	"relic:hot_barrel": 191,
	"relic:hot_breech": 192,
	"relic:hot_cylinder": 193,
	"relic:ink_heart": 194,
	"relic:jaw_spring": 195,
	"relic:kick_spring": 196,
	"relic:long_fuse": 197,
	"relic:march_lane": 198,
	"relic:maul_chain": 199,
	"relic:muzzle_heart": 200,
	"relic:oiled_flywheel": 201,
	"relic:pit_coil": 202,
	"relic:plate_hinge": 203,
	"relic:quick_fuse": 204,
	"relic:rain_heart": 205,
	"relic:rake_heart": 206,
	"relic:redjaw_cable": 207,
	"relic:redline_spring": 208,
	"relic:reserve_bobbin": 209,
	"relic:return_spring": 210,
	"relic:return_wire": 211,
	"relic:rush_wake": 212,
	"relic:second_kick": 213,
	"relic:second_plate": 214,
	"relic:siege_mortar": 215,
	"relic:slotted_rail": 216,
	"relic:spare_cable": 217,
	"relic:spare_cell": 218,
	"relic:spare_flywheel": 219,
	"relic:spare_line": 220,
	"relic:spare_spring": 221,
	"relic:storm_collar": 222,
	"relic:storm_crater": 223,
	"relic:storm_sling": 224,
	"relic:tailwind_spring": 225,
	"relic:tape_loop": 226,
	"relic:taut_cable": 227,
	"relic:thermite_dive": 228,
	"relic:thin_smoke": 229,
	"relic:twin_barrel": 230,
	"relic:twin_blink": 231,
	"relic:twin_jaw": 232,
	"relic:twin_plate": 233,
	"relic:updraft_snare": 234,
	"relic:vice_heart": 235,
	"relic:voltaic_ring": 236,
	"relic:walking_lane": 237,
	"relic:wrecking_chain": 238,
	"relic:zip_cluster": 239,
	# Hotwired parts
	"cracked_plating": 240,
	"riveted_shell": 241,
	"slack_coil": 242,
	"spark_tread": 243,
	"thin_pickings": 244,
	# Consumables
	"consumable:anchor_flare": 245,
	"consumable:cap_charge": 246,
	"consumable:duplicator_spool": 247,
	"consumable:foreman_memo": 248,
	"consumable:moss_patch": 249,
	"consumable:nitro_siphon": 250,
	"consumable:overclock_card": 251,
	"consumable:overload_fuse": 252,
	"consumable:scrap_dice": 253,
	# Attachments
	"arc_spool": 254,
	"bored_chamber": 255,
	"cooling_jacket": 256,
	"fuse_trimmer": 257,
	"light_carrier": 258,
	"rail_extension": 259,
	"slug_weight": 260,
	"tight_choke": 261,
	"wide_choke": 262,
	# Grapple changes
	"grapple_mut:det_cord": 263,
	"grapple_mut:dragnet_siphon": 264,
	"grapple_mut:hot_wire": 265,
	"grapple_mut:live_bus": 266,
	"grapple_mut:sonic_snap_sling": 267,
	"grapple_mut:tether_slam": 268,
	"grapple_mut:wrecking_flail": 269,
	# Trade pockets
	"blood_counter": 270,
	"curse_counter": 271,
	"sacrifice_counter": 272,
	"scrap_counter": 273,
	"ward_counter": 274,
	"core_counter": 275,
	"rivet_counter": 276,
	"coil_counter": 277,
	# Contracts
	"overtime_contract": 278,
	"salvage_auction": 279,
	# Belt
	"belt:pocket_belt": 280,
	# Forged parts wear a family mark plus the element and trigger stamps.
	"gen:weapon": 281,
	"gen:mobility": 282,
	"gen:defense": 283,
	"gen:utility": 284,
	"gen:charge": 285,
	"cushion_rail": 286,
	"yo_yo_reel": 287,
}


static func for_id(id: String) -> Texture2D:
	if TOOLS.has(id):
		return TOOLS[id]
	if OWN.has(id):
		return choice_tile(OWN[id], 0, Vector2i.ONE)
	if STARTERS.has(id):
		return mark(STARTERS[id])
	if ItemGen.is_generated(id):
		var recipe := ItemGen.parse(id)
		if recipe.is_empty():
			return null
		id = "gen:" + String(recipe.base)
	if not FRAMES.has(id):
		return null
	var index: int = FRAMES[id]
	var tile := AtlasTexture.new()
	tile.atlas = SHEET
	tile.region = Rect2(Vector2(index % EQUIPMENT_COLUMNS, floori(float(index) / EQUIPMENT_COLUMNS)) * TILE, Vector2.ONE * TILE)
	tile.filter_clip = true
	return tile


static func mark(frame: int) -> AtlasTexture:
	return choice_tile(MARKS, frame)


static func choice_tile(sheet: Texture2D, frame: int, grid := Vector2i(COLUMNS, ROWS)) -> AtlasTexture:
	var tile := AtlasTexture.new()
	var size := sheet.get_size() / Vector2(grid)
	tile.atlas = sheet
	tile.region = Rect2(Vector2(frame % grid.x, floori(float(frame) / grid.x)) * size, size)
	tile.filter_clip = true
	return tile
