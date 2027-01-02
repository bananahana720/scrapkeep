extends RefCounted


const RoadsideRows := preload("res://src/world/roadside_rows.gd")
const ParkLay := preload("res://src/world/park/park_lay.gd")
const IndustrialKit := preload("res://src/world/park/industrial_kit.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const ParkEvents := preload("res://src/core/park_events.gd")
const Director := preload("res://src/world/director.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const ParkLand := preload("res://src/world/park/park_land.gd")
const RisingAir := preload("res://src/world/rising_air.gd")
const Rogue := preload("res://src/combat/rogue.gd")

const SCHEMA := "scrapkeep-park/1"

const TIMES := ["dawn", "morning", "noon", "afternoon", "golden", "dusk", "night", "before_dawn"]
const ELEMENTS := ["half_pipe", "flow_line", "grind_line", "rail", "bowl", "terrace", "tunnel", "drop",
	"flooded_cavern", "elevated_line", "ledge", "crater_bowl", "sky_island", "kicker", "bank",
	"anchor_field", "ground"]
const LANDFORMS := ["slot_canyon", "arroyo", "dry_wash", "slickrock", "canal", "flume", "penstock", "pipeline",
	"dam_face", "open_pit", "tailings_bench", "headframe", "lava_tube", "adit", "shaft", "spillway_tunnel",
	"sinkhole", "cenote_pool", "flooded_shaft", "cliff_dwelling", "mesa_rim", "butte", "spire",
	"hoodoo_field", "saguaro_stand", "travertine_terrace", "horseshoe_bend", "river_canyon", "gooseneck",
	"meteor_crater", "sky_island"]
const SOCIETIES := ["none", "hohokam", "ancestral_puebloan", "mining", "dam_era", "fleet", "ancient", "net_weaver"]
const VERBS := ["roll", "pump", "grind", "launch", "drop", "swing", "glide", "lift", "bank", "slam", "cast"]
const STAMPS := ["", "wash", "channel", "ridge", "mesa", "butte", "spire", "bowl", "terrace", "crater",
	"sinkhole", "ramp", "talus_ramp", "talus_mesa", "plateau", "canopy", "catch", "lay"]
const BUDGETS := ["landform", "park_large", "hero_landmark", "detail"]
const LANDMARK_KINDS := ["dam", "penstock_tower", "headframe", "sinkhole", "sky_island", "spire"]
const LIGHTS := ["ancient_beam", ""]

const EVENT_FAMILY := {
	"flood_fill": "natural", "drain": "natural", "cave_in": "natural", "collapse": "natural",
	"impact": "natural", "flash_flood": "natural", "lightning": "natural",
	"fleet_landing": "fleet", "lift_cage": "fleet", "zipline_drop": "fleet", "machine_eruption": "ancient",
	"boiler_burst": "industrial", "reactor_blow": "industrial", "sluice_surge": "industrial",
}
const EVENT_KINDS := ["flood_fill", "drain", "cave_in", "collapse", "impact", "flash_flood", "lightning",
	"fleet_landing", "machine_eruption", "boiler_burst", "reactor_blow", "lift_cage", "zipline_drop", "sluice_surge"]
const FAMILIES := ["natural", "fleet", "ancient", "industrial"]
const LEAD_HAZARD_S := 3.0
const LEAD_GROUND_S := 5.0
const LEAD_ARRIVAL_S := 8.0
const GROUND_KINDS := ["flood_fill", "drain", "cave_in", "collapse", "impact", "flash_flood"]
const ARRIVAL_FAMILIES := ["fleet", "ancient"]
const MAX_EVENT_WATER_M := 1.2
const WATER_KINDS := ["flood_fill", "flash_flood", "drain"]
const PHASES := ["engaged", "stagger", "chunk_1", "chunk_2", "chunk_3", "broken"]
const MAX_CLOCK_TIER := 4
const VESSELS := ["drill_barge", "dropship"]

const HOME_BREAK := ["ram", "slam", "smash", "damage"]

const CONTRAPTION_KEYS := {
	"barge": ["a", "b", "size", "travel", "dwell", "offset"],
	"lift": ["at", "radius", "rise", "charge", "offset"],
	"launcher": ["style", "at", "radius", "target", "floor", "min_flight", "charge"],
	"cable": ["from", "to", "radius", "floor"],
	"valve": ["at", "door"],
	"cracked_wall": ["at", "size", "turn"],
	"thermal": ["at", "radius", "height"],
	"cinder": ["strips", "drag"],
	"glaze": ["strips", "push", "cap"],
	"sluice_valve": ["at", "lane", "charge", "price"],
	"water_tube": ["from", "heading_deg", "bore", "mouth", "lip", "lead_m", "turns", "turn_m", "tail_m",
		"rise_deg", "yaw_deg", "bend_r", "water", "grip"],
	"catch_wall": ["from", "heading_deg", "radius", "turn_deg", "lead", "height", "foot", "lean"],
}
# A rope drawn lower than this leaves the ball riding on thin air.
const ROPE_SAG_M := 2.0
# A ball has no control while a launcher throws it, so even the slowest one may be in the air only this long.
const THROW_MOST_S := 6.5
# "hoop" on a cable: what the ring at its start is made of.
const CABLE_HOOPS := ["ash"]
# "mast" on a cable: what the masts at its two ends are made of.
const CABLE_MASTS := ["iron"]
# "ends_at_walls" on a glaze: its canvas goes into the foot of a terrace that stands in its way, and never up the wall.
const CONTRAPTION_KINDS := ["barge", "lift", "launcher", "cable", "valve", "cracked_wall", "thermal", "cinder", "glaze", "sluice_valve", "water_tube", "catch_wall"]
const CONTRAPTION_RECIPES := ["", "gauge", "geyser_vent", "cannon", "trebuchet", "lift_platform", "barge", "dust_devil"]

const ACTIVITY_KINDS := ["enemy_camp", "surge_run", "ambush_altar", "cracked_cache", "hauler_bounty", "movement_course", "arena", "elite_arena", "objective_limit", "round_arena", "ambush", "scattered_marks", "hold_the_relay"]
const WEATHER_KINDS := ["clear", "monsoon", "dust_squall", "heat_shimmer", "cave_mist", "cloud_deck", "thunderstorm"]

const RECIPES := [
	"half_pipe_concrete", "slot_canyon_flow", "wash_dropin_lip",
	"canal_lip", "flume_span", "penstock_run", "pipeline_rail",
	"bench_coping", "tailings_lip", "pit_haul_ramp", "pit_haul_lane",
	"lava_tube_run", "adit_mouth", "shaft_drop", "spillway_tunnel",
	"cenote_pool", "flooded_shaft", "cavern_shell",
	"cliff_dwelling_row", "mesa_rim_ledge", "viga_pivot",
	"crater_event", "crater_ending",
	"mesa_lip_kicker", "net_deck", "floating_island",
	"landmark_dam", "landmark_penstock_tower", "landmark_headframe", "landmark_sinkhole",
	"landmark_sky_island", "landmark_spire", "landmark_ridge_gate", "landmark_top_station",
	"anchor_hoodoo", "anchor_basalt", "anchor_timber", "anchor_saguaro", "anchor_cairn",
	"ore_bin", "ore_bin_row", "timber_portal",
	"lava_wash", "lava_wash_short", "gallery_wash", "drift_wash",
	"skylight_lip", "tube_mouth_lip", "breach_lip", "miners_cap", "great_room_deck", "haulage_bed",
]
const GREYBOX := "greybox:"
const SCATTER := "scatter"
const REGISTRY_PATH := "res://assets/registry.json"

const GUARDED_SOCIETIES := ["hohokam", "ancestral_puebloan"]
const GUARDED_EVENT_KINDS := ["cave_in", "collapse", "impact", "machine_eruption", "fleet_landing", "lift_cage", "zipline_drop",
	"boiler_burst", "reactor_blow"]
const REF_PREFIX := "ref_"

# World 4 borrows the third one's Warden until its own stand.
const WORLD_ANCIENTS := {1: "reactor_relic", 2: "swarm_remnant", 3: "mind_hand", 4: "mind_hand"}
const KD0_PACKS := {6: ["crown_hands"]}
const MOUNTINGS := {
	"reactor": ["dam_face", "flume"],
	"swarm": ["headframe", "sinkhole"],
	"mind": ["under_island", "spires"],
	"glaze": ["yard"],
	"": ["yard"],
}

const DROP_IN := "drop_in"
const LANDMARK := "landmark"
const MIN_WAYMARKS := 3
const MAX_WAYMARKS := 5

const LINE_BAND := "PARK.md section 8"

const TOP_FIELDS := {
	"schema": "s", "map": "s", "size_m": "n", "time_of_day": TIMES, "spawn": "o", "play_rect": "v4",
	"landmark": "o", "waymarks": "a", "routes": "a", "park_rows": "a", "event_rows": "a",
	"home_rows": "a", "contraption_rows": "a", "weather_rows": "a", "activity_rows": "a",
}
const SPAWN_FIELDS := {"at": "v2", "heading_deg": "n"}
const HANDOVER_PAIRS := {"launch": "land", "slide": "slide", "door": "door", "drop": "drop"}
const HANDOVER_OPENS := ["warden_broken", "boss_defeated"]
const ATLAS_FIELDS := {"origin": "v2", "heading_deg": "n"}
const EXIT_FIELDS := {"kind": ["launch", "slide", "door", "drop"], "speed_cruise": "n", "opens": HANDOVER_OPENS}
const ARRIVES_FIELDS := {"kind": ["land", "slide", "door", "drop"], "speed_cruise": "n", "from": "s"}
const PARK_FIELDS := {
	"id": "s", "element": ELEMENTS, "landform": LANDFORMS, "society": SOCIETIES, "at": "v2", "y": "n?",
	"size": "v3", "yaw_deg": "n", "verb": VERBS, "ride_fact": "s", "home": "s", "recipe": "s",
	"stamp": STAMPS, "hole": "b", "budget": BUDGETS, "routes": "a", "fragment": "s",
}
# Loose stones and scrap lie on ground rows, and never where something is built. "stones_off_m" on a ground row keeps them
# off its footprint and this many metres round it. It counts to a stone's middle, so allow for half a stone.
const FITS := ["seat", "tile", "drape"]
const COVERS := ["hard", "soft", "surface"]
const CLEAR_VIEW_FIELDS := {"depth_m": "n", "half_width_m": "n"}
const WALL_FIELDS := {"radius_m": "n", "from_deg": "n", "to_deg": "n", "curl_m": "n", "height_m": "n"}
const CANOPY_FIELDS := {"y_end": "n"}
const CANOPY_OPT_NUMS := ["sag", "sag_ramp_m", "end_lip_m", "end_slope", "gap_side", "gap_at", "gap_inner", "gap_outer", "curve"]
# A landing curve (stamp "catch"): size[1] is the height of its edge; the slopes are rise over run at its foot and edge.
# A butte with this field has one all the way round instead of its slope, and may say how far it reaches in ("side_m").
const CATCH_FIELDS := {"drop": "n", "foot_slope": "n", "edge_slope": "n"}
# A round bank inside a terrace (ParkStamps.bank_rise).
const BANK_FIELDS := {"flat_m": "n", "round_m": "n", "slope": "n", "shelf": "n", "gap_from": "n", "gap_to": "n", "gap_ease": "n"}
const SMASH_PIECES := ["warp_frame", "dye_vat", "wind_screen", "rope_spool", "cloth_line", "stone_basket", "deck_kite", "wheel_cover", "cage_rope", "capstan", "bitts", "windlass", "saggar_stack", "curtain_post", "walk_rail", "drying_line", "mooring_line"]
# How far apart the two posts of a curtain of threads stand (src/world/warp_curtain.gd).
const CURTAIN_SPAN_M := 9.3
# Things to smash that stand in groups: "at" is [x, z, yaw] for each, and [x, z, yaw, y] for one that hangs. Optional:
# "after" (how many must go before the group changes something, else all), "opens" (a park row whose hole they keep
# covered), "stops_nest" (a home row), "veil" (a cloth that then falls), "tips" (a deck that then rises on its hinge, or with "stands" a tall stack that falls over and is a ramp),
# "frees" (the quest of a cage on a gallows, which then falls), "gust" (the wind then takes the rest), "yarn_to" ([x, z]), "wheel" ([x, z, yaw], the wheel they cover) and "spill"
# (each piece leaves a slick along its yaw).
const SMASH_FIELDS := {"id": "s", "piece": SMASH_PIECES, "at": "a"}
const SLICK_FIELDS := {"length_m": "n", "width_m": "n", "push": "n", "cap": "n"}
const VEIL_FIELDS := {"at": "v3", "size": "v2", "yaw_deg": "n"}
const TIP_FIELDS := {"at": "v2", "size": "v2", "yaw_deg": "n", "rise_deg": "n"}
# A worn way can have a cloth runner over it: its colour and, for whoever cannot tell the colours, its own mark.
const RUNNER_COLOURS := ["madder", "indigo", "ochre"]
const RUNNER_MARKS := ["chevron", "diamond", "bar"]
const RUNNER_FIELDS := {"colour": RUNNER_COLOURS, "mark": RUNNER_MARKS}
# Marks on the ground (ground_traces.gd): "track", a ball's track along "points"; "skid", braked to "at"; "stop", waited
# at "at" and rolled on. "yaw_deg" is the way it rolled. On cloth, only in a park with an air row (highdraft_cloth.gd):
# "dent", a mat a ball came down on; "patch", one new square on old cloth; "split_sail", a torn sail on a mast.
# Any of them can have a small thing "beside" it, at "beside_at".
const TRACE_FIELDS := {"id": "s", "kind": ["track", "skid", "stop", "scratches", "arrow", "knocks", "circle", "dent", "patch", "split_sail", "chalk"]}
const TRACE_CLOTH := ["patch", "split_sail"]
const TRACE_POINTS := ["track", "circle", "chalk"]
const TRACE_SPOT_FIELDS := {"at": "v2", "yaw_deg": "n"}
const TRACE_BESIDE_FIELDS := {
	"beside": ["crumbs", "glove", "boot_print", "grease", "hello", "punched_board"],
	"beside_at": "v2",
}
const MUSIC_LAYER_PREFIX := "layer_"
const RESCUE_FIELDS := {"id": "s", "site": "s", "at": "v2", "face": "v2", "quest": "s", "pilot": "s", "prompt": "s"}
const COUNTERWEIGHT_FIELDS := {"by": ["counterweight"], "skip": "v2", "wheel": "v2", "skip_yaw_deg": "n"}
# "car" on a cable: a tram car wedged at_m up from its foot. The named place of the double beat frees it, and then it pulls
# a ride along at this speed or faster. size: how many times as big as its model.
const CAR_FIELDS := {"beat": "s", "at_m": "n", "size": "n", "pulls": "n"}
# What lights a lip: two posts, one that leans, one beside a broken stump, one beside a signal, or one with two arms.
const LIP_LAMPS := ["pair", "leaning", "broken", "signal", "twin"]
const WEAR_FIELDS := {"id": "s", "points": "a", "width_m": "n"}
const WORKS_FIELDS := {"origin": "v2", "rows": "a"}
const WORKS_ROW_FIELDS := {"id": "s", "kind": ["haul", "track", "spill", "brine", "holes"]}
const SPILL_FIELDS := {"at": "v2", "up_deg": "n", "wall_m": "n", "notch_m": "n", "wide_m": "n", "cone_m": "n", "bend": "b"}
# See src/world/park/park_rock.gd.
const ROCK_FIELDS := {"id": "s", "box": "v4", "high_m": "n", "bed": "a", "roads": "a"}
const SUNK_FIELDS := {"id": "s", "rect": "a", "drop_m": "n"}
const SURVIVAL_FIELDS := {"id": "s", "form": ["yard", "muster", "ring"], "at": "v2"}
# A line is the park's selling rack beside its road, a gift the place of the run's first gift.
# "always" is optional on a gift: the part one of its three hooks holds for every pilot.
# "side" is optional on a line: -1 hangs the rack left of the road first, where a current pushes the ball right.
const RING_FIELDS := {"id": "s", "kind": ["line", "gift"], "at": "v2", "heading_deg": "n"}
# A park over open sky. sail: every pilot can glide here. net_y: the height of the catch net; land below it is sky,
# not ground. throw_up and throw_out: how fast the net sends a ball back, up and along its way, in m/s.
const AIR_FIELDS := {"sail": "b", "net_y": "n", "throw_up": "n", "throw_out": "n"}
# What heat does in a place, see heat_works.gd. "y" null stands it on the ground.
const HEAT_KINDS := ["fire", "pool", "melt", "gate", "draught", "lamp", "fuse", "bottle", "firing", "bubble", "eye"]
const HEAT_FIELDS := {"id": "s", "kind": HEAT_KINDS, "y": "n?"}
const HEAT_PLACE := {"at": "v2", "size": "v3", "yaw_deg": "n"}
const HEAT_KIND_FIELDS := {"melt": {"back_s": "n"}, "bubble": {"back_s": "n"}, "draught": {"push": "n", "pitch_deg": "n?", "speed": "n?"}, "fuse": {"points": "a", "opens": "s"}, "bottle": {"shots": "n"},
	"firing": {"of": "a", "every_s": "v2", "rise_s": "n", "for_s": "n"}}

const FALL_KINDS := ["ore_cart", "rail_cart", "drop_deck", "ore_bin", "shored_brow", "log_rick", "roof_slab", "shoring_set"]
const FALL_FIELDS := {"id": "s", "kind": FALL_KINDS, "at": "v2", "yaw_deg": "n"}
# Fields a falling load may add: the nest it lands on, the point it lands at, what it opens,
# how many of its holds must go, a deck's tilt and hinge height, how far logs roll, and for a roof
# the shared set of timbers it hangs on, where they stand and how high.
const FALL_OPTIONS := {"falls_on": "s", "lands": "v2", "opens": "s", "needs": "n", "tilt_deg": "n", "y": "n", "roll_m": "n", "leaves_s": "n", "via": "v2", "switch": "v2",
	"group": "s", "posts": "a", "top_m": "n"}
const APPROACH_FIELDS := {"to": "s", "smoke": "v2"}
const FAR_CARD_FIELDS := {"at": "v2", "to": "s"}
const CABLE_FIELDS := {"id": "s", "pip": "n", "to": "s", "via": "a"}
const DISTRICT_NAMES := [
	"Intake Catwalks", "Spillway Apron", "Sunken Pump Yard",
	"Weir Bobsled", "Trestle Span", "Headhouse Overlook",
]
const WORLD_DISTRICT_NAMES := {1: DISTRICT_NAMES}
const DISTRICT_FIELDS := {"id": "s", "name": "s", "rect": "v4", "grade": "s"}
const LANDMARK_FIELDS := {
	"id": "s", "kind": LANDMARK_KINDS, "at": "v2", "size": "v3", "yaw_deg": "n", "recipe": "s",
	"budget": ["hero_landmark"], "sight_top": "v3", "sight_share": "n", "beacon": "v2", "reach_m": "n",
	"warden": "o", "bay_dock": "o", "gate_slots": "a", "light": LIGHTS, "music": "s", "fragment": "s",
}
# Optional "smoke": the chimney the Warden's smoke rises from, instead of the landmark's top.
const LANDMARK_SMOKE_FIELDS := {"at": "v3", "rise_m": "n", "wind": "v3", "width": "n", "foot": "s"}
# Optional on the landmark, "goal_stops": places one can roll to on the way to the Warden, in order. The goal lamp
# shows "at" until the ball has been inside "until" ([x_min, z_min, x_max, z_max]), then the next, at the end the Warden.
# "mast": true puts the lamp on a mast beside the stop; without it only the screen shows the way.
const GOAL_STOP_FIELDS := {"at": "v2", "until": "v4"}
const WARDEN_FIELDS := {"mounting": "s", "anchor": "v3", "path": "a", "hardpoints": "n"}
const SLOT_FIELDS := {"at": "v2", "facing_deg": "n"}
const EVENT_FIELDS := {
	"id": "s", "kind": EVENT_KINDS, "family": FAMILIES, "site": "s", "trigger": "o", "weight": "n",
	"telegraph": "o", "live_s": "n", "effect": "o", "route_change": "o", "hold_clear_m": "n",
	"cooldown_s": "n", "once": "b", "music_cue": "o",
}
const TELEGRAPH_FIELDS := {"lead_s": "n", "form": "s", "on_bar": "b"}
const ROUTE_CHANGE_FIELDS := {"closes": "a", "opens": "a"}
const CUE_FIELDS := {"telegraph": "s", "land": "s"}
const HOME_FIELDS := {
	"id": "s", "enemy": "s", "site": "s", "landform": LANDFORMS, "advantage": "s", "counter": "s",
	"reinforce": "o", "break": "o", "stops_kind": "b", "dormant": "b",
}
const REINFORCE_FIELDS := {"from_tier": "n", "every_s": "n", "max_alive": "n", "pack": "s"}
const BREAK_FIELDS := {"by": HOME_BREAK, "hp": "n", "scrap": "n"}
const POST_FIELDS := {"at": "v2", "yaw_deg": "n"}
const CONTRAPTION_FIELDS := {"id": "s", "kind": CONTRAPTION_KINDS, "site": "s", "recipe": CONTRAPTION_RECIPES}
const WEATHER_FIELDS := {
	"id": "s", "kind": WEATHER_KINDS, "trigger": "o", "lead_s": "n", "live_s": "n", "gap_s": "n",
	"fog": "o", "sky": "s", "sound": "s", "event_odds": "o", "handling": "s",
}
const TROUGH_FIELDS := {
	"id": "s", "points": "a", "bend_radius_m": "n", "ease_m": "n", "lean_deg": "n", "radius_m": "n", "flat_m": "n", "arc_deg": "n", "mouth_m": "n",
	"mouth_len_m": "n", "stands_m": "n", "spans": "n", "held_spans": "n", "ground_points": "a", "low_wall_m": "n",
}
const STOPLOG_FIELDS := {"id": "s", "at": "v2", "yaw_deg": "n", "bays": "n", "pond": "a", "level": "n", "run": "a", "wrecks": "a"}
const CARRY_FIELDS := {"from": "v2", "lip": "v2", "mps": "n", "toss_mps": "n"}
const RAKE_FIELDS := {"id": "s", "at": "v2", "yaw_deg": "n", "span": "n", "rise": "n", "travel": "n", "period_s": "n", "scrap": "n", "crew": "s"}
const PIG_FIELDS := {"id": "s", "muzzle": "v2", "period_s": "n", "crew": "s", "run": "a", "rack": "v2", "rack_yaw_deg": "n"}
# A ball must neither ram a hung machine from the road nor meet the beam after it.
const HUNG_LOW_M := 7.0
const HUNG_ROOM_M := 8.0
# A magnet with a cable of its own sinks this much once its power is gone, and the cable ends at a leg of its beam.
const FEED_SAG_M := 0.8
const FEED_LEG_M := 4.0
const HUNG_SPAN_M := 24.0
# Or it hangs in the ball's way on purpose, with its feet just off the ground, and slides to where the ball comes.
const HUNG_IN_WAY_M := 2.6
const HUNG_FIELDS := {"kind": "s", "up_m": "n"}
const HUNG_LINE_FIELDS := {"id": "s", "at": "v2", "yaw_deg": "n", "span": "n", "kind": "s", "up_m": "n", "beat": "n"}
# Machines at their work, seen by whoever rolls up to them: far enough apart that one does not stand in another.
const CREW_FIELDS := {"id": "s", "kind": "s", "yaw_deg": "n", "stand": "a"}
const CREW_APART_M := 4.0
const TANK_FIELDS := {"id": "s", "run": "a"}
const DRESSING_FIELDS := {"id": "s", "model": "s", "from": "v2", "to": "v2", "lean_deg": "n"}
const TROUGH_GAP_FIELDS := {"at_m": "n", "len_m": "n", "drop_m": "n", "sags_m": "n", "sag_m": "n", "lip_m": "n", "open_wall_m": "n"}
# A still trough (flume_chute.gd) and a run of slabs that goes over (domino_run.gd).
const CHUTE_FIELDS := {
	"id": "s", "points": "a", "radius_m": "n", "flat_m": "n", "arc_deg": "n", "bend_radius_m": "n", "ease_m": "n",
	"boards": "v2", "rails": "a", "logs": "a",
}
# Stay or go (stay_place.gd): the thing a ball hits, what each step moves and which find a job then leaves in the pot,
# who comes ("from" is the place they come from) and which event rows a step calls (every_s 0 calls once).
# Optional: "stands", grey blocks that hold the pieces until a model does; "event", for a place that owns an event row:
# the first step starts it, later ones push it back, and the pot is paid still_s after it begins. Its steps may leave
# out the piece, and a step that only starts it pays "none" and needs no company. "strikes": more places for the
# storm's lightning from a step on, in a park whose storm has needles.
const STAY_FIELDS := {"id": "s", "hit": "o", "steps": "a", "company": "a", "calls": "a"}
const STAY_HIT_FIELDS := {"at": "v2", "yaw_deg": "n", "reach_m": "n", "model": "s", "scale": "n"}
const STAY_STEP_FIELDS := {"find": ["none", "common", "rare", "relic"]}
const STAY_EVENT_FIELDS := {"id": "s", "still_s": "n"}
const STAY_PIECE_FIELDS := {"move": ["rise", "unfurl"], "look": ["cloth", "steel", "disc"], "at": "v2", "size": "v3", "yaw_deg": "n", "low": "n", "high": "n"}
const STAY_COMPANY_FIELDS := {"from_step": "n", "kind": "s", "count": "n", "from": "v2", "every_s": "n"}
const STAY_CALL_FIELDS := {"from_step": "n", "event": "s", "every_s": "n"}
const STAY_STRIKE_FIELDS := {"from_step": "n", "at": "v2"}
const STAY_STAND_FIELDS := {"at": "v2", "size": "v3"}
const STAY_MAX_STEPS := 3
const STAY_MIN_EVERY_S := 10.0
# Some jobs wake the Warden (warden_release.gd). release: how many jobs it takes, where the Warden hangs, the yard
# ([x, z, width, length] from its low corner) that a ball has to be in for it to come down, and how long that takes.
# A job row: its ways, any of which finishes it, what it pays, and the outlet it sets running ("at" is the mouth,
# "size" the fall below it). A way names a piece to break, a valve, an activity, or a line to cross
# ("from" and "to" lie on the floor of the channel, "high_m" is how high above it still counts).
const RELEASE_FIELDS := {"need": "n", "hang": "v3", "down_s": "n", "yard": "v4"}
const JOB_FIELDS := {"id": "s", "ways": "a", "outlet": "o", "pays": ["none", "panel"]}
const JOB_WAY_FIELDS := {
	"break": {"on": "s", "id": "s"}, "valve": {"on": "s", "id": "s"}, "activity": {"on": "s", "id": "s"},
	"pass": {"on": "s", "from": "v3", "to": "v3", "high_m": "n"},
}
const JOB_OUTLET_FIELDS := {"at": "v3", "size": "v3", "yaw_deg": "n"}
const RELEASE_MIN_HANG_M := 30.0
const DOMINO_FIELDS := {
	"id": "s", "slabs": "a", "first_s": "n", "quicken": "n", "ram_mps": "v2", "pace": "v2", "ramp_deg": "n",
	"wedge": "v3", "wedge_reach_m": "v2", "stay_m": "n",
}
const RAMP_MAX_DEG := 22.0
const FOG_FIELDS := {"density": "n", "color": "s"}
const ACTIVITY_FIELDS := {"id": "s", "activity": ACTIVITY_KINDS, "site": "s", "at": "v2", "pack": "a", "pay": "o"}
const ROUTE_FIELDS := {"id": "s", "from": "s", "to": "s", "via": "a"}

static var _registry_ids: Dictionary = {}
static var _registry_read := false
static var _registry_lock := Mutex.new()


static func map_stage(stages = ParkDefs) -> Dictionary:
	var out := {}
	for row in _every(stages):
		out[String(row["map"])] = int(row["stage"])
	out["park_test"] = 1
	out["park_pit_falls"] = 3
	return out


# A park is checked and baked before any run reaches it.
static func _every(stages) -> Array:
	return ParkDefs.ALL if stages == ParkDefs else stages.DEFS


static func stage_context(map_id: String, stages = ParkDefs) -> Dictionary:
	var stage := int(map_stage(stages).get(map_id, 0))
	if stage == 0:
		return {}
	var every := _every(stages)
	var world := int(every[stage - 1]["world"])
	var packs := []
	for row in every:
		if int(row["world"]) != world:
			continue
		for pack in row["packs"]:
			if not packs.has(pack["id"]):
				packs.append(pack["id"])
		if not packs.has(row["elite"]["id"]):
			packs.append(row["elite"]["id"])
		for pack in KD0_PACKS.get(int(row["stage"]), []):
			if not packs.has(pack):
				packs.append(pack)
	if WORLD_ANCIENTS.has(world):
		packs.append(WORLD_ANCIENTS[world])
	return {"stage": stage, "world": world, "warden_family": every[stage - 1].get("warden_family", ""), "packs": packs,
		"conduits": int(LockRows.row(map_id).get("conduits", 0)),
		"solid_edge_kits": bool(LockRows.row(map_id).get("solid_edge_kits", false))}


static func read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"data": {}, "errors": [_error("file", "parse", "no file at " + path)]}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return {"data": {}, "errors": [_error("file", "parse", path + " is not a JSON object")]}
	return {"data": parsed, "errors": []}


# Parks are read on several threads, and Godot 4.7.2 crashes when two of them run the same operator on an untyped
# value for the first time. The rows of a plan are untyped throughout, so one plan is checked at a time.
static var _checking := Mutex.new()


static func load_park(path: String, ctx: Dictionary = {}) -> Dictionary:
	var read := read_file(path)
	if not (read["errors"] as Array).is_empty():
		return read
	_checking.lock()
	var errors := validate(read["data"], ctx)
	_checking.unlock()
	return {"data": read["data"], "errors": errors}


static func describe(errors: Array) -> String:
	var lines := PackedStringArray()
	for e in errors:
		lines.append("%s [%s] %s" % [e["id"], e["rule"], e["detail"]])
	return "; ".join(lines)


static func validate(park: Dictionary, ctx: Dictionary = {}) -> Array:
	var out := []
	if not _fields(out, "park", park, TOP_FIELDS):
		return out
	if park["schema"] != SCHEMA:
		_add(out, "schema", "enum", "schema is %s, expected %s" % [park["schema"], SCHEMA])
	if ctx.is_empty():
		ctx = stage_context(park["map"])
	if ctx.is_empty():
		_add(out, "map", "reference", "no stage row for map " + str(park["map"]))
	_fields(out, "spawn", park["spawn"], SPAWN_FIELDS)
	for key in ["atlas", "exit", "arrives"]:
		if park.has(key):
			_fields(out, key, park[key], {"atlas": ATLAS_FIELDS, "exit": EXIT_FIELDS, "arrives": ARRIVES_FIELDS}[key])

	var rows := _rows(out, park, "park_rows", PARK_FIELDS)
	var events := _rows(out, park, "event_rows", EVENT_FIELDS)
	var homes := _rows(out, park, "home_rows", HOME_FIELDS)
	var contraptions := _rows(out, park, "contraption_rows", CONTRAPTION_FIELDS)
	var weather := _rows(out, park, "weather_rows", WEATHER_FIELDS)
	var activities := _rows(out, park, "activity_rows", ACTIVITY_FIELDS)
	var routes := _rows(out, park, "routes", ROUTE_FIELDS)
	var rescues := _rows(out, park, "rescue_rows", RESCUE_FIELDS) if park.has("rescue_rows") else {}
	if park.has("survival_rows"):
		_rows(out, park, "survival_rows", SURVIVAL_FIELDS)
	if park.has("ring_rows"):
		_rows(out, park, "ring_rows", RING_FIELDS)
		for row in park["ring_rows"]:
			if row is Dictionary and row.has("always") and not (row.get("kind") == "gift" and row["always"] is String):
				_add(out, String(row.get("id", "ring_rows")), "ring_always", "only a gift names a part it always holds")
			if row is Dictionary and row.has("side") and not (row.get("kind") == "line" and (row["side"] is int or row["side"] is float) and absf(row["side"]) == 1.0):
				_add(out, String(row.get("id", "ring_rows")), "ring_side", "only a line names the side its rack hangs on, 1 or -1")
	if park.has("trace_rows"):
		var traces := _rows(out, park, "trace_rows", TRACE_FIELDS)
		for id in traces:
			_trace_row(out, id, traces[id])
			if traces[id]["kind"] in TRACE_CLOTH and not park.has("air"):
				_add(out, id, "cloth", "a %s hangs on cloth, and only a park with an air row has any" % traces[id]["kind"])
	if park.has("smash_rows"):
		var groups := _rows(out, park, "smash_rows", SMASH_FIELDS)
		for id in groups:
			_smash_row(out, id, groups[id], rows, homes, rescues)
	if park.has("air"):
		_fields(out, "air", park["air"], AIR_FIELDS)
	if park.has("far_rooms"):
		_fields(out, "park", park, {"far_rooms": "b"})
	for flag: String in ["wall_stands", "road_stones"]:
		if park.has(flag):
			_fields(out, "park", park, {flag: "b"})
	if park.has("fall_rows"):
		_fall_rows(out, park, homes)
	if park.has("outer_places"):
		_fields(out, "park", park, {"outer_places": "n"})
	if park.has("rib_detour_m"):
		_fields(out, "park", park, {"rib_detour_m": "n"})
	if park.has("wear_rows"):
		var lanes := _rows(out, park, "wear_rows", WEAR_FIELDS)
		for id in lanes:
			_wear_row(out, id, lanes[id])
	if park.has("heat_rows"):
		_heat_rows(out, _rows(out, park, "heat_rows", HEAT_FIELDS))
	if park.has("works") and _fields(out, "works", park["works"], WORKS_FIELDS):
		var works := _rows(out, park["works"], "rows", WORKS_ROW_FIELDS)
		for id in works:
			_works_row(out, id, works[id])
	if park.has("spill_rows"):
		_rows(out, park, "spill_rows", SPILL_FIELDS)
	if park.has("way_rows") or park.has("land_rows"):
		out.append_array(land_errors(park))
	if park.has("rock_rows"):
		var blocks := _rows(out, park, "rock_rows", ROCK_FIELDS)
		for id in blocks:
			_rock_row(out, id, blocks[id], rows)
	if park.has("sunk_rows"):
		var sunk := _rows(out, park, "sunk_rows", SUNK_FIELDS)
		for id in sunk:
			_sunk_row(out, id, sunk[id])
	var troughs := _rows(out, park, "trough_rows", TROUGH_FIELDS) if park.has("trough_rows") else {}
	for id in troughs:
		_trough_row(out, id, troughs[id])
	var walls := _rows(out, park, "stoplog_rows", STOPLOG_FIELDS) if park.has("stoplog_rows") else {}
	for id in walls:
		_stoplog_row(out, id, walls[id], homes)
	var rakes := _rows(out, park, "rake_rows", RAKE_FIELDS) if park.has("rake_rows") else {}
	for id in rakes:
		if float(rakes[id]["period_s"]) <= 0.0 or float(rakes[id]["travel"]) * 2.0 >= float(rakes[id]["span"]):
			_add(out, id, "range", "the magnet needs a period above 0 and a beam longer than its travel")
		if rakes[id].has("hangs") and _fields(out, id, rakes[id]["hangs"], HUNG_FIELDS) \
				and (float(rakes[id]["hangs"]["up_m"]) < HUNG_LOW_M or float(rakes[id]["hangs"]["up_m"]) > float(rakes[id]["rise"]) - HUNG_ROOM_M):
			_add(out, id, "range", "the machine hangs %d m up or more, and %d m or more under the beam" % [HUNG_LOW_M, HUNG_ROOM_M])
		if "feed" in rakes[id]:
			_feed_line(out, id, rakes[id])
	var pigs := _rows(out, park, "pig_rows", PIG_FIELDS) if park.has("pig_rows") else {}
	for id in pigs:
		if float(pigs[id]["period_s"]) <= 0.0:
			_add(out, id, "range", "the machine needs a period above 0")
		if pigs[id].has("perch"):
			_fields(out, id, pigs[id]["perch"], HUNG_FIELDS)
		_run_points(out, id, pigs[id]["run"])
	var lines := _rows(out, park, "hung_rows", HUNG_LINE_FIELDS) if park.has("hung_rows") else {}
	for id in lines:
		var slides = lines[id].get("slides", 0.0)
		if not _is_num(slides) or float(slides) < 0.0 or float(slides) * 2.0 + HUNG_ROOM_M > float(lines[id]["span"]):
			_add(out, id, "range", "slides is how far the machine runs to either side, %d m clear of both posts together" % HUNG_ROOM_M)
		elif float(slides) > 0.0 and float(lines[id]["up_m"]) > HUNG_IN_WAY_M:
			_add(out, id, "range", "a machine that slides into the ball's way hangs %.1f m up or less" % HUNG_IN_WAY_M)
		elif (float(slides) <= 0.0 and float(lines[id]["up_m"]) < HUNG_LOW_M) or float(lines[id]["span"]) < HUNG_SPAN_M:
			_add(out, id, "range", "the machine hangs %d m up or more, between posts %d m apart or more" % [HUNG_LOW_M, HUNG_SPAN_M])
	var crews := _rows(out, park, "crew_rows", CREW_FIELDS) if park.has("crew_rows") else {}
	for id in crews:
		var stand: Array = crews[id]["stand"]
		if stand.is_empty() or not stand.all(func(p): return _is_vec(p, 2)):
			_add(out, id, "points", "stand must be one or more [x, z] points")
			continue
		for i in range(1, stand.size()):
			if Vector2(stand[i][0], stand[i][1]).distance_to(Vector2(stand[i - 1][0], stand[i - 1][1])) < CREW_APART_M:
				_add(out, id, "range", "the machines stand %d m apart or more" % CREW_APART_M)
	for id in rescues:
		var holder := String(rescues[id].get("quiet_until", ""))
		if holder != "" and not (rakes.has(holder) and rakes[holder].has("hangs")) and not (pigs.has(holder) and pigs[holder].has("perch")) and not lines.has(holder):
			_add(out, id, "refs", "quiet_until %s holds no machine in the air" % holder)
	var dressings := _rows(out, park, "dressing_rows", DRESSING_FIELDS) if park.has("dressing_rows") else {}
	for id in dressings:
		if not ResourceLoader.exists("res://assets/models/%s.glb" % String(dressings[id]["model"])):
			_add(out, id, "reference", "no model %s" % dressings[id]["model"])
	var tanks := _rows(out, park, "tank_rows", TANK_FIELDS) if park.has("tank_rows") else {}
	for id in tanks:
		_run_points(out, id, tanks[id]["run"])
	if park.has("chute_rows"):
		var chutes := _rows(out, park, "chute_rows", CHUTE_FIELDS)
		for id in chutes:
			_chute_row(out, id, chutes[id])
	if park.has("domino_rows"):
		var dominoes := _rows(out, park, "domino_rows", DOMINO_FIELDS)
		for id in dominoes:
			_domino_row(out, id, dominoes[id], homes)
	var stays := _rows(out, park, "stay_rows", STAY_FIELDS) if park.has("stay_rows") else {}
	for id in stays:
		_stay_row(out, id, stays[id], events, String(park["map"]))
	if stays.size() > 1:
		_add(out, "stay_rows", "range", "a park has one place to stay, not %d" % stays.size())
	if park.has("approach"):
		_approach(out, park["approach"], park["play_rect"])
	if park.has("cable_rows"):
		_cable_rows(out, park, homes, ctx)
	if park.has("district_rows"):
		_district_rows(out, park, ctx)

	var landmark: Dictionary = park["landmark"]
	_landmark(out, landmark, ctx)
	if park.has("release") or park.has("job_rows"):
		_release(out, park, contraptions, activities)

	var places := {DROP_IN: true, LANDMARK: true}
	for id in rows:
		places[id] = true
	for id in activities:
		places[id] = true

	_waymarks(out, park["waymarks"], places)
	var roads := {}
	for id in routes:
		var route: Dictionary = routes[id]
		var road := [route["from"], route["to"], route["via"]]
		if roads.has(road):
			_add(out, id, "same_road", "route %s runs the same road as %s" % [id, roads[road]])
		else:
			roads[road] = id
		for end in ["from", "to"]:
			if not places.has(route[end]):
				_add(out, id, "reference", "route %s %s does not resolve" % [end, route[end]])
		for via in route["via"]:
			if not rows.has(via):
				_add(out, id, "reference", "route via %s is no park row" % via)

	for id in rows:
		_park_row(out, id, rows[id], homes, routes, events, bool(ctx.get("solid_edge_kits", false)))
	var has_needles := false
	for id in events:
		_event_row(out, id, events[id], rows, homes, routes, activities.merged(stays))
		var event: Dictionary = events[id]
		if event.effect.has("needles"):
			var points = event.effect.needles
			if event.kind != "lightning" or not points is Array or points.is_empty() or not points.all(func(point): return _is_vec(point, 2)):
				_add(out, id, "needles", "needles require a lightning event and a list of ground positions")
			else:
				has_needles = true
		for thrower in event.effect.get("rests_on", []):
			if not event.effect.has("needles") or not contraptions.has(thrower) or contraptions[thrower]["kind"] != "launcher":
				_add(out, id, "rests_on", "a storm with needles rests while a ball flies from a launcher, not %s" % str(thrower))
	if landmark.get("warden") is Dictionary and landmark.warden.has("strike_relay"):
		var hand: Dictionary = landmark.warden
		var path = hand.get("path")
		if not hand.strike_relay is bool or (hand.strike_relay and (not has_needles or hand.get("mounting") != "spires" \
				or not hand.get("harpoon_anchor", false) or not path is Array or path.size() != 3 \
				or not path.all(func(point): return _is_vec(point, 3)) or path[0] != hand.get("anchor"))):
			_add(out, "landmark", "strike_relay", "a lightning relay needs needles and three perches starting at the anchor")
	if landmark.get("warden") is Dictionary and landmark.warden.has("falls") \
			and (not landmark.warden.falls is bool or landmark.warden.get("mounting") != "spires"):
		_add(out, "landmark", "falls", "falls is true or false, and only a hand on spires has posts to fall from")
	for id in homes:
		_home_row(out, id, homes[id], rows, ctx)
	for id in contraptions:
		var row: Dictionary = contraptions[id]
		if row.has("wants") and (row.kind != "launcher" or row.wants not in ["strike", "strike_once"] or not has_needles):
			_add(out, id, "wants", "a strike launcher needs a lightning event with needles")
		_site(out, id, row, rows)
		if row.has("finish") and not IndustrialKit.FINISHES.has(row.finish):
			_add(out, id, "finish", "unknown machinery finish")
		var wrong := carries_wrong(row)
		if wrong != "":
			_add(out, id, "carries_s", wrong)
		if row.has("sag_m") and not (row["kind"] == "cable" and _is_num(row["sag_m"]) and float(row["sag_m"]) >= 0.0 and float(row["sag_m"]) <= ROPE_SAG_M):
			_add(out, id, "sag", "sag_m draws a cable as a steel rope that hangs 0 to %s m" % ROPE_SAG_M)
		if row.has("hoop") and not (row["kind"] == "cable" and row["hoop"] in CABLE_HOOPS):
			_add(out, id, "hoop", "only a cable has a hoop, made of one of %s" % str(CABLE_HOOPS))
		if row.has("mast") and not (row["kind"] == "cable" and row["mast"] in CABLE_MASTS):
			_add(out, id, "mast", "only a cable has masts, made of one of %s" % str(CABLE_MASTS))
		if row.has("ends_at_walls") and not (row["kind"] == "glaze" and row["ends_at_walls"] is bool):
			_add(out, id, "ends_at_walls", "only the canvas of a glaze ends at walls")
		for key in CONTRAPTION_KEYS[row["kind"]]:
			if not row.has(key):
				_add(out, id, "missing", "%s contraption needs %s" % [row["kind"], key])
		var thrown_s := throw_s(row)
		if thrown_s > THROW_MOST_S:
			_add(out, id, "flight", "a slow ball hangs in the air for %.1f s, at most %.1f s: raise floor" % [thrown_s, THROW_MOST_S])
		if row.has("car"):
			if row["kind"] != "cable":
				_add(out, id, "car", "only a cable carries a tram car")
			elif _fields(out, id, row["car"], CAR_FIELDS) and row.has("floor") and float(row["car"]["pulls"]) < float(row["floor"]):
				_add(out, id, "value", "the car pulls slower than the cable carries anyway")
	for id in weather:
		_weather_row(out, id, weather[id], events)
	for id in activities:
		_site(out, id, activities[id], rows)
		_activity_pack(out, id, activities[id])
		if activities[id].has("trough"):
			if not troughs.has(activities[id]["trough"]):
				_add(out, id, "reference", "trough %s is no trough row" % str(activities[id]["trough"]))
		elif activities[id]["activity"] == "surge_run" and not routes.has(activities[id].get("route")):
			_add(out, id, "reference", "a surge_run names a park route, not %s" % str(activities[id].get("route")))
		if activities[id].has("face") and not (_typed(activities[id]["face"], "v2") and _v2_len(activities[id]["face"]) > 0.0):
			_add(out, id, "type", "face %s is not a nonzero [x, z]" % str(activities[id]["face"]))
		if "doorless" in activities[id] and (not activities[id]["doorless"] is bool or not activities[id]["doorless"] or activities[id]["activity"] == "cracked_cache"):
			_add(out, id, "type", "doorless is for a thing out in the open, and a cracked_cache has a wall")
		if activities[id].has("bar") and not (activities[id]["activity"] == "cracked_cache" and activities[id]["bar"] in ["blazing"]):
			_add(out, id, "type", "bar %s is not blazing on a cracked_cache" % str(activities[id]["bar"]))
		if activities[id].has("extra") and activities[id]["extra"] != "card_2":
			_add(out, id, "type", "extra %s is not card_2" % str(activities[id]["extra"]))
		if activities[id].has("alts"):
			_activity_alts(out, id, activities[id])
	for id in rescues:
		_site(out, id, rescues[id], rows)
		if rescues[id].has("by"):
			_counterweight(out, id, rescues[id])
		if String(rescues[id]["quest"]) == "":
			_add(out, id, "missing", "a rescue names its quest")
		if rescues[id].has("hang") and not _is_vec(rescues[id]["hang"], 3):
			_add(out, id, "type", "hang is [x, y, z] from the cage's place, in the way it faces")
		var pilot := String(rescues[id]["pilot"])
		if pilot != "" and ClassDef.by_id(pilot) == null:
			_add(out, id, "reference", "pilot %s is no class id" % pilot)
	return out


# How long a launcher throws a ball that rolls in with no speed of its own, as RideRail.arc works it out. 0 for any other row.
static func throw_s(row: Dictionary) -> float:
	var target: Variant = row.get("target")
	var pace: Variant = row.get("floor")
	var least: Variant = row.get("min_flight")
	if row["kind"] != "launcher" or not (_is_vec(row.get("at"), 2) and _is_vec(target, 3) and _is_num(pace) and _is_num(least)):
		return 0.0
	var from: Array = row["at"]
	var to: Array = target
	var start := PackedFloat32Array(from)
	var end := PackedFloat32Array(to)
	var slowest: float = pace
	var least_s: float = least
	var flat := Vector2(start[0], start[1]).distance_to(Vector2(end[0], end[2]))
	return maxf(flat / maxf(0.5, slowest), least_s)


static func carries_wrong(row: Dictionary) -> String:
	var least := RisingAir.UNTOUCHED_S + RisingAir.SIGN_S
	if not row.has("carries_s") or (row["kind"] == "thermal" and _is_num(row["carries_s"]) and row["carries_s"] >= least):
		return ""
	return "only rising air has carries_s, a number of at least %.0f" % least


# One rope over one wheel: the skip and the cage hang a wheel's width apart with the wheel between them.
static func _counterweight(out: Array, id: String, row: Dictionary) -> void:
	if not _fields(out, id, row, COUNTERWEIGHT_FIELDS):
		return
	var cage := Vector2(row["at"][0], row["at"][1])
	var skip := Vector2(row["skip"][0], row["skip"][1])
	var apart := cage.distance_to(skip)
	if apart < 5.4 or apart > 6.5:
		_add(out, id, "value", "skip and cage are %.1f m apart, a 5 m wheel wants 5.4 to 6.5" % apart)
	if Vector2(row["wheel"][0], row["wheel"][1]).distance_to((cage + skip) * 0.5) > 0.5:
		_add(out, id, "value", "the wheel is not between the skip and the cage")


static func pilot_classes() -> Dictionary[String, String]:
	var ids: Dictionary[String, String] = {}
	for pilot in ClassDef.all():
		ids[pilot.motif] = pilot.id
	return ids


static func validate_lines(lines: Dictionary, park: Dictionary) -> Array:
	var out := []
	if not _fields(out, "lines", lines, {"map": "s", "stage": "n", "pilots": "o", "floor": "o"}):
		return out
	if lines["map"] != park.get("map"):
		_add(out, "map", "reference", "lines are for %s, park is %s" % [lines["map"], park.get("map")])
	var waymarks: Array = park.get("waymarks", [])
	var classes := pilot_classes()
	for pilot in classes:
		if not lines["pilots"].has(pilot):
			_add(out, pilot, "missing", "no line for pilot " + pilot)
	for pilot in lines["pilots"]:
		if not classes.has(pilot):
			_add(out, pilot, "enum", "no pilot named " + str(pilot))
			continue
		var line = lines["pilots"][pilot]
		if not line is Dictionary or not _fields(out, pilot, line, {"waypoints": "a", "bar": "o"}):
			continue
		_line_path(out, pilot, line["waypoints"], waymarks)
		var bar: Dictionary = line["bar"]
		if not _fields(out, pilot, bar, {"band": "s", "airborne_share": "v2"}):
			continue
		if bar["band"] != LINE_BAND:
			_add(out, pilot, "line", "bar.band is %s, expected %s" % [bar["band"], LINE_BAND])
	if _fields(out, "floor", lines["floor"], {"waypoints": "a"}):
		_line_path(out, "floor", lines["floor"]["waypoints"], waymarks)
		if lines["floor"].has("scrap") and _fields(out, "floor.scrap", lines["floor"]["scrap"], {"spacing_m": "n", "phrase": "n", "rest": "n"}):
			var scrap: Dictionary = lines["floor"]["scrap"]
			var whole := float(scrap["phrase"]) == floorf(float(scrap["phrase"])) and float(scrap["rest"]) == floorf(float(scrap["rest"]))
			if float(scrap["spacing_m"]) <= 0.0 or float(scrap["phrase"]) < 1.0 or float(scrap["rest"]) < 0.0 or not whole:
				_add(out, "floor.scrap", "range", "spacing_m must be over 0, phrase a whole number from 1 and rest a whole number from 0")
			if scrap.has("roadside") and not RoadsideRows.ROWS.has(scrap["roadside"]):
				_add(out, "floor.scrap", "reference", "no roadside named " + str(scrap["roadside"]))
			if scrap.has("waypoints") and _fields(out, "floor.scrap", scrap, {"waypoints": "a"}):
				_line_ends(out, "floor.scrap", scrap["waypoints"])
				for point: Variant in scrap["waypoints"]:
					if not _is_vec(point, 2) and not (point is String and waymarks.has(point)):
						_add(out, "floor.scrap", "type", "waypoint %s is neither a waymark id nor [x, z]" % str(point))
	return out


static func _line_path(out: Array, id: String, waypoints: Array, waymarks: Array) -> void:
	var named := []
	for point in waypoints:
		if point is String:
			named.append(point)
			if not waymarks.has(point):
				_add(out, id, "reference", "waypoint %s is no waymark" % point)
		elif not _is_vec(point, 2):
			_add(out, id, "type", "waypoint %s is neither a waymark id nor [x, z]" % str(point))
	_line_ends(out, id, waypoints)
	if named != waymarks:
		_add(out, id, "line", "line names %s, the waymarks in order are %s" % [str(named), str(waymarks)])


static func _line_ends(out: Array, id: String, waypoints: Array) -> void:
	if waypoints.is_empty() or str(waypoints[0]) != DROP_IN:
		_add(out, id, "line", "line does not start at " + DROP_IN)
	if waypoints.is_empty() or str(waypoints[-1]) != LANDMARK:
		_add(out, id, "line", "line does not end at " + LANDMARK)


static func _landmark(out: Array, landmark: Dictionary, ctx: Dictionary) -> void:
	var id := str(landmark.get("id", "landmark"))
	if not _fields(out, id, landmark, LANDMARK_FIELDS):
		return
	_recipe(out, id, landmark["recipe"])
	if _fields(out, id, landmark["warden"], WARDEN_FIELDS) and not ctx.is_empty():
		var family: String = ctx["warden_family"]
		if not MOUNTINGS.get(family, []).has(landmark["warden"]["mounting"]):
			_add(out, id, "mounting", "%s is not a mounting of %s (%s)" % [landmark["warden"]["mounting"], family,
				str(MOUNTINGS.get(family, []))])
	if landmark.has("start_high_m") and not (_is_num(landmark["start_high_m"]) and float(landmark["start_high_m"]) > 0.0):
		_add(out, id, "start_high_m", "how high a ball may be and still start the fight is a number of metres over 0")
	if landmark.has("smoke"):
		_fields(out, id, landmark["smoke"], LANDMARK_SMOKE_FIELDS)
	_fields(out, id, landmark["bay_dock"], SLOT_FIELDS)
	for slot in landmark["gate_slots"]:
		if not slot is Dictionary:
			_add(out, id, "type", "gate slot is not an object")
		else:
			_fields(out, id, slot, SLOT_FIELDS)
	var stops = landmark.get("goal_stops", [])
	if not stops is Array:
		_add(out, id, "type", "goal_stops is not a list")
		return
	for stop in stops:
		if not _fields(out, id, stop, GOAL_STOP_FIELDS):
			continue
		if stop.has("mast") and not stop["mast"] is bool:
			_add(out, id, "type", "goal_stops.mast %s is not true or false" % str(stop["mast"]))
		if float(stop["until"][0]) >= float(stop["until"][2]) or float(stop["until"][1]) >= float(stop["until"][3]):
			_add(out, id, "goal_stops", "until %s must be [x_min, z_min, x_max, z_max]" % str(stop["until"]))


static func _waymarks(out: Array, waymarks: Array, places: Dictionary) -> void:
	if waymarks.size() < MIN_WAYMARKS or waymarks.size() > MAX_WAYMARKS:
		_add(out, "waymarks", "waymarks", "%d waymarks, expected %d to %d" % [waymarks.size(), MIN_WAYMARKS, MAX_WAYMARKS])
	if waymarks.is_empty() or waymarks[0] != DROP_IN or waymarks[-1] != LANDMARK:
		_add(out, "waymarks", "waymarks", "waymarks must run from %s to %s" % [DROP_IN, LANDMARK])
	var seen := {}
	for w in waymarks:
		if not places.has(w):
			_add(out, "waymarks", "reference", "waymark %s does not resolve" % str(w))
		if seen.has(w):
			_add(out, "waymarks", "duplicate", "waymark %s repeats" % str(w))
		seen[w] = true


static func _trace_row(out: Array, id: String, row: Dictionary) -> void:
	if row["kind"] in TRACE_POINTS:
		if _fields(out, id, row, {"points": "a"}):
			_line_points(out, id, row["points"])
	else:
		_fields(out, id, row, TRACE_SPOT_FIELDS)
	if row.has("beside") or row.has("beside_at"):
		_fields(out, id, row, TRACE_BESIDE_FIELDS)


static func _line_points(out: Array, id: String, points: Array) -> void:
	if points.size() < 2 or not points.all(func(p): return _is_vec(p, 2)):
		_add(out, id, "points", "points must be two or more [x, z] pairs")


static func _wear_row(out: Array, id: String, row: Dictionary) -> void:
	_line_points(out, id, row["points"])
	if float(row["width_m"]) <= 0.0:
		_add(out, id, "width", "width_m %s must be above 0" % str(row["width_m"]))
	if row.has("runner"):
		_fields(out, id, row["runner"], RUNNER_FIELDS)


static func land_errors(park: Dictionary) -> Array:
	var out := []
	var ways := _rows(out, park, "way_rows", ParkLand.WAY_FIELDS) if park.has("way_rows") else {}
	for id in ways:
		_way_points(out, id, ways[id]["points"], [3, 4])
	var land := _rows(out, park, "land_rows", {"id": "s", "op": ParkLand.OPS.keys()}) if park.has("land_rows") else {}
	for id in land:
		var row: Dictionary = land[id]
		if not _fields(out, id, row, ParkLand.OPS[row["op"]]):
			continue
		if row["op"] == "road" and row.has("way") == row.has("points"):
			_add(out, id, "points", "a road follows a way or its own points, one of the two")
		elif row.has("points"):
			_way_points(out, id, row["points"], [3])
		if row.has("way") and not ways.has(row["way"]):
			_add(out, id, "reference", "%s is no way row" % str(row["way"]))
		for key in ["soft_m", "over_m", "radius_m", "half_m", "every"]:
			if row.has(key) and not (_is_num(row[key]) and float(row[key]) > 0.0):
				_add(out, id, "range", "%s %s must be above 0" % [key, str(row[key])])
	return out


static func _way_points(out: Array, id: String, points, sizes: Array) -> void:
	if not points is Array or points.size() < 2 or not points.all(func(p): return sizes.any(func(n): return _is_vec(p, n))):
		_add(out, id, "points", "points must be two or more [x, z, y], and a way's may add a speed")
		return
	if not points.all(func(p): return p.size() == points[0].size()):
		_add(out, id, "points", "every point of a way has the same numbers")


static func _rock_row(out: Array, id: String, row: Dictionary, places: Dictionary) -> void:
	if float(row["box"][2]) <= float(row["box"][0]) or float(row["box"][3]) <= float(row["box"][1]) or float(row["high_m"]) <= 0.0:
		_add(out, id, "box", "box must be [x0, z0, x1, z1] with room between, and high_m above 0")
	if row["bed"].size() != 2 or not row["bed"].all(func(end): return _is_vec(end, 2)) or float(row["bed"][0][0]) == float(row["bed"][1][0]):
		_add(out, id, "bed", "bed must be two different [z, y] places")
	if not _is_num(row.get("ride_m", 0)):
		_add(out, id, "type", "ride_m %s is not a number" % str(row["ride_m"]))
	for road in row["roads"]:
		if not road is Dictionary or not _is_num(road.get("half_m")) or float(road["half_m"]) <= 0.0:
			_add(out, id, "road", "every road needs a half_m above 0")
			continue
		var by_rows: bool = road.get("rows") is Array
		var line: Array = road["rows"] if by_rows else (road["points"] if road.get("points") is Array else [])
		if line.size() < 2 or not line.all(func(p): return places.has(p) if by_rows else _is_vec(p, 2)):
			_add(out, id, "road", "a road runs along two or more park rows or [x, z] points")
	for key in ["rooms", "sides"]:
		for room in row.get(key, []):
			if not room is Dictionary or not _is_vec(room.get("at"), 2) or not _is_num(room.get("r")) or float(room["r"]) <= 0.0:
				_add(out, id, "room", "%s need at [x, z] and r above 0" % key)
	for niche in row.get("niches", []):
		if not niche is Dictionary or not _is_num(niche.get("half_m")) or float(niche["half_m"]) <= 0.0 \
				or not niche.get("points") is Array or niche["points"].size() < 2 or not niche["points"].all(func(p): return _is_vec(p, 2)):
			_add(out, id, "niche", "a niche needs two or more [x, z] points and a half_m above 0")


static func _works_row(out: Array, id: String, row: Dictionary) -> void:
	if row["kind"] in ["haul", "track"]:
		var points = row.get("points")
		if not points is Array or points.size() < 2 or not points.all(func(p): return _is_vec(p, 2)):
			_add(out, id, "points", "points must be two or more [x, z] pairs")
		if row["kind"] == "haul" and not (_is_num(row.get("width_m")) and float(row["width_m"]) > 0.0):
			_add(out, id, "width", "a haul road needs a width_m above 0")
	elif not _is_vec(row.get("at"), 2) or not _is_vec(row.get("size"), 2) or minf(row["size"][0], row["size"][1]) <= 0.0:
		_add(out, id, "size", "%s needs at [x, z] and a size [x, z] above 0" % row["kind"])


static func _sunk_row(out: Array, id: String, row: Dictionary) -> void:
	if not _is_vec(row["rect"], 4) or float(row["rect"][2]) <= 0.0 or float(row["rect"][3]) <= 0.0:
		_add(out, id, "rect", "rect must be [x, z, width, depth] with both sizes above 0")
	if float(row["drop_m"]) <= 0.0:
		_add(out, id, "drop", "drop_m %s must be above 0" % str(row["drop_m"]))


static func _feed_line(out: Array, id: String, row: Dictionary) -> void:
	var line: Array = row["feed"] if row["feed"] is Array else []
	if line.size() < 2 or not line.all(func(p: Variant) -> bool: return _is_vec(p, 2)):
		_add(out, id, "points", "feed must be two or more [x, z] points, from the engine to a leg of the beam")
		return
	var end := Vector2(line[-1][0], line[-1][1])
	var half := Vector2.from_angle(-deg_to_rad(float(row["yaw_deg"]))) * float(row["span"]) * 0.5
	var at := Vector2(row["at"][0], row["at"][1])
	if minf(end.distance_to(at + half), end.distance_to(at - half)) > FEED_LEG_M:
		_add(out, id, "range", "the cable ends %d m or less from a leg of the beam" % FEED_LEG_M)
	if row.has("hangs") and float(row["hangs"]["up_m"]) - FEED_SAG_M < HUNG_LOW_M:
		_add(out, id, "range", "a machine on a magnet with a cable hangs %.1f m up or more" % (HUNG_LOW_M + FEED_SAG_M))


static func _trough_row(out: Array, id: String, row: Dictionary) -> void:
	for key in ["points", "ground_points"]:
		var points: Array = row[key]
		if points.size() < 2 or not points.all(func(p): return _is_vec(p, 3)):
			_add(out, id, "points", "%s must be two or more [x, y, z] points" % key)
	if float(row["spans"]) < 1.0 or float(row["stands_m"]) < float(row["mouth_m"]) + float(row["mouth_len_m"]):
		_add(out, id, "range", "the spans start after the mouth has closed, and there is at least one")
	if row.has("gap") and _fields(out, id, row["gap"], TROUGH_GAP_FIELDS) and float(row["gap"]["at_m"]) <= float(row["stands_m"]):
		_add(out, id, "range", "the span that breaks stands behind the first one")
	if float(row["held_spans"]) > 0.0 and not row.has("gap"):
		_add(out, id, "range", "held spans are the ones behind the span that breaks, so there must be one")


static func _run_points(out: Array, id: String, line: Array) -> void:
	if line.size() < 2 or not line.all(func(p): return _is_vec(p, 3) and float(p[2]) > 0.0):
		_add(out, id, "points", "run must be two or more [x, z, half width] points")


static func _stoplog_row(out: Array, id: String, row: Dictionary, homes: Dictionary) -> void:
	if float(row["bays"]) < 1.0 or float(row["bays"]) != floorf(float(row["bays"])):
		_add(out, id, "range", "bays must be a whole number from 1")
	if not _is_vec(row["pond"], 4) or float(row["pond"][2]) <= 0.0 or float(row["pond"][3]) <= 0.0:
		_add(out, id, "points", "pond must be [x, z, width, length]")
	_run_points(out, id, row["run"])
	if row.has("carry") and _fields(out, id, row["carry"], CARRY_FIELDS) and float(row["carry"]["mps"]) <= 0.0:
		_add(out, id, "range", "a carry needs a speed above 0")
	for home in row["wrecks"]:
		if not homes.has(home):
			_add(out, id, "reference", "wrecks %s is no home row" % str(home))


static func _chute_row(out: Array, id: String, row: Dictionary) -> void:
	var points: Array = row["points"]
	if points.size() < 2 or not points.all(func(p): return _is_vec(p, 3)):
		_add(out, id, "points", "points must be two or more [x, y, z] points")
	if not (row["rails"] as Array).all(func(p): return _is_vec(p, 3)):
		_add(out, id, "points", "a rail is [x, z, degrees up the wall]")
	if not (row["logs"] as Array).all(func(p): return _is_vec(p, 4)):
		_add(out, id, "points", "a log is [x, z, metres off the middle, degrees turned]")


static func _stay_row(out: Array, id: String, row: Dictionary, events: Dictionary, map_id: String) -> void:
	if _fields(out, id, row["hit"], STAY_HIT_FIELDS):
		if float(row["hit"]["reach_m"]) <= 0.0 or float(row["hit"]["scale"]) <= 0.0:
			_add(out, id, "range", "the thing to hit needs a reach and a scale above 0")
		if not ResourceLoader.exists("res://assets/models/%s.glb" % String(row["hit"]["model"])):
			_add(out, id, "reference", "no model %s" % row["hit"]["model"])
	var steps: int = (row["steps"] as Array).size()
	if steps < 1 or steps > STAY_MAX_STEPS:
		_add(out, id, "range", "a place has 1 to %d steps, not %d" % [STAY_MAX_STEPS, steps])
	for step in row["steps"]:
		if _fields(out, id, step, STAY_STEP_FIELDS) and (step.has("piece") or not row.has("event")):
			_fields(out, id, step.get("piece"), STAY_PIECE_FIELDS)
	if row.has("event") and _fields(out, id, row["event"], STAY_EVENT_FIELDS):
		if not events.has(row["event"]["id"]):
			_add(out, id, "reference", "owns %s, no event row" % row["event"]["id"])
		elif not ParkEvents.answers(map_id, row["event"]["id"]):
			_add(out, id, "off", "owns %s, which is off in this park and not started by hand" % row["event"]["id"])
		if float(row["event"]["still_s"]) < 0.0:
			_add(out, id, "range", "still_s is a time after the event begins")
	for stand in row.get("stands", []):
		_fields(out, id, stand, STAY_STAND_FIELDS)
	for step in steps:
		var find: String = row["steps"][step].get("find", "") if row["steps"][step] is Dictionary else ""
		if find == "none":
			if step > 0 or not row.has("event"):
				_add(out, id, "find", "only the step that starts a place's event may pay nothing")
			continue
		if not row["company"].any(func(group): return group is Dictionary and int(group.get("from_step", 0)) == step + 1):
			_add(out, id, "company", "nobody new comes with step %d, so it is a gift" % (step + 1))
	for group in row["company"]:
		if not _fields(out, id, group, STAY_COMPANY_FIELDS):
			continue
		if not Director.KIND_NAMES.has(group["kind"]):
			_add(out, id, "reference", "%s is no roster kind" % group["kind"])
		if int(group["count"]) < 1 or int(group["count"]) > Director.PackMuster.MAX_PACK:
			_add(out, id, "range", "a wave is 1 to %d machines" % Director.PackMuster.MAX_PACK)
		if float(group["every_s"]) < STAY_MIN_EVERY_S:
			_add(out, id, "range", "waves come at least %d s apart" % int(STAY_MIN_EVERY_S))
	for call_row in row["calls"]:
		if not _fields(out, id, call_row, STAY_CALL_FIELDS):
			continue
		if not events.has(call_row["event"]):
			_add(out, id, "reference", "calls %s, no event row" % call_row["event"])
		elif not ParkEvents.answers(map_id, call_row["event"]):
			_add(out, id, "off", "calls %s, which is off in this park and not started by hand" % call_row["event"])
		if float(call_row["every_s"]) != 0.0 and float(call_row["every_s"]) < STAY_MIN_EVERY_S:
			_add(out, id, "range", "a call comes once (0) or at least %d s apart" % int(STAY_MIN_EVERY_S))
	if not row.get("strikes", []) is Array:
		_add(out, id, "type", "strikes %s is not a list" % str(row["strikes"]))
		return
	for strike in row.get("strikes", []):
		if _fields(out, id, strike, STAY_STRIKE_FIELDS) and not events.values().any(func(event): return event["effect"].has("needles")):
			_add(out, id, "strikes", "no storm with needles in this park")
	for entry in row["company"] + row["calls"] + row.get("strikes", []):
		if entry is Dictionary and _is_num(entry.get("from_step")) and (int(entry["from_step"]) < 1 or int(entry["from_step"]) > steps):
			_add(out, id, "range", "from_step %s is no step" % str(entry["from_step"]))


static func _release(out: Array, park: Dictionary, contraptions: Dictionary, activities: Dictionary) -> void:
	if not park.has("release") or not park.has("job_rows"):
		_add(out, "release", "missing", "release and job_rows come together")
		return
	var jobs := _rows(out, park, "job_rows", JOB_FIELDS)
	if not _fields(out, "release", park["release"], RELEASE_FIELDS):
		return
	var need := float(park["release"]["need"])
	if need < 1.0 or need > jobs.size() or need != floorf(need):
		_add(out, "release", "range", "%s of %d jobs is no count" % [str(need), jobs.size()])
	if float(park["release"]["down_s"]) <= 0.0:
		_add(out, "release", "range", "the Warden needs time to come down")
	var warden = park["landmark"].get("warden")
	if not warden is Dictionary or not _is_vec(warden.get("anchor"), 3):
		_add(out, "release", "reference", "a release needs a landmark warden with an anchor")
	elif float(park["release"]["hang"][1]) - float(warden["anchor"][1]) < RELEASE_MIN_HANG_M:
		_add(out, "release", "reach", "the Warden hangs at least %d m above its stand, out of a ball's reach" % int(RELEASE_MIN_HANG_M))
	var yard: Array = park["release"]["yard"]
	var stand = warden.get("anchor") if warden is Dictionary else null
	if float(yard[2]) <= 0.0 or float(yard[3]) <= 0.0:
		_add(out, "release", "range", "the yard needs a width and a length")
	elif _is_vec(stand, 3) and not Rect2(yard[0], yard[1], yard[2], yard[3]).has_point(Vector2(stand[0], stand[2])):
		_add(out, "release", "yard", "the Warden's stand is not in its yard")
	var smash = park.get("destructible_rows", [])
	if not smash is Array or (smash as Array).any(func(piece): return not piece is Dictionary):
		_add(out, "destructible_rows", "type", "destructible_rows is not a list of rows")
		return
	var pieces: Array = park.get("destructible_rows", []).map(func(piece): return piece.get("id", ""))
	for id in jobs:
		_fields(out, id, jobs[id]["outlet"], JOB_OUTLET_FIELDS)
		if (jobs[id]["ways"] as Array).is_empty():
			_add(out, id, "missing", "a job needs a way to be done")
		for way in jobs[id]["ways"]:
			if not way is Dictionary or not JOB_WAY_FIELDS.has(way.get("on")):
				_add(out, id, "enum", "a way is on one of %s" % str(JOB_WAY_FIELDS.keys()))
				continue
			if not _fields(out, id, way, JOB_WAY_FIELDS[way["on"]]):
				continue
			var known := true
			match way["on"]:
				"break":
					known = pieces.has(way["id"])
				"valve":
					known = contraptions.has(way["id"]) and contraptions[way["id"]]["kind"] == "valve"
				"activity":
					known = activities.has(way["id"])
				"pass":
					if way["from"][0] == way["to"][0] and way["from"][2] == way["to"][2]:
						_add(out, id, "range", "a line to cross needs two ends")
			if not known:
				_add(out, id, "reference", "no %s %s in this park" % [way["on"], way.get("id")])


static func _domino_row(out: Array, id: String, row: Dictionary, homes: Dictionary) -> void:
	var slabs: Array = row["slabs"]
	if slabs.size() < 2 or not slabs.all(func(p): return _is_vec(p, 2)):
		_add(out, id, "points", "slabs must be two or more [x, z] points")
	if float(row["ramp_deg"]) <= 0.0 or float(row["ramp_deg"]) > RAMP_MAX_DEG:
		_add(out, id, "range", "the last slab is a ramp a ball can climb: over 0 and at most %d degrees" % RAMP_MAX_DEG)
	if float(row["first_s"]) <= 0.0 or float(row["quicken"]) <= 0.0 or float(row["quicken"]) > 1.0:
		_add(out, id, "range", "each slab is struck no later after the last than that one was")
	for smash in row.get("smash", []):
		if not smash is Dictionary or int(smash.get("slab", 0)) < 1 or int(smash.get("slab", 0)) > slabs.size() \
				or not homes.has(String(smash.get("piece", "")).trim_prefix("camp_")):
			_add(out, id, "reference", "smash names a slab by number and a home's machine as camp_<home>")


static func _approach(out: Array, approach, play_rect: Array) -> void:
	if not _fields(out, "approach", approach, APPROACH_FIELDS):
		return
	if String(approach["to"]).strip_edges() == "":
		_add(out, "approach", "missing", "approach.to must be non-empty")
	if not approach.has("far_card"):
		return
	var card = approach["far_card"]
	if not _fields(out, "approach", card, FAR_CARD_FIELDS):
		return
	if String(card["to"]).strip_edges() == "":
		_add(out, "approach", "missing", "approach.far_card.to must be non-empty")
	if card.has("size"):
		if not _is_vec(card["size"], 2) or float(card["size"][0]) <= 0.0 or float(card["size"][1]) <= 0.0:
			_add(out, "approach", "approach", "far_card.size %s must be [width, height] above 0" % str(card["size"]))
	if card.has("yaw_deg") and not _is_num(card["yaw_deg"]):
		_add(out, "approach", "type", "far_card.yaw_deg %s is not n" % str(card["yaw_deg"]))
	var at: Array = card["at"]
	var px := float(at[0])
	var pz := float(at[1])
	var rx := float(play_rect[0])
	var rz := float(play_rect[1])
	if px >= rx and px <= rx + float(play_rect[2]) and pz >= rz and pz <= rz + float(play_rect[3]):
		_add(out, "approach", "approach", "far_card.at %s must stand outside play_rect %s" % [str(at), str(play_rect)])


static func _heat_rows(out: Array, rows: Dictionary) -> void:
	for id: String in rows:
		var row: Dictionary = rows[id]
		_fields(out, id, row, HEAT_KIND_FIELDS.get(row["kind"], {}))
		if row.has("loose"):
			_fields(out, id, row, {"loose": "s"})
		if row["kind"] == "firing":
			for kiln in row.get("of", []):
				if not kiln is Array or kiln.is_empty() or not kiln.all(func(part) -> bool: return rows.get(part, {}).has("size")):
					_add(out, id, "reference", "of holds lists of heat rows that stand somewhere, not %s" % str(kiln))
		elif row["kind"] != "fuse":
			_fields(out, id, row, HEAT_PLACE)
		elif rows.get(row.get("opens"), {}).get("kind") != "gate":
			_add(out, id, "opens", "a fuse opens a gate row, not %s" % str(row.get("opens")))


static func _cable_rows(out: Array, park: Dictionary, homes: Dictionary, ctx: Dictionary) -> void:
	if not park["cable_rows"] is Array:
		_add(out, "cable_rows", "type", "cable_rows is not an array")
		return
	var raw: Array = park["cable_rows"]
	var cables := _rows(out, park, "cable_rows", CABLE_FIELDS)
	var want: int = int(ctx.get("conduits", LockRows.row(String(park["map"])).get("conduits", 0)))
	if want <= 0:
		if not raw.is_empty():
			_add(out, "cable_rows", "cable", "park has no conduits (got %d)" % raw.size())
		return
	# A park whose canyon/river/HUD wayfinding replaces decorative floor cables may omit cable_rows entirely (F016).
	# When any cable row is authored, validate the full pip 1..want set as before.
	if raw.is_empty():
		return
	var seen_pips := {}
	for id in cables:
		var row: Dictionary = cables[id]
		if not homes.has(row["to"]):
			_add(out, id, "reference", "cable to %s is no home row" % str(row["to"]))
		var via: Array = row["via"]
		if not via.all(func(p): return _is_vec(p, 2)):
			_add(out, id, "type", "cable via must hold [x, z] pairs")
		var pip_f := float(row["pip"])
		var pip := int(pip_f)
		if pip_f < 1.0 or pip_f != floorf(pip_f):
			_add(out, id, "cable", "pip %s must be a whole number from 1" % str(row["pip"]))
		elif seen_pips.has(pip):
			_add(out, id, "duplicate", "pip %d repeats in cable_rows" % pip)
		else:
			seen_pips[pip] = id
			if pip > want:
				_add(out, id, "cable", "pip %d exceeds conduit count %d" % [pip, want])
	for k in range(1, want + 1):
		if not seen_pips.has(k):
			_add(out, "cable_rows", "cable", "missing cable for pip %d of %d" % [k, want])


static func _district_rows(out: Array, park: Dictionary, ctx: Dictionary) -> void:
	if not park["district_rows"] is Array:
		_add(out, "district_rows", "type", "district_rows is not an array")
		return
	var districts := _rows(out, park, "district_rows", DISTRICT_FIELDS)
	var allowed = ctx.get("district_names", WORLD_DISTRICT_NAMES.get(int(ctx.get("world", 0)), []))
	var seen_names := {}
	var boxes: Array = []
	for id in districts:
		var row: Dictionary = districts[id]
		if String(row["grade"]).strip_edges() == "":
			_add(out, id, "district", "district grade key must be non-empty")
		var title := String(row["name"]).strip_edges()
		if title == "":
			_add(out, id, "district", "district name must be non-empty")
		elif allowed is Array and not allowed.is_empty() and not allowed.has(String(row["name"])):
			_add(out, id, "enum", "name %s is not in its list" % str(row["name"]))
		if title != "":
			if seen_names.has(title):
				_add(out, id, "duplicate", "district name %s repeats" % title)
			else:
				seen_names[title] = id
		var r: Array = row["rect"]
		if float(r[2]) <= 0.0 or float(r[3]) <= 0.0:
			_add(out, id, "district", "rect %s needs width and height above 0" % str(r))
			continue
		var box := Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		for prior in boxes:
			if box.intersects(prior["rect"], false):
				_add(out, id, "district", "district %s overlaps %s" % [id, prior["id"]])
		boxes.append({"id": id, "rect": box})


static func _park_row(out: Array, id: String, row: Dictionary, homes: Dictionary, routes: Dictionary, events := {}, solid_edge_kits := false) -> void:
	if row["home"] != "" and not homes.has(row["home"]):
		_add(out, id, "reference", "home %s is no home row" % row["home"])
	for route in row["routes"]:
		if not routes.has(route):
			_add(out, id, "reference", "route %s is no route" % str(route))
	_recipe(out, id, row["recipe"])
	if row.has("edge_kit"):
		var kit: Array = IndustrialKit.LINES.get(row.edge_kit, [])
		if kit.is_empty() or kit[0] != row.recipe:
			_add(out, id, "edge_kit", "edge kit needs its matching terminal recipe")
		elif solid_edge_kits and not kit.has("solid"):
			_add(out, id, "edge_kit", "edge kit %s is drawn without a solid collider" % str(row.edge_kit))
	if row.has("fit"):
		if not FITS.has(row["fit"]):
			_add(out, id, "enum", "fit %s is not in its list" % str(row["fit"]))
		elif String(row["recipe"]) == "" or String(row["recipe"]).begins_with("greybox:"):
			_add(out, id, "fit", "fit %s needs a GLB recipe, not %s" % [row["fit"], str(row["recipe"])])
	if row.has("water_falls") and not row["water_falls"] is bool:
		_add(out, id, "type", "water_falls is not true or false")
	if row.has("no_levee") and not row["no_levee"] is bool:
		_add(out, id, "type", "no_levee is not true or false")
	if row.has("cover") and not COVERS.has(row["cover"]):
		_add(out, id, "enum", "cover %s is not in its list" % str(row["cover"]))
	if row.has("off_spine") and not row["off_spine"] is bool:
		_add(out, id, "type", "off_spine %s is no bool" % str(row["off_spine"]))
	if row.has("wall") and _fields(out, id, row["wall"], WALL_FIELDS) \
			and (float(row["wall"]["radius_m"]) <= float(row["wall"]["curl_m"]) or float(row["wall"]["to_deg"]) <= float(row["wall"]["from_deg"])):
		_add(out, id, "wall", "wall needs a radius over its curl and an arc that runs forward")
	if row.has("roped") and not row["roped"] is bool:
		_add(out, id, "type", "roped %s is no bool" % str(row["roped"]))
	# A canopy's low end with nothing in front of it to land on: torn cloths hang down there.
	if row.has("hem") and (not row["hem"] is bool or row["stamp"] != "canopy"):
		_add(out, id, "hem", "hem is a bool and belongs to a canopy")
	if row.has("stones_off_m"):
		if row["element"] != "ground":
			_add(out, id, "stones_off_m", "stones_off_m belongs on a ground row; loose stones already keep off a %s" % row["element"])
		elif not _is_num(row["stones_off_m"]) or row["stones_off_m"] < 0.0:
			_add(out, id, "stones_off_m", "stones_off_m %s is no distance in metres" % str(row["stones_off_m"]))
	if row.has("lip_lamps") and not row["lip_lamps"] in LIP_LAMPS:
		_add(out, id, "enum", "lip_lamps %s is not in its list" % str(row["lip_lamps"]))
	if row.has("end_lamp") and not (row["end_lamp"] is float and absf(row["end_lamp"]) == 1.0 and row["stamp"] == "ridge"):
		_add(out, id, "end_lamp", "end_lamp names the end of a ridge, 1 or -1, not %s" % str(row["end_lamp"]))
	if row.has("clear_view"):
		if _fields(out, id, row["clear_view"], CLEAR_VIEW_FIELDS) \
				and (float(row["clear_view"]["depth_m"]) <= 0.0 or float(row["clear_view"]["half_width_m"]) <= 0.0):
			_add(out, id, "clear_view", "clear_view needs a depth_m and half_width_m above 0")
	if row.has("canopy"):
		if _fields(out, id, row["canopy"], CANOPY_FIELDS):
			for key in row["canopy"]:
				if key != "y_end" and not (CANOPY_OPT_NUMS.has(key) and _is_num(row["canopy"][key])):
					_add(out, id, "canopy", "canopy.%s %s is not a valid canopy parameter" % [str(key), str(row["canopy"][key])])
	if row["stamp"] != "butte" and (row["stamp"] == "catch") != row.has("catch"):
		_add(out, id, "catch", "the catch stamp and the catch field need each other")
	elif row.has("catch"):
		if _fields(out, id, row["catch"], CATCH_FIELDS) and row["catch"].has("side_m"):
			var side = row["catch"]["side_m"]
			if row["stamp"] != "butte" or not _is_num(side) or side <= 0.0 or side > minf(row["size"][0], row["size"][2]) * 0.5:
				_add(out, id, "catch", "side_m belongs to a butte and fits inside it")
	if row.has("bank"):
		if row["stamp"] != "terrace":
			_add(out, id, "bank", "a bank belongs to a terrace")
		elif _fields(out, id, row["bank"], BANK_FIELDS):
			for key: String in ["round_m", "slope", "gap_ease"]:
				if float(row["bank"][key]) <= 0.0:
					_add(out, id, "bank", "bank.%s needs to be above 0" % key)
	if (row["stamp"] == "lay") != row.has("lay"):
		_add(out, id, "lay", "the lay stamp and the lay field need each other")
	elif row.has("lay") and _fields(out, id, row["lay"], ParkLay.FIELDS):
		var problem := ParkLay.problem(row["lay"])
		if problem != "":
			_add(out, id, "lay", problem)
	if row.has("music_layer"):
		var layer = row["music_layer"]
		if not layer is String or not String(layer).begins_with(MUSIC_LAYER_PREFIX) or not EventKinds.WORLD_ROWS.has(layer):
			_add(out, id, "music_layer", "music_layer %s is no %s* WORLD_ROWS kind" % [str(layer), MUSIC_LAYER_PREFIX])
	if row.has("hide_on"):
		var event_id = row["hide_on"]
		if not event_id is String or not events.has(event_id):
			_add(out, id, "reference", "hide_on %s is no event row" % str(event_id))
		else:
			var event: Dictionary = events[event_id]
			if String(event.get("effect", {}).get("swap", "")) == "":
				_add(out, id, "hide_on", "hide_on %s has no effect.swap to hide on" % event_id)
			elif String(event["family"]) != "natural" or not EventKinds.HIDING_NATURAL_KINDS.has(String(event["kind"])):
				_add(out, id, "hide_on", "hide_on %s is a %s %s event; only a natural %s swap hides rows" % [event_id, event["family"], event["kind"], "/".join(EventKinds.HIDING_NATURAL_KINDS)])
	if row.has("rider"):
		var rider = row["rider"]
		if not rider is Dictionary or not rider.get("at") is Array or (rider["at"] as Array).size() != 2 \
				or String(rider.get("recipe", "")) == "" or String(rider.get("recipe", "")).begins_with("greybox:"):
			_add(out, id, "rider", "rider needs a GLB recipe and an [x, z] at, not %s" % str(rider))
		elif rider.has("on") and not String(rider["on"]).begins_with("layer_mind_quote_"):
			_add(out, id, "rider", "rider on %s is no once-per-run fact (layer_mind_quote_*)" % str(rider["on"]))
		elif rider.has("yaw_deg") and not (rider["yaw_deg"] is float or rider["yaw_deg"] is int):
			_add(out, id, "rider", "rider yaw_deg %s is no number" % str(rider["yaw_deg"]))
		else:
			_recipe(out, id, String(rider["recipe"]))
	if GUARDED_SOCIETIES.has(row["society"]):
		if row["home"] != "":
			_add(out, id, "guardrail", "a %s row houses no home (%s)" % [row["society"], row["home"]])
		if row["fragment"] != "" and not String(row["fragment"]).begins_with(REF_PREFIX):
			_add(out, id, "guardrail", "a %s row carries only ref_ fragments (%s)" % [row["society"], row["fragment"]])


static func _event_row(out: Array, id: String, row: Dictionary, rows: Dictionary, homes: Dictionary, routes: Dictionary, activities := {}) -> void:
	var site := _site(out, id, row, rows)
	var kind: String = row["kind"]
	if EVENT_FAMILY[kind] != row["family"]:
		_add(out, id, "family", "%s is %s, not %s" % [kind, EVENT_FAMILY[kind], row["family"]])
	_trigger(out, id, row["trigger"], false)
	if row["trigger"].get("on") == "activity" and not activities.has(row["trigger"].get("value")):
		_add(out, id, "reference", "trigger activity %s is no activity row" % str(row["trigger"].get("value")))
	if kind == "sluice_surge" and row["trigger"].get("on") != "activity":
		_add(out, id, "trigger", "a sluice_surge opens on its surge_run activity, not on %s" % str(row["trigger"].get("on")))
	if _fields(out, id, row["telegraph"], TELEGRAPH_FIELDS):
		var floor_s := _lead_floor(row)
		if float(row["telegraph"]["lead_s"]) < floor_s:
			_add(out, id, "lead_floor", "lead_s %s is under the %s s floor for %s" % [row["telegraph"]["lead_s"], floor_s, kind])
	var effect: Dictionary = row["effect"]
	var water: bool = WATER_KINDS.has(kind) or effect.get("material") == "water"
	if water and effect.has("depth_m") and (not _is_num(effect["depth_m"]) or float(effect["depth_m"]) > MAX_EVENT_WATER_M):
		_add(out, id, "water_depth", "depth_m %s is over %s m" % [str(effect["depth_m"]), MAX_EVENT_WATER_M])
	if effect.has("home") and not homes.has(effect["home"]):
		_add(out, id, "reference", "effect.home %s is no home row" % str(effect["home"]))
	if kind == "fleet_landing" and not VESSELS.has(effect.get("vessel")):
		_add(out, id, "enum", "effect.vessel %s is not one of %s" % [str(effect.get("vessel")), str(VESSELS)])
	if EVENT_FAMILY[kind] == "fleet":
		if not effect.has("home"):
			_add(out, id, "missing", "a %s names effect.home" % kind)
		if not effect.has("footprint_m"):
			_add(out, id, "missing", "a %s names effect.footprint_m" % kind)
	if _fields(out, id, row["route_change"], ROUTE_CHANGE_FIELDS):
		for key in ["closes", "opens"]:
			for route in row["route_change"][key]:
				if not routes.has(route):
					_add(out, id, "reference", "route_change.%s %s is no route" % [key, str(route)])
	_fields(out, id, row["music_cue"], CUE_FIELDS)
	if not site.is_empty() and GUARDED_SOCIETIES.has(site["society"]) and GUARDED_EVENT_KINDS.has(kind):
		_add(out, id, "guardrail", "%s at %s, a %s row" % [kind, site["id"], site["society"]])


# How long a row is announced before it begins: its own time, never under the floor for its kind.
static func full_warning(row: Dictionary) -> float:
	return maxf(float(row["telegraph"]["lead_s"]), _lead_floor(row))


static func _lead_floor(row: Dictionary) -> float:
	if ARRIVAL_FAMILIES.has(row["family"]):
		return LEAD_ARRIVAL_S
	if GROUND_KINDS.has(row["kind"]) or str(row["effect"].get("swap", "")) != "":
		return LEAD_GROUND_S
	return LEAD_HAZARD_S


const SET_PIECE_KINDS := ["miniboss", "warden", "vault"]


static func _activity_alts(out: Array, id: String, row: Dictionary) -> void:
	var alts = row["alts"]
	if not (alts is Array and not (alts as Array).is_empty()):
		_add(out, id, "type", "alts %s is not a nonempty array" % str(alts))
		return
	var role := _alt_role(String(row["activity"]))
	if role == "":
		_add(out, id, "enum", "a %s row cannot list alts" % row["activity"])
		return
	var n := 0
	for alt in alts:
		var label := "%s alts[%d]" % [id, n]
		n += 1
		if not _fields(out, label, alt, {"activity": ACTIVITY_KINDS, "pack": "a"}):
			continue
		for key in alt:
			if not key in ["activity", "pack"]:
				_add(out, label, "type", "an alt sets only activity and pack, not %s" % key)
		if _alt_role(String(alt["activity"])) != role:
			_add(out, label, "enum", "a %s alt changes the row's role from %s" % [alt["activity"], role])
		_activity_pack(out, label, alt)


static func _alt_role(kind: String) -> String:
	if kind == "enemy_camp":
		return "online"
	if kind in ["ambush_altar", "hauler_bounty"]:
		return "risk"
	return ""


static func _activity_pack(out: Array, id: String, row: Dictionary) -> void:
	var pack = row.get("pack", [])
	if not (pack is Array):
		return
	if row["activity"] == "enemy_camp" and row.has("pack") and pack.is_empty():
		_add(out, id, "reference", "an enemy_camp pack is empty, so the camp never starts")
	for kind in pack:
		if not (kind is String and (Director.KIND_NAMES.has(kind) or SET_PIECE_KINDS.has(kind) or Rogue.ROWS.has(kind))):
			_add(out, id, "reference", "pack kind %s is no roster kind" % str(kind))


static func _smash_row(out: Array, id: String, row: Dictionary, rows: Dictionary, homes: Dictionary, rescues: Dictionary) -> void:
	for spot in row["at"]:
		if not _is_vec(spot, 3) and not _is_vec(spot, 4):
			_add(out, id, "type", "a piece stands at [x, z, yaw] or hangs at [x, z, yaw, y], not %s" % str(spot))
	var after = row.get("after", 1)
	if not _is_num(after) or int(after) < 1 or int(after) > (row["at"] as Array).size():
		_add(out, id, "range", "after %s must be 1 to the %d pieces of the group" % [str(after), (row["at"] as Array).size()])
	if row.has("frees") and not rescues.values().any(func(r: Dictionary) -> bool: return r["quest"] == row["frees"] and r.has("hang")):
		_add(out, id, "reference", "frees %s is no quest of a hanging cage" % str(row["frees"]))
	if row.has("veil"):
		_fields(out, id, row["veil"], VEIL_FIELDS)
	if row.has("tips"):
		_fields(out, id, row["tips"], TIP_FIELDS.merged({"stands": "b"} if row["tips"].has("stands") else {}))
	if row.has("wheel") and not _is_vec(row["wheel"], 3):
		_add(out, id, "type", "wheel is [x, z, yaw]")
	if row.has("opens") and float(rows.get(row["opens"], {}).get("size", [0, 0, 0])[1]) >= 0.0:
		_add(out, id, "reference", "opens names a park row that is a hole (a height below 0), not %s" % str(row["opens"]))
	if row.has("stops_nest") and not homes.has(row["stops_nest"]):
		_add(out, id, "reference", "stops_nest %s is no home row" % str(row["stops_nest"]))
	if row.has("yarn_to") and not _is_vec(row["yarn_to"], 2):
		_add(out, id, "type", "yarn_to is [x, z]")
	if row.has("spill"):
		_fields(out, id, row["spill"], SLICK_FIELDS)
	for number in row.get("swept", []):
		if not _is_num(number) or int(number) < 1 or int(number) > (row["at"] as Array).size():
			_add(out, id, "range", "swept names pieces by number, 1 to %d, not %s" % [(row["at"] as Array).size(), str(number)])
	if row["piece"] == "curtain_post":
		var posts: Array = row["at"]
		if posts.size() != 2 or absf(Vector2(posts[0][0], posts[0][1]).distance_to(Vector2(posts[1][0], posts[1][1])) - CURTAIN_SPAN_M) > 0.05:
			_add(out, id, "range", "a curtain hangs between two posts %.1f m apart" % CURTAIN_SPAN_M)


static func _home_row(out: Array, id: String, row: Dictionary, rows: Dictionary, ctx: Dictionary) -> void:
	var site := _site(out, id, row, rows)
	if not Director.KIND_NAMES.has(row["enemy"]):
		_add(out, id, "reference", "enemy %s is no roster kind" % row["enemy"])
	if not site.is_empty():
		if site["landform"] != row["landform"]:
			_add(out, id, "home_landform", "landform %s differs from %s's %s" % [row["landform"], site["id"], site["landform"]])
		if GUARDED_SOCIETIES.has(site["society"]):
			_add(out, id, "guardrail", "a home in %s, a %s row" % [site["id"], site["society"]])
	if _fields(out, id, row["reinforce"], REINFORCE_FIELDS) and not ctx.is_empty():
		if not ctx["packs"].has(row["reinforce"]["pack"]):
			_add(out, id, "pack", "pack %s is not one of world %s's packs %s" % [row["reinforce"]["pack"], ctx["world"], str(ctx["packs"])])
	if _fields(out, id, row["break"], BREAK_FIELDS) and row["break"].has("only_by"):
		_fields(out, id, row["break"], {"only_by": HOME_BREAK})
	if row.has("post"):
		_fields(out, id, row["post"], POST_FIELDS)


static func _weather_row(out: Array, id: String, row: Dictionary, events: Dictionary) -> void:
	_trigger(out, id, row["trigger"], true)
	_fields(out, id, row["fog"], FOG_FIELDS)
	for event_id in row["event_odds"]:
		if not events.has(event_id):
			_add(out, id, "reference", "event_odds names %s, no event row" % event_id)
	if row["handling"] != "none":
		_add(out, id, "handling", "handling is %s; weather never changes handling" % row["handling"])


static func _trigger(out: Array, id: String, trigger: Dictionary, weather: bool) -> void:
	var on = trigger.get("on")
	if weather and on == "always":
		return
	if on == "clock_tier":
		var value = trigger.get("value")
		if not _is_num(value) or float(value) < 0.0 or float(value) > MAX_CLOCK_TIER or float(value) != floorf(float(value)):
			_add(out, id, "enum", "clock_tier value %s is not 0 to %d" % [str(value), MAX_CLOCK_TIER])
	elif on == "warden_phase":
		if not PHASES.has(trigger.get("value")):
			_add(out, id, "enum", "warden_phase value %s is not one of %s" % [str(trigger.get("value")), str(PHASES)])
	elif not weather and on == "activity":
		if not trigger.get("value") is String or String(trigger.get("value")) == "":
			_add(out, id, "enum", "activity value %s names no activity row" % str(trigger.get("value")))
	else:
		_add(out, id, "enum", "trigger.on %s is not a trigger kind" % str(on))


static func _recipe(out: Array, id: String, recipe: String) -> void:
	if recipe == "":
		return
	if recipe.begins_with(GREYBOX):
		if not ELEMENTS.has(recipe.trim_prefix(GREYBOX)):
			_add(out, id, "recipe", "%s names no park element" % recipe)
		return
	if recipe == LANDMARK or recipe == SCATTER:
		return
	if not RECIPES.has(recipe) and not _registry().has(recipe):
		_add(out, id, "recipe", "%s names no registry row" % recipe)


static func _registry() -> Dictionary:
	_registry_lock.lock()
	if not _registry_read:
		var read := read_file(REGISTRY_PATH)
		for row in read["data"].get("assets", []):
			if row is Dictionary and row.get("id") is String:
				_registry_ids[row["id"]] = true
		_registry_read = true
	_registry_lock.unlock()
	return _registry_ids


static func _site(out: Array, id: String, row: Dictionary, rows: Dictionary) -> Dictionary:
	if rows.has(row["site"]):
		return rows[row["site"]]
	_add(out, id, "reference", "site %s is no park row" % str(row["site"]))
	return {}


static func _rows(out: Array, park: Dictionary, table: String, spec: Dictionary) -> Dictionary:
	var by_id := {}
	var index := 0
	for row in park[table]:
		var label := "%s[%d]" % [table, index]
		index += 1
		if not row is Dictionary:
			_add(out, label, "type", "row is not an object")
			continue
		var fields: Dictionary = row
		var id = fields.get("id")
		var name: String = id if id is String and id != "" else label
		if by_id.has(name):
			_add(out, name, "duplicate", "id repeats in " + table)
			continue
		if _fields(out, name, row, spec):
			by_id[name] = row
	return by_id


static func _fall_rows(out: Array, park: Dictionary, homes: Dictionary) -> void:
	var loads := _rows(out, park, "fall_rows", FALL_FIELDS)
	var groups := {}
	for id in loads:
		var row: Dictionary = loads[id]
		for key in row:
			if FALL_FIELDS.has(key):
				continue
			if not FALL_OPTIONS.has(key):
				_add(out, id, "unknown", "no falling load field " + key)
			elif not _typed(row[key], FALL_OPTIONS[key]):
				_add(out, id, "type", "%s %s is not %s" % [key, str(row[key]), FALL_OPTIONS[key]])
		if row.get("kind") == "rail_cart" and not row.has("roll_m"):
			_add(out, id, "type", "a rail_cart needs roll_m")
		if row.has("switch") and not row.has("via"):
			_add(out, id, "missing", "a switch needs the via where the track forks")
		if row.has("falls_on") and not homes.has(row["falls_on"]):
			_add(out, id, "reference", "falls_on %s is no home row" % row["falls_on"])
		if row.get("kind", "") == "roof_slab":
			_roof_row(out, id, row, groups)


# The first slab of a group stands its timbers, so it must say where.
static func _roof_row(out: Array, id: String, row: Dictionary, groups: Dictionary) -> void:
	var group := String(row.get("group", ""))
	if group == "":
		_add(out, id, "missing", "a roof slab needs the group of timbers it hangs on")
		return
	var posts: Variant = row.get("posts", [])
	if groups.has(group):
		if row.has("posts"):
			_add(out, id, "posts", "only the first slab of %s stands its timbers" % group)
		return
	groups[group] = true
	if not posts is Array or posts.is_empty():
		_add(out, id, "missing", "the first slab of %s needs posts" % group)
		return
	for post in posts:
		if not _is_vec(post, 2):
			_add(out, id, "type", "post %s is not v2" % str(post))


static func _fields(out: Array, id: String, value, spec: Dictionary) -> bool:
	if not value is Dictionary:
		_add(out, id, "type", "expected an object")
		return false
	var ok := true
	for key in spec:
		if not value.has(key):
			_add(out, id, "missing", "no field " + key)
			ok = false
			continue
		var want = spec[key]
		var got = value[key]
		if want is Array:
			var list: Array = want
			if not list.has(got):
				_add(out, id, "enum", "%s %s is not in its list" % [key, str(got)])
				ok = false
		elif not _typed(got, want):
			_add(out, id, "type", "%s %s is not %s" % [key, str(got), want])
			ok = false
	return ok


static func _typed(value, want: String) -> bool:
	match want:
		"s":
			return value is String
		"n":
			return _is_num(value)
		"n?":
			return value == null or _is_num(value)
		"b":
			return value is bool
		"a":
			return value is Array
		"o":
			return value is Dictionary
		"v2":
			return _is_vec(value, 2)
		"v3":
			return _is_vec(value, 3)
		"v4":
			return _is_vec(value, 4)
	return false


static func _is_num(value) -> bool:
	return value is float or value is int


static func _is_vec(value, n: int) -> bool:
	if not value is Array or (value as Array).size() != n:
		return false
	for v in value:
		if not _is_num(v):
			return false
	return true


static func _add(out: Array, id: String, rule: String, detail: String) -> void:
	out.append(_error(id, rule, detail))


static func _error(id: String, rule: String, detail: String) -> Dictionary:
	return {"id": id, "rule": rule, "detail": detail}


static func _v2_len(value: Array) -> float:
	return Vector2(float(value[0]), float(value[1])).length()
