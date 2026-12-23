extends RefCounted

const CATEGORY := "enemy"
const OWNER := "E boss"

const CRANE_DROP := "brindle_crane_drop"
const WALL_BAIT := "brindle_wall_bait"
const QUENCH_RIDE := "brindle_quench_ride"
const SCOOTER_STOMP := "brindle_scooter_stomp"

const ENTRIES := [
	{
		"id": CRANE_DROP, "name": "Requisition Denied",
		"hint": "What he takes from you, he can have back.",
		"clue": "a crane holding your scrap + a hook or a ram",
		"text": "The crane lifts your scrap in a bundle. Hook it and let go, or ram it, and the bundle flies into the ship's furnace.",
	},
	{
		"id": WALL_BAIT, "name": "Rim Shot",
		"hint": "He charges where you are, not where the wall is.",
		"clue": "a charge lane + the rim wall behind you",
		"text": "Stand near the rim wall so the charge lane ends in it, then get out of the lane. The Requisition hits the wall and sits stunned with its cockpit open.",
	},
	{
		"id": QUENCH_RIDE, "name": "Cold Crossing",
		"hint": "Slag hates water.",
		"clue": "a rim water vent + live slag",
		"text": "Roll over a rim water vent while slag runs. The vent quenches its sector into rock, and you ride the crust straight across the channel.",
	},
	{
		"id": SCOOTER_STOMP, "name": "Boarding Party",
		"hint": "An admiral on a scooter is still an admiral underfoot.",
		"clue": "the eject scooter + a fall from above",
		"text": "Catch Brindle's scooter by landing on it from above instead of ramming it.",
	},
]

const WAKING_FLOOR_DROP := "waking_floor_drop"
const WAKING_BREACH_SLAM := "waking_breach_slam"
const WAKING_FLOOR_CHAIN := "waking_floor_chain"
const WAKING_FINAL_FLOOR := "waking_final_floor"
const WAKING_LIP_DROP := "waking_lip_drop"
const WAKING_WALL_HOME := "waking_wall_home"

const MIND_LANE := "mind_lane"
const MIND_SPLIT_LANE := "mind_split_lane"
const MIND_RUSH := "mind_rush"
const MIND_PLATE := "mind_plate"

const WAKING := [
	{
		"id": WAKING_FLOOR_DROP, "name": "Going Down",
		"hint": "Wake it enough and the room loses its footing.",
		"clue": "a Waking damage chunk + the next floor down",
		"text": "Break a chunk of the Waking's health and follow the fight as it drops a floor.",
	},
	{
		"id": WAKING_BREACH_SLAM, "name": "Knock Downstairs",
		"hint": "A ceiling can deliver more than dust.",
		"clue": "a dropped floor + a slam on the Waking within two seconds",
		"text": "Slam the Waking within two seconds of a floor dropping out from under the fight.",
	},
	{
		"id": WAKING_FLOOR_CHAIN, "name": "Repeat Descent",
		"hint": "The first broken floor is only the beginning.",
		"clue": "breach slams on two different Waking floors",
		"text": "Land breach slams on two different floors as the Waking sinks, the pit included.",
	},
	{
		"id": WAKING_FINAL_FLOOR, "name": "Rock Bottom",
		"hint": "Sooner or later, there is nowhere deeper to hide.",
		"clue": "the Waking's final floor + the finishing hit",
		"text": "Follow the Waking to its final floor and finish the fight there.",
	},
	{
		"id": WAKING_LIP_DROP, "name": "Off the Lip",
		"hint": "A stuck drill can't brace for what falls off the rim.",
		"clue": "a jammed bore drill + a slam straight off a carve",
		"text": "Carve the rim bank, launch off its lip and slam the Waking while its drill is jammed in the floor.",
	},
	{
		"id": WAKING_WALL_HOME, "name": "The Wall Is Home",
		"hint": "The floor fights back. The bank doesn't.",
		"clue": "a burrow lane, a cave-in and a bore breach + carving through each",
		"text": "Carve through a live burrow lane, cave-in and bore breach on the rim bank.",
	},
]

const MIND := [
	{
		"id": MIND_LANE, "name": "A Different Line",
		"hint": "A straight thought has room on either side.",
		"clue": "the Mind's clock hand + a sidestep off its line before it lands",
		"text": "The clock marks a line, then brings its hand down along it. Be off the line on the beat.",
	},
	{
		"id": MIND_SPLIT_LANE, "name": "Third Opinion",
		"hint": "A clock only runs while something heavy hangs from it.",
		"clue": "the Mind's hanging weight + a rope held for a moment",
		"text": "Hook a hanging weight and hold on. It drops, the clock jams and the guard hangs open.",
	},
	{
		"id": MIND_RUSH, "name": "Change of Radius",
		"hint": "It can only hold its hand up on one side.",
		"clue": "the Mind's last glove + a blow from behind it",
		"text": "With the clock off, the last glove turns to face you. Outrun its turn and hit the open back.",
	},
	{
		"id": MIND_PLATE, "name": "Second Tool",
		"hint": "A guarded answer leaves another question open.",
		"clue": "the Mind's gloves + a blow by the way they leave clear",
		"text": "The gloves cover the way in you used last. Go over them, or go under them.",
	},
]

# Tricks no fight reports yet. The logbook lists one only for a player who already has it.
const DETECTOR_PENDING := ["brindle_crane_drop"]

const FLAVOUR := {
	CRANE_DROP: {"speaker": "tally", "text": "Logged under unsolicited scrap returns. Brindle still invoiced the drop."},
	WALL_BAIT: {"speaker": "sable", "text": "Stadium-sized furnace, zero steering lock. Classic Fleet procurement."},
	QUENCH_RIDE: {"speaker": "flume_crew", "text": "Poured river onto slag and rolled across. Management called it unscheduled paving."},
	SCOOTER_STOMP: {"speaker": "moss", "text": "Two paws tall, furious clipboard, still flattened from above."},
	WAKING_FLOOR_DROP: {"speaker": "dig_crew", "text": "Floor left the room before we did. Nobody signed the slip."},
	WAKING_BREACH_SLAM: {"speaker": "kest", "text": "Followed the ceiling down and landed first. Zero hesitation, for once."},
	WAKING_FLOOR_CHAIN: {"speaker": "rivet", "text": "Two floors broken in a row. Good acoustics all the way down."},
	WAKING_FINAL_FLOOR: {"speaker": "moss", "text": "Bottom of the shaft, quiet at last. I packed a fresh lamp."},
	WAKING_LIP_DROP: {"speaker": "sable", "text": "Carved the bank, vaulted the rim, dropped straight onto a jammed drill."},
	WAKING_WALL_HOME: {"speaker": "caisson_crew", "text": "Floor tried everything. Wall kept its manners the whole shift."},
	MIND_LANE: {"speaker": "mind", "text": "Your sidestep deviated from our forecast. We are grateful for the data."},
	MIND_SPLIT_LANE: {"speaker": "patch", "text": "Hung off the clock by one rope. Clock gave up before the possum did."},
	MIND_RUSH: {"speaker": "tarn", "text": "Walked round the glove and said excuse me. Still counted."},
	MIND_PLATE: {"speaker": "cannon", "text": "It braced for yesterday's habit. Going over the top ruins its spreadsheet."},
}


static func flavour(id: String) -> Dictionary:
	return FLAVOUR.get(id, {})


static func flavour_text(id: String) -> String:
	return String(FLAVOUR.get(id, {}).get("text", ""))


static func flavour_ids() -> Array:
	return FLAVOUR.keys()


static func for_boss(id: String) -> Array:
	match id:
		"brindle":
			return ENTRIES
		"waking":
			return WAKING
		"mind":
			return MIND
	return []


static func all() -> Array:
	var out := []
	for row in ENTRIES + WAKING + MIND:
		var entry: Dictionary = row.duplicate()
		entry["unlisted"] = row["id"] in DETECTOR_PENDING
		out.append(entry)
	return out
