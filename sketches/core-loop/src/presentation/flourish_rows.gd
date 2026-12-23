extends RefCounted

const Roster := preload("res://src/combat/roster.gd")

const SEEN_PREFIX := "flourish:"
const MAX_SECONDS := 6.0
const MAX_SHORT_SECONDS := 2.5
const MAX_PLAY_OUT_SECONDS := 15.5
const PANEL_STEP := 0.6
const LAND := 0.84
const LAND_SHORT := 0.58
const LEDGER_LINE := "One ball, on loan. Not returned."
const COLLAPSE := {"full": [{"kind": "collapse", "seconds": LAND}], "short": [{"kind": "collapse", "seconds": LAND_SHORT}]}
const LINE_WORD_CAP := 14
const SLOTS := ["ticket", "left_top", "left_low", "column", "centre"]
const KINDS := ["card", "stamp", "caption", "panels", "sfx_word", "speed_lines", "inset"]

const ROWS := {
	"cold_open": {"priority": 1,
		"full": [
			{"kind": "caption", "slot": "ticket", "colour": "AMBER", "at": 0.0, "for": 4.0,
				"card": ["PUMP CREW", "CLOCKED IN"],
				"text": ["Boots are here. They aren’t."]},
		],
		"short": [
			{"kind": "stamp", "slot": "ticket", "colour": "AMBER", "at": 0.0, "for": 1.8, "text": "CLOCKED IN"},
		]},
	"rivet_freed": {"priority": 2, "pilot": "rivet", "quests": ["rivet"],
		"full": [
			{"kind": "panels", "at": 0.3, "for": 5.3,
				"texts": ["The cage. Opened from inside.", ["They measured the bars. Twice.", "Visor up. Tiny proud eyes."],
					["Moss packed spare lenses.", "Moss packed a spare visor.", "Moss had a feeling."]],
				"rammed": "The cage. Opened from outside."},
		],
		"short": [
			{"kind": "panels", "at": 0.2, "for": 1.4,
				"texts": ["The cage. Opened from inside."],
				"rammed": "The cage. Opened from outside."},
		]},
	"gate_warden_reveal": {"priority": 2, "on": "warden_reveal", "world_id": 1, "warden": ["reactor", ""],
		"full": [
			{"kind": "card", "at": 0.0, "for": 2.0, "slot": "left_top", "card": ["Counts to three, then pours"]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.4, "slot": "left_top", "card": ["Counts to three, then pours"]},
		]},
	"flume_warden_reveal": {"priority": 2, "on": "warden_reveal", "world_id": 1, "warden": ["reactor", "meltdown"],
		"full": [
			{"kind": "card", "at": 0.0, "for": 2.0, "slot": "left_top", "card": [["Same water, round and round", "Nobody told it the water's gone", "Very proud of its last puddle"]]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.4, "slot": "left_top", "card": ["Floor floods? Ride the wall"]},
		]},
	"bowl_handoff": {"priority": 1,
		"full": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "NEXT: SLAG BOWL", "colour": "ARC"},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "NEXT: SLAG BOWL", "colour": "ARC"},
		]},
	"spillway_clear": {"priority": 0,
		"full": [
			{"kind": "stamp", "at": 0.0, "for": 1.4, "text": "SHIFT COMPLETE", "colour": "AMBER"},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.2, "text": "SHIFT COMPLETE", "colour": "AMBER"},
		]},
	"brindle_arrival": {"priority": 3, "on": "arrival", "boss": "brindle",
		"world": {"full": [{"kind": "rise", "at": 0.0, "seconds": 1.4}, {"kind": "glance", "anchor": "ship", "seconds": 0.9}],
			"short": [{"kind": "glance", "anchor": "ship", "seconds": 0.7}]},
		"full": [
			{"kind": "speed_lines", "at": 0.0, "for": 0.9},
			{"kind": "card", "at": 0.2, "for": 1.8, "slot": "left_low", "card": ["ADMIRAL BRINDLE", "Badger · Furnace Fleet"]},
		],
		"short": [
			{"kind": "card", "at": 0.1, "for": 1.3, "slot": "left_low", "card": ["ADMIRAL BRINDLE", "Back. On schedule."]},
		]},
	"brindle_phase_2": {"priority": 3, "on": "phase", "boss": "brindle", "phases": [2],
		"world": {"full": [{"kind": "glance", "anchor": "ship", "seconds": 0.7}], "short": [{"kind": "glance", "anchor": "ship", "seconds": 0.6}]},
		"full": [
			{"kind": "caption", "at": 0.0, "for": 1.5, "slot": "left_low",
				"text": ["Brindle revises the arithmetic.", "Brindle carries the one.", "The figures were optimistic."]},
		],
		"short": [
			{"kind": "caption", "at": 0.0, "for": 1.2, "slot": "left_low", "text": ["Brindle revises the arithmetic.", "Brindle carries the one.", "The figures were optimistic."]},
		]},
	"brindle_phase_3": {"priority": 3, "on": "phase", "boss": "brindle", "phases": [3],
		"world": {"full": [{"kind": "glance", "anchor": "ship", "seconds": 0.7}], "short": [{"kind": "glance", "anchor": "ship", "seconds": 0.6}]},
		"full": [
			{"kind": "caption", "at": 0.0, "for": 1.5, "slot": "left_low",
				"text": ["Dignity: optional.", "Brindle rounds down. Once.", "Plan C. There was no plan B."]},
		],
		"short": [
			{"kind": "caption", "at": 0.0, "for": 1.2, "slot": "left_low", "text": ["Dignity: optional.", "Brindle rounds down. Once.", "Plan C. There was no plan B."]},
		]},
	"brindle_chase": {"priority": 3, "on": "phase", "boss": "brindle", "phases": [4],
		"world": {"full": [{"kind": "glance", "anchor": "scooter", "at": 0.6, "seconds": 1.6}],
			"short": [{"kind": "glance", "anchor": "scooter", "at": 0.6, "seconds": 1.2}]},
		"full": [{"kind": "speed_lines", "at": 0.0, "for": 1.0}],
		"short": [{"kind": "speed_lines", "at": 0.0, "for": 0.8}]},
	"brindle_rout": {"priority": 3, "on": "rout", "boss": "brindle", "settle": 0.56, "quiet": 0.48, "hold_cap": 4.2, "play_out": true,
		"world": COLLAPSE,
		"full": [
			{"kind": "stamp", "at": LAND + 0.55, "for": 0.55, "text": "BRINDLE ROUTED", "colour": "AMBER", "slot": "centre", "anchor": "wreck"},
			{"kind": "caption", "at": LAND + 1.2, "for": 2.0, "slot": "left_low", "text": LEDGER_LINE},
		],
		"short": [{"kind": "stamp", "at": LAND_SHORT + 0.55, "for": 0.55, "text": "BRINDLE ROUTED", "colour": "AMBER", "slot": "centre", "anchor": "wreck"}]},
	"cannon_sign_on": {"pilot": "cannon", "priority": 3, "on": "sign_on", "boss": "mind", "earned": "mind_quieted",
		"full": [
			{"kind": "stamp", "at": 0.0, "for": 2.0, "text": "BACK IN SERVICE", "colour": "ARC"},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.5, "text": "BACK IN SERVICE", "colour": "ARC"},
		]},
	"patch_sign_on": {"pilot": "patch", "priority": 2,
		"full": [
			{"kind": "stamp", "at": 0.0, "for": 2.0, "text": "ON THE WIRE", "colour": "ARC"},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.5, "text": "ON THE WIRE", "colour": "ARC"},
		]},
	"tarn_sign_on": {"pilot": "tarn", "priority": 3, "on": "sign_on", "boss": "brindle", "earned": "brindle_routed",
		"full": [
			{"kind": "card", "at": 0.0, "for": 2.0, "slot": "left_top", "card": ["TARN", "New pilot, claw bruiser"]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.6, "slot": "left_top", "card": ["TARN", "New pilot"]},
		]},
	"dig_cold_open": {"priority": 1, "on": "cold_open", "world_id": 2,
		"full": [
			{"kind": "caption", "slot": "ticket", "colour": "AMBER", "at": 0.0, "for": 4.0,
				"card": ["DIG CREW", "BENCH OPEN"],
				"text": ["If the floor knocks twice, move.", "Hear gravel falling? Keep rolling.", "Watch for cracks under the lamps."]},
		],
		"short": [
			{"kind": "stamp", "slot": "ticket", "colour": "AMBER", "at": 0.0, "for": 1.8, "text": "BENCH OPEN"},
		]},
	"swarm_warden_reveal": {"priority": 2, "on": "warden_reveal", "world_id": 2, "warden": ["swarm", ""],
		"full": [
			{"kind": "card", "at": 0.0, "for": 2.0, "slot": "left_top", "card": ["Ore skip: slam it"]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.4, "slot": "left_top", "card": ["Ore skip: slam it"]},
		]},
	"lamp_warden_reveal": {"priority": 2, "on": "warden_reveal", "world_id": 2, "warden": ["swarm", "brood"],
		"full": [
			{"kind": "card", "at": 0.0, "for": 2.0, "slot": "left_top", "card": ["Ram the iron plate"]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.4, "slot": "left_top", "card": ["Ram the iron plate"]},
		]},
	"kest_freed": {"priority": 2, "pilot": "kest", "on": "rescue", "world_id": 2, "quests": ["kest", "dig"],
		"full": [
			{"kind": "sfx_word", "at": 0.0, "for": 1.2, "text": "WHUMP", "anchor": "cage"},
		],
		"short": [
			{"kind": "sfx_word", "at": 0.0, "for": 1.0, "text": "WHUMP", "anchor": "cage"},
		]},
	"waking_handoff": {"priority": 1, "on": "handoff", "world_id": 2,
		"full": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "NEXT: SINKHOLE", "colour": "ARC"},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "NEXT: SINKHOLE", "colour": "ARC"},
		]},
	"dig_clear": {"priority": 0, "on": "world_clear", "world_id": 2,
		"full": [
			{"kind": "stamp", "at": 0.0, "for": 1.4, "text": "SHIFT COMPLETE", "colour": "AMBER"},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.2, "text": "SHIFT COMPLETE", "colour": "AMBER"},
		]},
	"waking_arrival": {"priority": 3, "on": "arrival", "boss": "waking",
		"world": {"full": [{"kind": "glance", "anchor": "warden", "seconds": 0.9}],
			"short": [{"kind": "glance", "anchor": "warden", "seconds": 0.7}]},
		"full": [
			{"kind": "speed_lines", "at": 0.0, "for": 0.9, "colour": "ANCIENT"},
			{"kind": "card", "at": 0.2, "for": 1.8, "slot": "left_low", "card": ["THE WAKING", "Buried excavator · Dig shift"]},
		],
		"short": [
			{"kind": "card", "at": 0.1, "for": 1.3, "slot": "left_low", "card": ["THE WAKING", "Woken. Again."]},
		]},
	"waking_phase_2": {"priority": 3, "on": "phase", "boss": "waking", "phases": [2],
		"world": {"full": [{"kind": "glance", "anchor": "warden", "seconds": 0.7}], "short": [{"kind": "glance", "anchor": "warden", "seconds": 0.6}]},
		"full": [
			{"kind": "caption", "at": 0.0, "for": 1.6, "slot": "left_low",
				"text": ["One floor gone. It rolls over in its sleep.", "Seam floor next. The fitters brought spare bolts.", "The shaft drops a rung. Still knocking."]},
		],
		"short": [
			{"kind": "caption", "at": 0.0, "for": 1.2, "slot": "left_low",
				"text": ["One floor gone. It rolls over in its sleep.", "Seam floor next. The fitters brought spare bolts.", "The shaft drops a rung. Still knocking."]},
		]},
	"waking_phase_3": {"priority": 3, "on": "phase", "boss": "waking", "phases": [3],
		"world": {"full": [{"kind": "glance", "anchor": "warden", "seconds": 0.7}], "short": [{"kind": "glance", "anchor": "warden", "seconds": 0.6}]},
		"full": [
			{"kind": "caption", "at": 0.0, "for": 1.6, "slot": "left_low",
				"text": ["Bedrock. Nowhere left to drop.", "Bottom of the shaft. Wide awake now.", "Last floor down. The drill remembers its job."]},
		],
		"short": [
			{"kind": "caption", "at": 0.0, "for": 1.2, "slot": "left_low",
				"text": ["Bedrock. Nowhere left to drop.", "Bottom of the shaft. Wide awake now.", "Last floor down. The drill remembers its job."]},
		]},
	"waking_rout": {"priority": 3, "on": "rout", "boss": "waking", "settle": 0.64, "quiet": 0.48,
		"world": COLLAPSE, "fall": {"twist": 2.8, "tilt": 0.48, "travel": 1.5, "lift": 2.1, "sink": 1.35},
		"full": [{"kind": "stamp", "at": LAND, "for": 0.92, "text": "STILLED", "colour": "AMBER", "slot": "centre", "anchor": "wreck"}],
		"short": [{"kind": "stamp", "at": LAND_SHORT, "for": 0.68, "text": "STILLED", "colour": "AMBER", "slot": "centre", "anchor": "wreck"}]},
	"highdraft_cold_open": {"priority": 1, "on": "cold_open", "world_id": 3,
		"full": [
			{"kind": "caption", "slot": "ticket", "colour": "AMBER", "at": 0.0, "for": 4.0,
				"card": ["DECK CREW", "LINES RIGGED"],
				"text": ["Catch a cable before the wind shifts.", "Aim upwind. Leave room to drift.", "Crosswind ahead. Keep a hook free."]},
		],
		"short": [
			{"kind": "stamp", "slot": "ticket", "colour": "AMBER", "at": 0.0, "for": 1.8, "text": "LINES RIGGED"},
		]},
	"hand_warden_reveal": {"priority": 2, "on": "warden_reveal", "world_id": 3, "warden": ["mind", ""],
		"full": [
			{"kind": "card", "at": 0.0, "for": 2.0, "slot": "left_top", "card": ["Keeps the town level"]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.4, "slot": "left_top", "card": ["Keeps the town level"]},
		]},
	"crown_warden_reveal": {"priority": 2, "on": "warden_reveal", "world_id": 3, "warden": ["mind", "choir"],
		"full": [
			{"kind": "card", "at": 0.0, "for": 2.0, "slot": "left_top", "card": ["Collects lightning. Never spent any"]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.4, "slot": "left_top", "card": ["Collects lightning. Never spent any"]},
		]},
	"tally_freed": {"priority": 2, "pilot": "tally", "on": "rescue", "world_id": 3, "quests": ["isles", "tally"],
		"full": [
			{"kind": "panels", "at": 0.3, "for": 5.3,
				"texts": ["The cage. Lock picked before the latch cooled.", ["Key ring accounted for. Circuit back online.", "Tally checked the wire log. Three lines short."],
					["Moss packed fresh jumper clips.", "Moss packed an honest ledger.", "Moss kept the switchboard warm."]],
				"rammed": "The cage. Lock broken before the latch cooled."},
		],
		"short": [
			{"kind": "panels", "at": 0.2, "for": 1.4,
				"texts": ["The cage. Lock picked before the latch cooled."],
				"rammed": "The cage. Lock broken before the latch cooled."},
		]},
	"crown_handoff": {"priority": 0, "on": "handoff", "world_id": 3,
		"full": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "NEXT: THE CROWN", "colour": "ARC"},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "NEXT: THE CROWN", "colour": "ARC"},
		]},
	# The spire leans and the road rises first. Nothing is written over them.
	"highdraft_clear": {"priority": 0, "on": "stage_clear", "world_id": 3, "after": 4.0,
		"full": [
			{"kind": "stamp", "at": 0.0, "for": 1.4, "text": "SHIFT COMPLETE", "colour": "AMBER"},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.2, "text": "SHIFT COMPLETE", "colour": "AMBER"},
		]},
	# The ball is the player's until the row ends. The line comes after the second beat from below, as mind_rest.gd has it,
	# and the rest of the row is the last glove being held out, with nothing written.
	"mind_hired": {"priority": 3, "on": "rout", "boss": "mind", "settle": 2.8, "hold_cap": 13.0, "play_out": true,
		"full": [{"kind": "caption", "at": 10.1, "for": 2.5, "slot": "left_low", "text": "Foreman: \"That was never me. I was following.\""}],
		"short": [{"kind": "caption", "at": 10.1, "for": 2.5, "slot": "left_low", "text": "Foreman: \"That was never me. I was following.\""}]},
}


static func has(id: String) -> bool:
	return ROWS.has(id)


static func row(id: String) -> Dictionary:
	return ROWS.get(id, {})


static func priority(id: String) -> int:
	return int(row(id).get("priority", 0))


# A Warden's card is headed with the name its plate shows; the row holds only what stands under it.
static func pieces(id: String, short: bool) -> Array:
	var list: Array = row(id).get("short" if short else "full", [])
	var warden: Array = row(id).get("warden", [])
	if warden.is_empty():
		return list
	list = list.duplicate(true)
	for piece in list.filter(func(p): return p.has("card")):
		piece.card.push_front(Roster.warden_name(warden[0], warden[1]).to_upper())
	return list


static func reveal_of(family: String, variant: String) -> String:
	for id in ROWS:
		if row(id).get("warden", []) == [family, variant]:
			return id
	return ""


static func length(id: String, short: bool) -> float:
	var end := 0.0
	for piece in pieces(id, short):
		end = maxf(end, float(piece.at) + float(piece["for"]))
	return end + float(row(id).get("settle", 0.0))


# How long the screen stays empty before the first piece.
static func wait(id: String) -> float:
	return float(row(id).get("after", 0.0))


# The longest a row may run. The caps are for rows that take the ball or cover the way; a play_out row
# leaves the ball to the player and is as long as the scene it goes with.
static func cap(id: String, short: bool) -> float:
	if row(id).get("play_out", false):
		return MAX_PLAY_OUT_SECONDS
	return MAX_SHORT_SECONDS if short else MAX_SECONDS


static func pick(value, run_seed: int, salt: String):
	if not value is Array:
		return value
	var options: Array = value
	if options.is_empty():
		return ""
	return options[absi(hash([run_seed, salt])) % options.size()]


# `way` names how the story went, as its cage tells it: a piece with a line of that name leads with it.
static func resolve(id: String, short: bool, run_seed: int, way := "") -> Array:
	var out: Array = []
	var list := pieces(id, short)
	for i in list.size():
		var piece: Dictionary = list[i].duplicate(true)
		var salt := "%s:%d" % [id, i]
		if piece.has("card"):
			for j in piece.card.size():
				piece.card[j] = String(pick(piece.card[j], run_seed, "%s:card%d" % [salt, j]))
		if piece.has("text"):
			piece.text = String(pick(piece.text, run_seed, salt))
		if piece.has("texts"):
			var texts: Array = []
			for j in piece.texts.size():
				texts.append(String(pick(piece.texts[j], run_seed, "%s:%d" % [salt, j])))
			if way != "" and piece.has(way):
				texts[0] = String(piece[way])
			piece.texts = texts
		out.append(piece)
	return out


static func lines(id: String) -> Array:
	var out: Array = []
	for form in ["full", "short"]:
		for piece in pieces(id, form == "short"):
			for field in piece.get("card", []):
				out.append_array(field if field is Array else [field])
			for key in ["text", "texts", "rammed"]:
				if not piece.has(key):
					continue
				var values: Array = piece[key] if piece[key] is Array else [piece[key]]
				for value in values:
					if value is Array:
						out.append_array(value)
					else:
						out.append(value)
	return out


static func words(text: String) -> int:
	return text.split(" ", false).size()
