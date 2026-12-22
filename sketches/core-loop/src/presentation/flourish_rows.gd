extends RefCounted

const SEEN_PREFIX := "flourish:"
const MAX_SECONDS := 6.0
const MAX_SHORT_SECONDS := 2.5
const PANEL_STEP := 0.6
const LAND := 0.84
const LAND_SHORT := 0.58
const COLLAPSE := {"full": [{"kind": "collapse", "seconds": LAND}], "short": [{"kind": "collapse", "seconds": LAND_SHORT}]}
const LINE_WORD_CAP := 14
const SLOTS := ["ticket", "left_top", "left_low", "column", "centre"]
const KINDS := ["card", "stamp", "caption", "panels", "sfx_word", "speed_lines", "inset"]

const ROWS := {
	"cold_open": {"priority": 1,
		"full": [
			{"kind": "caption", "slot": "ticket", "colour": "AMBER", "at": 0.0, "for": 4.0,
				"card": ["PUMP CREW", "CLOCKED IN"],
				"text": ["Our runner’s card punched in without him.", "His boots are here. He isn’t.", "His kettle’s still warm. Find him."]},
		],
		"short": [
			{"kind": "stamp", "slot": "ticket", "colour": "AMBER", "at": 0.0, "for": 1.8, "text": "CLOCKED IN"},
		]},
	"rivet_freed": {"priority": 2, "pilot": "rivet", "quests": ["rivet"],
		"full": [
			{"kind": "panels", "at": 0.3, "for": 5.3,
				"texts": ["The cage. Opened from inside.", ["They measured the bars. Twice.", "Visor up. Tiny proud eyes."],
					["Moss packed spare lenses.", "Moss packed a spare visor.", "Moss had a feeling."]]},
		],
		"short": [
			{"kind": "stamp", "at": 0.2, "for": 1.4, "text": "BACK ON SHIFT", "colour": "ARC"},
		]},
	"flume_warden_reveal": {"priority": 2,
		"full": [
			{"kind": "card", "at": 0.0, "for": 2.8, "slot": "left_top", "card": ["MELTDOWN WARDEN", "Slag lane: jump it"]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.4, "slot": "left_top", "card": ["MELTDOWN WARDEN", "Slag lane: jump it"]},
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
			{"kind": "card", "at": 0.2, "for": 2.4, "slot": "left_low", "card": ["ADMIRAL BRINDLE", "Badger · Furnace Fleet"]},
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
	"brindle_rout": {"priority": 3, "on": "rout", "boss": "brindle", "settle": 0.64, "quiet": 0.48,
		"world": COLLAPSE,
		"full": [{"kind": "stamp", "at": LAND, "for": 0.92, "text": "BRINDLE ROUTED", "colour": "AMBER", "slot": "centre", "anchor": "wreck"}],
		"short": [{"kind": "stamp", "at": LAND_SHORT, "for": 0.68, "text": "BRINDLE ROUTED", "colour": "AMBER", "slot": "centre", "anchor": "wreck"}]},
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
	"swarm_warden_reveal": {"priority": 2, "on": "warden_reveal", "world_id": 2,
		"full": [
			{"kind": "card", "at": 0.0, "for": 4.2, "slot": "left_top", "accent": "ANCIENT",
				"card": ["SWARM WARDEN", "Maintenance crew · Dig shift", "Triangles", "identical", "Ore skip", "slam it down", "Harmony", "locked in unison"]},
			{"kind": "sfx_word", "at": 0.2, "for": 1.2, "text": "BZZ-CLACK", "anchor": "warden"},
			{"kind": "caption", "at": 2.6, "for": 2.2, "slot": "left_low",
				"text": ["It counts and it carries. Break the chord.", "Every triangle filed in triplicate. Roll straight through.",
					"The excavator's maintenance crew. Still clocking hours."]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.4, "slot": "left_top", "accent": "ANCIENT", "card": ["SWARM WARDEN", "Ore skip: slam it"]},
			{"kind": "sfx_word", "at": 0.0, "for": 1.0, "text": "BZZ-CLACK", "anchor": "warden"},
		]},
	"brood_warden_reveal": {"priority": 2, "on": "warden_reveal", "world_id": 2, "mounting": "sinkhole",
		"full": [
			{"kind": "card", "at": 0.0, "for": 3.0, "slot": "left_top", "accent": "ANCIENT",
				"card": ["BROOD WARDEN", "Caisson tender", "Ram", "the iron plate", "Listen", "for the reply"]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.4, "slot": "left_top", "accent": "ANCIENT",
				"card": ["BROOD WARDEN", "Ram the iron plate"]},
		]},
	"kest_freed": {"priority": 2, "pilot": "kest", "on": "rescue", "world_id": 2, "quests": ["kest", "dig"],
		"full": [
			{"kind": "panels", "at": 0.3, "for": 5.3,
				"texts": ["The cage. Measured twice before opening.", ["She hovered over the latch. Then committed.", "Fuse lit. Dramatic pause. Clean exit."],
					["Moss packed a longer fuse.", "Moss packed spare chalk for her.", "Moss knew she would wait for the count."]]},
		],
		"short": [
			{"kind": "stamp", "at": 0.2, "for": 1.4, "text": "BACK ON SHIFT", "colour": "ARC"},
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
			{"kind": "card", "at": 0.2, "for": 2.4, "slot": "left_low", "accent": "ANCIENT", "card": ["THE WAKING", "Buried excavator · Dig shift"]},
		],
		"short": [
			{"kind": "card", "at": 0.1, "for": 1.3, "slot": "left_low", "accent": "ANCIENT", "card": ["THE WAKING", "Woken. Again."]},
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
	"hand_warden_reveal": {"priority": 2, "on": "warden_reveal", "world_id": 3,
		"full": [
			{"kind": "card", "at": 0.0, "for": 2.8, "slot": "left_top", "accent": "ANCIENT", "card": ["MIND WARDEN", "Watches your habits"]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.4, "slot": "left_top", "accent": "ANCIENT", "card": ["MIND WARDEN", "Watches your habits"]},
		]},
	"tally_freed": {"priority": 2, "pilot": "tally", "on": "rescue", "world_id": 3, "quests": ["isles", "tally"],
		"full": [
			{"kind": "panels", "at": 0.3, "for": 5.3,
				"texts": ["The cage. Lock picked before the latch cooled.", ["Key ring accounted for. Circuit back online.", "Tally checked the wire log. Three lines short."],
					["Moss packed fresh jumper clips.", "Moss packed an honest ledger.", "Moss kept the switchboard warm."]]},
		],
		"short": [
			{"kind": "stamp", "at": 0.2, "for": 1.4, "text": "BACK ON SHIFT", "colour": "ARC"},
		]},
	"crown_handoff": {"priority": 0, "on": "handoff", "world_id": 3,
		"full": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "NEXT: THE CROWN", "colour": "ARC"},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "NEXT: THE CROWN", "colour": "ARC"},
		]},
	"highdraft_clear": {"priority": 0, "on": "stage_clear", "world_id": 3,
		"full": [
			{"kind": "stamp", "at": 0.0, "for": 1.4, "text": "SHIFT COMPLETE", "colour": "AMBER"},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.2, "text": "SHIFT COMPLETE", "colour": "AMBER"},
		]},
	"mind_arrival": {"priority": 3, "on": "arrival", "boss": "mind",
		"world": {"full": [{"kind": "glance", "anchor": "warden", "seconds": 0.9}],
			"short": [{"kind": "glance", "anchor": "warden", "seconds": 0.7}]},
		"full": [
			{"kind": "speed_lines", "at": 0.0, "for": 0.9, "colour": "ANCIENT"},
			{"kind": "card", "at": 0.2, "for": 2.4, "slot": "left_low", "accent": "ANCIENT", "card": ["THE MIND", "The Foreman · Crown Works", "Likes", "you"]},
		],
		"short": [
			{"kind": "card", "at": 0.1, "for": 1.3, "slot": "left_low", "accent": "ANCIENT", "card": ["THE MIND", "On schedule", "Likes", "you"]},
		]},
	"mind_phase_2": {"priority": 3, "on": "phase", "boss": "mind", "phases": [2],
		"world": {"full": [{"kind": "glance", "anchor": "warden", "seconds": 0.7}], "short": [{"kind": "glance", "anchor": "warden", "seconds": 0.6}]},
		"full": [
			{"kind": "caption", "at": 0.0, "for": 1.6, "slot": "left_low",
				"text": ["Finger 04 clocks out. The Foreman adjusts the forecast.", "It learned your favourite turn. Polite of it.", "Foreman: \"Pivot noted. Realigning the deck.\""]},
		],
		"short": [
			{"kind": "caption", "at": 0.0, "for": 1.2, "slot": "left_low",
				"text": ["Finger 04 clocks out. The Foreman adjusts the forecast.", "It learned your favourite turn. Polite of it.", "Foreman: \"Pivot noted. Realigning the deck.\""]},
		]},
	"mind_phase_3": {"priority": 3, "on": "phase", "boss": "mind", "phases": [3],
		"world": {"full": [{"kind": "glance", "anchor": "warden", "seconds": 0.7}], "short": [{"kind": "glance", "anchor": "warden", "seconds": 0.6}]},
		"full": [
			{"kind": "caption", "at": 0.0, "for": 1.6, "slot": "left_low",
				"text": ["Key change. Even the Foreman heard the band lift.", "One finger left on the glove. No action required.", "Foreman: \"Scaling output. Thank you for your patience.\""]},
		],
		"short": [
			{"kind": "caption", "at": 0.0, "for": 1.2, "slot": "left_low",
				"text": ["Key change. Even the Foreman heard the band lift.", "One finger left on the glove. No action required.", "Foreman: \"Scaling output. Thank you for your patience.\""]},
		]},
	"mind_hired": {"priority": 3, "on": "rout", "boss": "mind", "settle": 0.64, "quiet": 0.48,
		"world": COLLAPSE, "fall": {"twist": -0.65, "tilt": 1.42, "travel": 4.8, "lift": 1.35, "sink": 0.12},
		"full": [
			{"kind": "stamp", "at": LAND, "for": 0.92, "text": "HIRED", "colour": "AMBER", "slot": "centre", "anchor": "wreck"},
		],
		"short": [{"kind": "stamp", "at": LAND_SHORT, "for": 0.68, "text": "HIRED", "colour": "AMBER", "slot": "centre", "anchor": "wreck"}]},
}


static func has(id: String) -> bool:
	return ROWS.has(id)


static func row(id: String) -> Dictionary:
	return ROWS.get(id, {})


static func priority(id: String) -> int:
	return int(row(id).get("priority", 0))


static func pieces(id: String, short: bool) -> Array:
	return row(id).get("short" if short else "full", [])


static func length(id: String, short: bool) -> float:
	var end := 0.0
	for piece in pieces(id, short):
		end = maxf(end, float(piece.at) + float(piece["for"]))
	return end + float(row(id).get("settle", 0.0))


static func pick(value, run_seed: int, salt: String):
	if not value is Array:
		return value
	var options: Array = value
	if options.is_empty():
		return ""
	return options[absi(hash([run_seed, salt])) % options.size()]


static func resolve(id: String, short: bool, run_seed: int) -> Array:
	var out: Array = []
	var list := pieces(id, short)
	for i in list.size():
		var piece: Dictionary = list[i].duplicate(true)
		var salt := "%s:%d" % [id, i]
		if piece.has("text"):
			piece.text = String(pick(piece.text, run_seed, salt))
		if piece.has("texts"):
			var texts: Array = []
			for j in piece.texts.size():
				texts.append(String(pick(piece.texts[j], run_seed, "%s:%d" % [salt, j])))
			piece.texts = texts
		out.append(piece)
	return out


static func lines(id: String) -> Array:
	var out: Array = []
	for form in ["full", "short"]:
		for piece in row(id).get(form, []):
			for field in piece.get("card", []):
				out.append(field)
			for key in ["text", "texts"]:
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
