extends RefCounted

const SEEN_PREFIX := "flourish:"
const MAX_SECONDS := 6.0
const MAX_SHORT_SECONDS := 2.5
const PANEL_STEP := 0.6
const LINE_WORD_CAP := 14
const SLOTS := ["left_top", "left_low", "column", "centre"]
const KINDS := ["card", "stamp", "caption", "panels", "sfx_word", "speed_lines", "inset"]

const ROWS := {
	"cold_open": {"priority": 1,
		"full": [
			{"kind": "caption", "at": 0.0, "for": 2.0, "slot": "left_low",
				"text": ["Dawn. Probably a Tuesday.", "Dawn. Definitely a Wednesday.", "Dawn. The kettle is on."]},
			{"kind": "caption", "at": 2.0, "for": 2.0, "slot": "left_low",
				"text": ["Moss's shift note: bring the runner back up.", "Moss's shift note: seals first. Then the runner.",
					"Moss's shift note: nothing's out of place. Yet.", "Moss's shift note: very tidy out there. Boots on."]},
			{"kind": "card", "at": 0.6, "for": 4.4, "slot": "left_top",
				"card": ["PUMP CREW", "Card 0417 · Spillway shift", "Clocked in", "06:00", "Hands on shift", "all", "Runner", "not back yet"]},
			{"kind": "stamp", "at": 1.4, "for": 2.0, "text": "CLOCKED IN", "colour": "AMBER"},
			{"kind": "sfx_word", "at": 1.4, "for": 1.2, "text": "KA-CHUNK", "at_share": Vector2(0.62, 0.34)},
			{"kind": "caption", "at": 4.2, "for": 1.4, "slot": "left_low",
				"text": ["Moss packed a spare card.", "Moss packed a spare thermos.", "Moss packed two. Just in case.", "Moss packed a broom. For after."]},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.8, "text": "CLOCKED IN", "colour": "AMBER"},
			{"kind": "sfx_word", "at": 0.0, "for": 1.0, "text": "KA-CHUNK", "at_share": Vector2(0.62, 0.34)},
		]},
	"rivet_freed": {"priority": 2,
		"full": [
			{"kind": "sfx_word", "at": 0.0, "for": 1.2, "text": "KLANG", "anchor": "cage"},
			{"kind": "panels", "at": 0.3, "for": 5.3,
				"texts": ["The cage. Opened from inside.", ["They measured the bars. Twice.", "Visor up. Tiny proud eyes."],
					["Moss packed spare lenses.", "Moss packed a spare visor.", "Moss had a feeling."]]},
			{"kind": "stamp", "at": 1.8, "for": 2.2, "text": "BACK ON SHIFT", "colour": "ARC"},
		],
		"short": [
			{"kind": "sfx_word", "at": 0.0, "for": 1.0, "text": "KLANG", "anchor": "cage"},
			{"kind": "stamp", "at": 0.2, "for": 1.4, "text": "BACK ON SHIFT", "colour": "ARC"},
		]},
	"flume_warden_reveal": {"priority": 2,
		"full": [
			{"kind": "card", "at": 0.0, "for": 4.2, "slot": "left_top",
				"card": ["MELTDOWN WARDEN", "Reactor · flume shift", "Core temp", "yes", "Slag lane", "hot. Jump it.", "Overtime", "unpaid"]},
			{"kind": "sfx_word", "at": 0.2, "for": 1.2, "text": "FWOOMP", "anchor": "warden"},
			{"kind": "caption", "at": 2.6, "for": 2.2, "slot": "left_low",
				"text": ["Nobody told it the shift ended.", "It runs hot. It means well.", "Reactor family. Never misses a shift."]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.4, "slot": "left_top", "card": ["MELTDOWN WARDEN", "Slag lane: jump it"]},
			{"kind": "sfx_word", "at": 0.0, "for": 1.0, "text": "FWOOMP", "anchor": "warden"},
		]},
	"bowl_handoff": {"priority": 1,
		"full": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "GATES OPEN", "colour": "ARC"},
			{"kind": "caption", "at": 0.4, "for": 2.0, "slot": "left_low", "text": "Next stop: the Slag Bowl. Noon."},
			{"kind": "sfx_word", "at": 2.0, "for": 1.4, "text": "HONK", "at_share": Vector2(0.70, 0.32)},
			{"kind": "caption", "at": 2.4, "for": 2.2, "slot": "left_low",
				"text": ["Brindle is on the clock. He rounded it up.", "Somewhere, a badger clears his throat.", "The Fleet is on schedule. Early, in fact."]},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "NEXT: SLAG BOWL", "colour": "ARC"},
			{"kind": "sfx_word", "at": 0.6, "for": 1.0, "text": "HONK", "at_share": Vector2(0.70, 0.32)},
		]},
	"spillway_clear": {"priority": 0,
		"full": [
			{"kind": "card", "at": 0.0, "for": 2.6, "slot": "left_top",
				"card": ["SPILLWAY WORKS", "World one · shift log", "Pumps", "running", "Seals", "holding", "Overtime", "logged, not paid"]},
			{"kind": "stamp", "at": 2.6, "for": 1.4, "text": "SHIFT COMPLETE", "colour": "AMBER"},
			{"kind": "caption", "at": 4.0, "for": 2.0, "slot": "left_low", "text": [
				"Shift log: seals checked. Gauges agree, for once.",
				"Shift log: dam held. Flume drained. Weather blamed.",
				"Shift log: pumps running. The river kept its side of it."]},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.2, "text": "SHIFT COMPLETE", "colour": "AMBER"},
			{"kind": "caption", "at": 1.2, "for": 1.3, "slot": "left_low", "text": [
				"Shift log: seals checked. Gauges agree, for once.",
				"Shift log: dam held. Flume drained. Weather blamed.",
				"Shift log: pumps running. The river kept its side of it."]},
		]},
	"brindle_arrival": {"priority": 3, "on": "arrival", "boss": "brindle",
		"world": {"full": [{"kind": "rise", "at": 0.0, "seconds": 1.4}, {"kind": "glance", "anchor": "ship", "seconds": 0.9},
				{"kind": "slow", "at": 0.15, "for": 0.7, "scale": 0.3}],
			"short": [{"kind": "glance", "anchor": "ship", "seconds": 0.7}]},
		"full": [
			{"kind": "speed_lines", "at": 0.0, "for": 0.9},
			{"kind": "sfx_word", "at": 0.1, "for": 1.0, "text": "HONK", "anchor": "ship"},
			{"kind": "inset", "at": 0.15, "for": 0.7, "anchor": "ship_body", "home": "ship", "toward": "arena"},
			{"kind": "card", "at": 0.2, "for": 2.7, "slot": "left_low",
				"card": ["ADMIRAL BRINDLE", "Badger · Furnace Fleet", "Ship", "the Requisition", "Schedule", "kept to the minute", "Retreat", "filed in advance"]},
			{"kind": "sfx_word", "at": 1.4, "for": 0.9, "text": "CHUNK", "anchor": "ship"},
		],
		"short": [
			{"kind": "sfx_word", "at": 0.0, "for": 0.9, "text": "HONK", "anchor": "ship"},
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
	"brindle_rout": {"priority": 3, "on": "rout", "boss": "brindle",
		"world": {"full": [{"kind": "eject", "at": 0.0, "seconds": 1.8}], "short": [{"kind": "eject", "at": 0.0, "seconds": 1.1}]},
		"full": [
			{"kind": "sfx_word", "at": 0.0, "for": 0.9, "text": "FWOOMP", "anchor": "scooter"},
			{"kind": "stamp", "at": 0.0, "for": 1.5, "text": "ROUTED", "colour": "AMBER", "slot": "centre"},
			{"kind": "caption", "at": 0.3, "for": 2.1, "slot": "left_low",
				"text": ["A tactical withdrawal. (Rounded up.)", "Brindle: \"Noted.\"", "The Admiral departs. On schedule."]},
		],
		"short": [
			{"kind": "sfx_word", "at": 0.0, "for": 0.8, "text": "FWOOMP", "anchor": "scooter"},
			{"kind": "stamp", "at": 0.3, "for": 0.9, "text": "ROUTED", "colour": "AMBER", "slot": "centre"},
		]},
	"tarn_sign_on": {"priority": 3, "on": "sign_on", "boss": "brindle", "earned": "brindle_routed",
		"full": [
			{"kind": "card", "at": 0.0, "for": 2.0, "slot": "left_top",
				"card": ["TARN", "New pilot, claw bruiser", "Temperament", "gentle", "Machine", "is not", "Claws issued", "none"]},
			{"kind": "stamp", "at": 0.0, "for": 2.0, "text": "HIRED", "colour": "AMBER"},
			{"kind": "caption", "at": 0.3, "for": 1.7, "slot": "left_low", "text": ["Start date: today. Claw: own.", "Paperwork: one claw, unissued.", "Shift starts now. Gloves optional."]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.6, "slot": "left_top", "card": ["TARN", "New pilot"]},
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "HIRED", "colour": "AMBER"},
		]},
	"dig_cold_open": {"priority": 1, "on": "cold_open", "world_id": 2,
		"full": [
			{"kind": "caption", "at": 0.0, "for": 2.0, "slot": "left_low",
				"text": ["Noon. Underground, so nobody checked.", "Noon. The upper bench is ticking.", "Noon. Six lamps on the rack. Seven lit."]},
			{"kind": "caption", "at": 2.0, "for": 2.0, "slot": "left_low",
				"text": ["Moss's shift note: mind the floor. It knocks back.", "Moss's shift note: bring the kestrel up. Watch the seams.",
					"Moss's shift note: chalk the drifts. Do not wake the drill."]},
			{"kind": "card", "at": 0.6, "for": 4.4, "slot": "left_top", "accent": "AMBER",
				"card": ["DIG CREW", "Card 0418 · Upper bench", "Clocked in", "12:00", "Lamps", "7 of 6", "Floor", "knocking politely"]},
			{"kind": "stamp", "at": 1.4, "for": 2.0, "text": "BENCH OPEN", "colour": "AMBER"},
			{"kind": "sfx_word", "at": 1.4, "for": 1.2, "text": "CLANK", "at_share": Vector2(0.62, 0.34)},
			{"kind": "caption", "at": 4.2, "for": 1.4, "slot": "left_low",
				"text": ["Moss packed spare chalk.", "Moss packed a spare lamp. Just in case.", "Moss packed earplugs. For lower down."]},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.8, "text": "BENCH OPEN", "colour": "AMBER"},
			{"kind": "sfx_word", "at": 0.0, "for": 1.0, "text": "CLANK", "at_share": Vector2(0.62, 0.34)},
		]},
	"swarm_warden_reveal": {"priority": 2, "on": "warden_reveal", "world_id": 2,
		"full": [
			{"kind": "card", "at": 0.0, "for": 4.2, "slot": "left_top", "accent": "ANCIENT",
				"card": ["SWARM WARDEN", "Maintenance crew · Dig shift", "Triangles", "identical", "Guard rack", "bowl through it", "Harmony", "locked in unison"]},
			{"kind": "sfx_word", "at": 0.2, "for": 1.2, "text": "BZZ-CLACK", "anchor": "warden"},
			{"kind": "caption", "at": 2.6, "for": 2.2, "slot": "left_low",
				"text": ["It counts and it carries. Break the chord.", "Every triangle filed in triplicate. Roll straight through.",
					"The excavator's maintenance crew. Still clocking hours."]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.4, "slot": "left_top", "accent": "ANCIENT", "card": ["SWARM WARDEN", "Guard rack: bowl through"]},
			{"kind": "sfx_word", "at": 0.0, "for": 1.0, "text": "BZZ-CLACK", "anchor": "warden"},
		]},
	"kest_freed": {"priority": 2, "on": "rescue", "world_id": 2, "quests": ["kest", "dig"],
		"full": [
			{"kind": "sfx_word", "at": 0.0, "for": 1.2, "text": "WHUMP", "anchor": "cage"},
			{"kind": "panels", "at": 0.3, "for": 5.3,
				"texts": ["The cage. Measured twice before opening.", ["She hovered over the latch. Then committed.", "Fuse lit. Dramatic pause. Clean exit."],
					["Moss packed a longer fuse.", "Moss packed spare chalk for her.", "Moss knew she would wait for the count."]]},
			{"kind": "stamp", "at": 1.8, "for": 2.2, "text": "BACK ON SHIFT", "colour": "ARC"},
		],
		"short": [
			{"kind": "sfx_word", "at": 0.0, "for": 1.0, "text": "WHUMP", "anchor": "cage"},
			{"kind": "stamp", "at": 0.2, "for": 1.4, "text": "BACK ON SHIFT", "colour": "ARC"},
		]},
	"waking_handoff": {"priority": 1, "on": "handoff", "world_id": 2,
		"full": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "SHAFT OPEN", "colour": "ARC"},
			{"kind": "caption", "at": 0.4, "for": 2.0, "slot": "left_low", "text": "Next stop: the deep sinkhole. Afternoon."},
			{"kind": "sfx_word", "at": 2.0, "for": 1.4, "text": "KNOCK KNOCK", "at_share": Vector2(0.70, 0.32)},
			{"kind": "caption", "at": 2.4, "for": 2.2, "slot": "left_low",
				"text": ["Something under the bedrock knocked twice.", "The buried drill just rolled over in its sleep.",
					"All six lamps flickered. The seventh stayed steady."]},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "NEXT: SINKHOLE", "colour": "ARC"},
			{"kind": "sfx_word", "at": 0.6, "for": 1.0, "text": "KNOCK", "at_share": Vector2(0.70, 0.32)},
		]},
	"dig_clear": {"priority": 0, "on": "world_clear", "world_id": 2,
		"full": [
			{"kind": "card", "at": 0.0, "for": 2.6, "slot": "left_top", "accent": "ANCIENT",
				"card": ["THE DIG", "World two · shift log", "Shaft", "quiet again", "Lamps", "seven on a six rack", "Floors", "counted downward"]},
			{"kind": "stamp", "at": 2.6, "for": 1.4, "text": "SHIFT COMPLETE", "colour": "AMBER"},
			{"kind": "caption", "at": 4.0, "for": 1.8, "slot": "left_low", "text": [
				"Shift log: pit inspected. Nobody has knocked since.",
				"Shift log: seven lamps racked. Only six were issued.",
				"Shift log: bedrock holding. Moss packed fresh chalk."]},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.2, "text": "SHIFT COMPLETE", "colour": "AMBER"},
			{"kind": "caption", "at": 1.2, "for": 1.3, "slot": "left_low", "text": [
				"Shift log: pit inspected. Nobody has knocked since.",
				"Shift log: seven lamps racked. Only six were issued.",
				"Shift log: bedrock holding. Moss packed fresh chalk."]},
		]},
	"waking_arrival": {"priority": 3, "on": "arrival", "boss": "waking",
		"world": {"full": [{"kind": "glance", "anchor": "warden", "seconds": 0.9},
				{"kind": "slow", "at": 0.15, "for": 0.7, "scale": 0.3}],
			"short": [{"kind": "glance", "anchor": "warden", "seconds": 0.7}]},
		"full": [
			{"kind": "speed_lines", "at": 0.0, "for": 0.9, "colour": "ANCIENT"},
			{"kind": "sfx_word", "at": 0.1, "for": 1.0, "text": "KNOCK KNOCK", "anchor": "warden"},
			{"kind": "inset", "at": 0.15, "for": 0.7, "anchor": "boss_body", "home": "warden", "toward": "ball"},
			{"kind": "card", "at": 0.2, "for": 2.7, "slot": "left_low", "accent": "ANCIENT",
				"card": ["THE WAKING", "Buried excavator · Dig shift", "Floors", "three, briefly", "Crew", "still fitting plates", "Preference", "five more minutes"]},
			{"kind": "sfx_word", "at": 1.4, "for": 0.9, "text": "KRAAK", "anchor": "warden"},
		],
		"short": [
			{"kind": "sfx_word", "at": 0.0, "for": 0.9, "text": "KNOCK KNOCK", "anchor": "warden"},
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
	"waking_rout": {"priority": 3, "on": "rout", "boss": "waking",
		"world": {"full": [{"kind": "glance", "anchor": "warden", "seconds": 1.0}], "short": [{"kind": "glance", "anchor": "warden", "seconds": 0.7}]},
		"full": [
			{"kind": "sfx_word", "at": 0.0, "for": 0.9, "text": "THOOM", "anchor": "warden"},
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "STILLED", "colour": "AMBER", "slot": "centre"},
			{"kind": "caption", "at": 0.3, "for": 2.1, "slot": "left_low",
				"text": ["It only wanted to sleep. Granted.", "The knocking stops. Back to bed, old drill.", "Pit quiet. Moss packed earplugs for nothing."]},
		],
		"short": [
			{"kind": "sfx_word", "at": 0.0, "for": 0.8, "text": "THOOM", "anchor": "warden"},
			{"kind": "stamp", "at": 0.2, "for": 1.0, "text": "STILLED", "colour": "AMBER", "slot": "centre"},
		]},
	"highdraft_cold_open": {"priority": 1, "on": "cold_open", "world_id": 3,
		"full": [
			{"kind": "caption", "at": 0.0, "for": 2.0, "slot": "left_low",
				"text": ["Golden hour. Mind the gap.", "Golden hour. West cable holding a note.", "Golden hour. Every bearing ends at the Crown."]},
			{"kind": "caption", "at": 2.0, "for": 2.0, "slot": "left_low",
				"text": ["Moss's shift note: nets under every gap. Watch the crosswind.", "Moss's shift note: bring the wire-tapper back. Keep your hat.",
					"Moss's shift note: wind takes wrenches. Check your pockets."]},
			{"kind": "card", "at": 0.6, "for": 4.4, "slot": "left_top", "accent": "AMBER",
				"card": ["DECK CREW", "Card 0419 · Cableway shift", "Clocked in", "16:30", "Nets", "rigged", "Crown Spire", "straight ahead"]},
			{"kind": "stamp", "at": 1.4, "for": 2.0, "text": "LINES RIGGED", "colour": "AMBER"},
			{"kind": "sfx_word", "at": 1.4, "for": 1.2, "text": "TWANG", "at_share": Vector2(0.62, 0.34)},
			{"kind": "caption", "at": 4.2, "for": 1.4, "slot": "left_low",
				"text": ["Moss packed spare spoons.", "Moss packed a lanyard for the wrench.", "Moss packed warm tea. Wind cuts up here."]},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.8, "text": "LINES RIGGED", "colour": "AMBER"},
			{"kind": "sfx_word", "at": 0.0, "for": 1.0, "text": "TWANG", "at_share": Vector2(0.62, 0.34)},
		]},
	"hand_warden_reveal": {"priority": 2, "on": "warden_reveal", "world_id": 3,
		"full": [
			{"kind": "card", "at": 0.0, "for": 4.2, "slot": "left_top", "accent": "ANCIENT",
				"card": ["MIND HAND", "Foreman guard · Highdraft shift", "Optic", "following you", "Motif", "quoted one note wrong", "Posture", "break it fast"]},
			{"kind": "sfx_word", "at": 0.2, "for": 1.2, "text": "PING", "anchor": "warden"},
			{"kind": "caption", "at": 2.6, "for": 2.2, "slot": "left_low",
				"text": ["It holds the island up and watches your habits.", "Jointed, polite, and taking notes on your turns.",
					"One note off on purpose. Switch your line."]},
		],
		"short": [
			{"kind": "card", "at": 0.0, "for": 1.4, "slot": "left_top", "accent": "ANCIENT", "card": ["MIND HAND", "Watches your habits"]},
			{"kind": "sfx_word", "at": 0.0, "for": 1.0, "text": "PING", "anchor": "warden"},
		]},
	"tally_freed": {"priority": 2, "on": "rescue", "world_id": 3, "quests": ["isles", "tally"],
		"full": [
			{"kind": "sfx_word", "at": 0.0, "for": 1.2, "text": "CLACK", "anchor": "cage"},
			{"kind": "panels", "at": 0.3, "for": 5.3,
				"texts": ["The cage. Lock picked before the latch cooled.", ["Key ring accounted for. Circuit back online.", "Tally checked the wire log. Three lines short."],
					["Moss packed fresh jumper clips.", "Moss packed an honest ledger.", "Moss kept the switchboard warm."]]},
			{"kind": "stamp", "at": 1.8, "for": 2.2, "text": "BACK ON SHIFT", "colour": "ARC"},
		],
		"short": [
			{"kind": "sfx_word", "at": 0.0, "for": 1.0, "text": "CLACK", "anchor": "cage"},
			{"kind": "stamp", "at": 0.2, "for": 1.4, "text": "BACK ON SHIFT", "colour": "ARC"},
		]},
	"crown_handoff": {"priority": 0, "on": "handoff", "world_id": 3,
		"full": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "CROWN OPEN", "colour": "ARC"},
			{"kind": "caption", "at": 0.4, "for": 2.0, "slot": "left_low", "text": "Next stop: the Crown Spire. Dusk."},
			{"kind": "sfx_word", "at": 2.0, "for": 1.4, "text": "HMMMM", "at_share": Vector2(0.70, 0.32)},
			{"kind": "caption", "at": 2.4, "for": 2.2, "slot": "left_low",
				"text": ["The Foreman scheduled this meeting. On time.", "One cable left. The Mind is already waiting.",
					"Dusk on the Spire. Leave the time blank."]},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.6, "text": "NEXT: THE CROWN", "colour": "ARC"},
			{"kind": "sfx_word", "at": 0.6, "for": 1.0, "text": "HMMMM", "at_share": Vector2(0.70, 0.32)},
		]},
	"highdraft_clear": {"priority": 0, "on": "stage_clear", "world_id": 3,
		"full": [
			{"kind": "card", "at": 0.0, "for": 2.6, "slot": "left_top", "accent": "ANCIENT",
				"card": ["THE HIGHDRAFT", "World three · shift log", "Cables", "holding a note", "Nets", "caught three spoons", "Crown gate", "open above"]},
			{"kind": "stamp", "at": 2.6, "for": 1.4, "text": "SHIFT COMPLETE", "colour": "AMBER"},
			{"kind": "caption", "at": 4.0, "for": 1.8, "slot": "left_low", "text": [
				"Highdraft watch: west cable hums. Crown Spire ahead.",
				"Highdraft watch: wind took a wrench. Sent back spoons.",
				"Highdraft watch: last net rigged. The Foreman is waiting."]},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.2, "text": "SHIFT COMPLETE", "colour": "AMBER"},
			{"kind": "caption", "at": 1.2, "for": 1.3, "slot": "left_low", "text": [
				"Highdraft watch: west cable hums. Crown Spire ahead.",
				"Highdraft watch: wind took a wrench. Sent back spoons.",
				"Highdraft watch: last net rigged. The Foreman is waiting."]},
		]},
	"mind_arrival": {"priority": 3, "on": "arrival", "boss": "mind",
		"world": {"full": [{"kind": "glance", "anchor": "warden", "seconds": 0.9},
				{"kind": "slow", "at": 0.15, "for": 0.7, "scale": 0.3}],
			"short": [{"kind": "glance", "anchor": "warden", "seconds": 0.7}]},
		"full": [
			{"kind": "speed_lines", "at": 0.0, "for": 0.9, "colour": "ANCIENT"},
			{"kind": "sfx_word", "at": 0.1, "for": 1.0, "text": "PING", "anchor": "warden"},
			{"kind": "inset", "at": 0.15, "for": 0.7, "anchor": "boss_body", "home": "warden", "toward": "ball"},
			{"kind": "card", "at": 0.2, "for": 2.7, "slot": "left_low", "accent": "ANCIENT",
				"card": ["THE MIND", "The Foreman · Crown Works", "Status", "aligned", "Waste", "designed out", "Likes", "you"]},
			{"kind": "sfx_word", "at": 1.4, "for": 0.9, "text": "CLICK", "anchor": "warden"},
		],
		"short": [
			{"kind": "sfx_word", "at": 0.0, "for": 0.9, "text": "PING", "anchor": "warden"},
			{"kind": "card", "at": 0.1, "for": 1.3, "slot": "left_low", "accent": "ANCIENT",
				"card": ["THE MIND", "On schedule", "Likes", "you"]},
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
	"mind_hired": {"priority": 3, "on": "rout", "boss": "mind",
		"world": {"full": [{"kind": "glance", "anchor": "warden", "seconds": 1.0}], "short": [{"kind": "glance", "anchor": "warden", "seconds": 0.7}]},
		"full": [
			{"kind": "sfx_word", "at": 0.0, "for": 0.9, "text": "KA-CHUNK", "anchor": "warden"},
			{"kind": "stamp", "at": 0.0, "for": 1.8, "text": "HIRED", "colour": "AMBER", "slot": "centre"},
			{"kind": "caption", "at": 0.3, "for": 2.1, "slot": "left_low",
				"text": [
					"Foreman: \"Humbled to announce I have accepted a position on the crew.\"",
					"Foreman: \"I am humbled to announce my transition to hands-on crew.\"",
					"Foreman: \"Humbled to announce a new chapter. Leave the time blank.\""]},
		],
		"short": [
			{"kind": "stamp", "at": 0.0, "for": 1.4, "text": "HIRED", "colour": "AMBER", "slot": "centre"},
			{"kind": "caption", "at": 0.2, "for": 1.2, "slot": "left_low",
				"text": [
					"Foreman: \"Humbled to announce I have accepted a position on the crew.\"",
					"Foreman: \"I am humbled to announce my transition to hands-on crew.\"",
					"Foreman: \"Humbled to announce a new chapter. Leave the time blank.\""]},
		]},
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
	return end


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
