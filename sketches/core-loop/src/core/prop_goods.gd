extends RefCounted

# What the small things beside the road are made of, and how each goes when the ball meets it. None has a body: the ball
# keeps its speed, and nothing here can stop or trap it.
#
# fly    light: thrown aside, it comes to rest further on.
# tip    a post or a board: it falls over its thin side and lies there. Hit again, it slides. One that lies already or has
#        things standing round its foot slides at once.
# shove  as heavy as a crew can carry: it slides and rocks.
# knock  too heavy to lift: it gives a hand's breadth.
# swing  hung or planted: it swings and comes back.
# still  grown or cast into the ground: it only sounds.

const STUFFS := ["wood", "stone", "tin", "iron", "glass", "soft"]
const MOVES := ["fly", "tip", "shove", "knock", "swing", "still"]
const GOODS := {
	# The Dam.
	"survey_tripod": ["tin", "fly"], "flood_staff": ["stone", "knock"], "stencil_post": ["wood", "tip"],
	"lunch_pail": ["tin", "fly"], "hardhat_rack": ["wood", "shove"], "cable_drum": ["wood", "shove"],
	"compressor_cart": ["iron", "shove"], "cold_campfire": ["stone", "knock"], "laundry_line": ["soft", "swing"],
	"sandbags": ["soft", "knock"], "shift_table": ["iron", "knock"], "takeoff_deck": ["stone", "still"],
	"chalk_turn": ["stone", "knock"],
	# Cable Reach.
	"bunk_cots": ["wood", "shove"], "milepost": ["wood", "tip"], "tea_hearth": ["stone", "knock"],
	"washline": ["soft", "swing"], "timber_ties": ["wood", "shove"], "tool_peg": ["wood", "shove"],
	"fish_rack": ["wood", "shove"], "bent_numbers": ["wood", "fly"], "pipe_section": ["iron", "shove"],
	# The Dig.
	"shift_bell": ["iron", "shove"], "lunch_shelf": ["wood", "tip"], "assay_bench": ["wood", "shove"],
	"ore_cart_stub": ["iron", "shove"], "water_tank": ["iron", "knock"], "bench_sign": ["wood", "tip"],
	"timber_lagging": ["wood", "shove"], "rock_bucket": ["iron", "knock"], "core_trays": ["wood", "shove"],
	"core_rack": ["wood", "shove"], "ore_heap": ["stone", "knock"], "lagging_stack": ["wood", "shove"],
	"hose_coil": ["iron", "fly"], "blast_mat": ["soft", "knock"], "tool_drop": ["iron", "fly"],
	"notice_post": ["wood", "tip"], "saguaro_bones": ["wood", "fly"], "fire_ring": ["stone", "knock"],
	"haul_tyre": ["soft", "shove"], "windsock": ["wood", "tip"],
	# The Sinkhole.
	"echo_horn": ["iron", "shove"], "tin_cart": ["iron", "shove"], "granary_jars": ["stone", "shove"],
	"column_stubs": ["stone", "knock"], "rain_gauge": ["tin", "tip"], "coat_hooks": ["wood", "tip"],
	"hose_reel": ["wood", "shove"], "tally_post": ["wood", "tip"], "drill_steels": ["iron", "tip"],
	"mist_rings": ["stone", "still"],
	# The Islands.
	"net_bundle": ["soft", "fly"], "mender_stool": ["wood", "fly"], "chart_post": ["wood", "knock"],
	"ore_trolley": ["iron", "shove"], "stair_stones": ["stone", "still"], "winch_drum": ["iron", "knock"],
	"rope_basket": ["wood", "fly"], "patch_bolt": ["soft", "fly"], "stone_scatter": ["stone", "knock"],
	# The Crown.
	"hammock_rig": ["soft", "swing"], "knot_board": ["wood", "tip"], "spool_shed": ["wood", "knock"],
	"fulgurite": ["glass", "knock"], "watch_stool": ["wood", "fly"], "dish_stones": ["stone", "knock"],
	"rope_fence": ["wood", "tip"], "storm_lantern": ["tin", "tip"], "tally_slab": ["stone", "tip"],
	"kite_pennant": ["soft", "swing"], "clock_post": ["iron", "shove"], "glove_bench": ["wood", "shove"],
	"shift_board": ["wood", "tip"], "lost_glove": ["soft", "fly"],
	# Too big to be knocked about: only the stuff counts.
	"skiff_on_blocks": ["wood", ""], "lookout_deck": ["wood", ""], "loom_frame": ["wood", ""],
}


static func stuff_of(kind: String, tags: Array) -> String:
	if GOODS.has(kind):
		return GOODS[kind][0]
	if "machine" in tags:
		return "iron"
	return "soft" if "soft" in tags or "plant" in tags else "wood"


# "" for a kind that has no row: its height decides.
static func move_of(kind: String) -> String:
	return GOODS[kind][1] if GOODS.has(kind) else ""
