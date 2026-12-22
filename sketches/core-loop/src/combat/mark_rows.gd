extends RefCounted

# One row for each marked attack a fight draws on its own: its plain name, whose
# fight it is, and which kind of mark it is. An enemy's own attacks are named by
# core/event_kinds.gd ATTACK_ROWS and need a row here only to say their kind.
#
# The kind is one of:
#   AIMED     lies where a ball that does nothing will be at the strike
#   TEACHING  lies still, to show what a mark is
#   PLACE     bound to a mouth, an arm, a rope or a floor
#   SIDE      closes a side beside the ball
# An attack with no word has not been sorted yet. Only AIMED marks must catch a
# ball that rolls straight (tools/mark_shape.gd misses).

const AIMED := "aimed"
const TEACHING := "teaching"
const PLACE := "place"
const SIDE := "side"

const ROWS := {
	"dam_steam": {"name": "Dam steam vent", "fight": "Dam Warden", "aim": AIMED},
	"dam_water": {"name": "Dam breaking water", "fight": "Dam Warden", "aim": PLACE},
	"dam_timber": {"name": "Dam falling timber", "fight": "Dam Warden", "aim": PLACE},
	"flume_jet": {"name": "Flume jet", "fight": "Flume Warden", "aim": AIMED},
	"flume_stamp": {"name": "Flume floor burst", "fight": "Flume Warden", "aim": AIMED},
	"flume_flood": {"name": "Flume flood", "fight": "Flume Warden", "aim": PLACE},
	"flume_vent": {"name": "Flume line vent", "fight": "Flume Warden", "aim": PLACE},
	"pit_ore": {"name": "Pit falling ore", "fight": "Pit Warden"},
	"crown_bolt": {"name": "Crown bolt", "fight": "Crown Warden", "aim": AIMED},
	"crown_first_bolt": {"name": "Crown first bolt", "fight": "Crown Warden", "aim": TEACHING},
	"crown_fuse": {"name": "Crown charge burnt out", "fight": "Crown Warden"},
	"warden_core": {"name": "Warden core pulse", "fight": "Warden", "aim": PLACE},
	"warden_counter": {"name": "Warden counter ring", "fight": "Warden", "aim": PLACE},
	"warden_crossing": {"name": "Warden crossing mark", "fight": "Warden", "aim": PLACE},
	"warden_slag": {"name": "Warden slag lane", "fight": "Warden"},
	"charge": {"name": "Brindle charge", "fight": "Brindle", "aim": AIMED},
	"preview_charge": {"name": "Brindle charge preview", "fight": "Brindle"},
	"crane": {"name": "Brindle crane sweep", "fight": "Brindle", "aim": PLACE},
	"slag_ring": {"name": "Brindle slag ring", "fight": "Brindle", "aim": PLACE},
	"eject_landing": {"name": "Brindle seat landing", "fight": "Brindle"},
	"drone_pad": {"name": "Brindle drone pad", "fight": "Brindle"},
	"waking_burrow": {"name": "Waking burrow lane", "fight": "Waking"},
	"waking_cave_in": {"name": "Waking cave-in", "fight": "Waking"},
	"waking_bore": {"name": "Waking bore", "fight": "Waking"},
	"waking_bore_spray": {"name": "Waking bore spray", "fight": "Waking"},
}


# "waking_cave_in_2" and "crane_0" are marks of "waking_cave_in" and "crane".
static func base_id(id: String) -> String:
	var parts := id.split("_")
	while parts.size() > 1 and parts[parts.size() - 1].is_valid_int():
		parts.remove_at(parts.size() - 1)
	return "_".join(parts)


# Brindle's slag rings are lettered rather than numbered: "slag_ring_a" is a mark of "slag_ring".
static func row(id: String) -> Dictionary:
	var base := base_id(id)
	return ROWS.get("slag_ring" if base.begins_with("slag_ring_") else base, {})
