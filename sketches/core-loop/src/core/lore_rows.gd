extends RefCounted

const EXCHANGE_LINE_WORD_CAP := 14
const FIELD_NOTE_WORD_CAP := 40
const INTRO_LINE_WORD_CAP := 12
const CALL_LINE_WORD_CAP := 12
const CALL_FRESH_S := 4.0
const CALL_GAP_S := 20.0
const CALL_LOW_HULL := 0.3
const SPEAKERS := {
	"moss": "Moss", "pump_crew": "Pump crew", "flume_crew": "Flume crew", "signal_crew": "Signal crew",
	"brindle": "Brindle", "mind": "The Foreman",
	"sable": "Sable", "rivet": "Rivet", "kest": "Kest", "tarn": "Tarn", "tally": "Tally", "cannon": "Cannon",
	"dig_crew": "Dig crew", "bench_crew": "Bench crew", "caisson_crew": "Caisson crew",
	"roost_crew": "Roost crew", "crown_watch": "Crown watch",
	"kiln_crew": "Kiln crew", "governor": "The Governor",
	"waking": "The Waking", "patch": "Patch", "unsigned": "Unsigned",
}

const W1_SPEAKER_IDS := [
	"moss", "pump_crew", "flume_crew", "signal_crew",
	"brindle", "mind",
	"sable", "rivet", "kest", "tarn", "tally", "cannon",
]

const SITE_CREWS := {"1-1": "pump_crew", "1-2": "flume_crew"}
const WORLD_SITE_CREWS := {
	"1-1": "pump_crew", "1-2": "flume_crew",
	"2-1": "dig_crew", "2-2": "caisson_crew",
	"3-1": "roost_crew", "3-2": "crown_watch",
	"4-1": "kiln_crew", "4-2": "kiln_crew",
}
const WORLD_SPEAKER_ALIASES := {
	"Deck crew": "roost_crew",
	"Net crew": "roost_crew",
	"Crown crew": "crown_watch",
	"Mind": "mind",
	"Waking": "waking",
}

const CALLS := [
	{"id": "call.spillway.camp", "on": "activity_done", "arg": [0, "enemy_camp"], "world": 1, "speaker": "pump_crew",
		"text": ["Outpost's quiet. We called it quiet last week too.", "Outpost's down. We'll write that in pencil, in case.", "Outpost's clear. Their brew's still hot. We'll mind it."]},
	{"id": "call.spillway.relay", "on": "activity_done", "arg": [0, "hold_the_relay"], "world": 1, "speaker": "pump_crew",
		"text": ["Relay's back. It never stopped sending. Nobody says to whom.", "Relay's up. Signal's clean. Cleaner than we ever got it.", "Relay's ours again. Still sending somewhere. We're listening."]},
	{"id": "call.spillway.surge", "on": "activity_done", "arg": [0, "surge_run"], "world": 1, "speaker": "flume_crew",
		"text": ["Sluice shut behind you. We never opened it.", "You beat the surge. The sluice shut itself. Polite of it.", "Surge spent. We'll mark the water line. Lower, for once."]},
	{"id": "call.spillway.gamble", "on": "trade_taken", "arg": [0, "trade_risk"], "world": 1, "speaker": "moss",
		"text": ["Keeper's gamble, was it? The kettle's on either way.", "A gamble. There's cake if it goes wrong.", "Took the gamble, then. My grandmother did too. Mostly won."]},
	{"id": "call.spillway.kindness", "on": "trade_taken", "arg": [0, "trade_safe"], "world": 1, "speaker": "mind",
		"text": ["We have saved your seat. Please be on time.", "Thank you. We already knew you would."]},
	{"id": "call.spillway.dam_warden", "on": "beacon_unsealed", "arg": [0, 1], "world": 1, "speaker": "pump_crew",
		"text": ["Gates open on our count now. We count on fingers.", "Warden's down. Gates answer to us again. Mostly.", "That's the Warden off shift. We'll take the gates from here."]},
	{"id": "call.spillway.flume_warden", "on": "beacon_unsealed", "arg": [0, 2], "world": 1, "speaker": "flume_crew",
		"text": ["Gate's yours. Brindle's crane just turned our way.", "We're sending Brindle his water back. Mind the steam.", "Flume's clear. That's the Admiral's kettle boiling up ahead."]},
	{"id": "call.spillway.low_hull", "on": "player_hit", "when": "low_hull", "world": 1, "speaker": "moss",
		"text": ["That spare seal I packed. Left pocket. About now.", "Hull's thin. Spare plate's in the boot. I checked twice.", "Spare patch, under the seat. I tape it there every morning."]},
]


static func call_matches(row: Dictionary, event: String, args: Array) -> bool:
	if row["on"] != event:
		return false
	for key in ["arg", "at_least"]:
		if not row.has(key):
			continue
		var index := int(row[key][0])
		if args.size() <= index:
			return false
		if key == "arg" and args[index] != row[key][1]:
			return false
		if key == "at_least" and float(args[index]) < float(row[key][1]):
			return false
	return true


static func voice_of(row: Dictionary, include_w23 := true) -> String:
	var named := String(row.get("speaker", String(row.get("text", "")).get_slice(": ", 0)))
	var id = SPEAKERS.find_key(named)
	if id != null and (include_w23 or String(id) in W1_SPEAKER_IDS):
		return String(id)
	if not include_w23:
		return String(SITE_CREWS.get(row.get("zone", ""), "")) if row.get("subject", "") == "warden" else ""
	if WORLD_SPEAKER_ALIASES.has(named):
		return String(WORLD_SPEAKER_ALIASES[named])
	if row.get("kind", "") == "intro" or row.get("subject", "") == "warden":
		return String(WORLD_SITE_CREWS.get(row.get("zone", ""), ""))
	return ""


static func world_voice_of(row: Dictionary) -> String:
	return voice_of(row, true)


# The words alone. The name before them tells who speaks, and the plate shows that.
static func spoken(row: Dictionary) -> String:
	var text := String(row.get("text", ""))
	var named := text.get_slice(": ", 0)
	return text.trim_prefix(named + ": ") if SPEAKERS.find_key(named) != null or WORLD_SPEAKER_ALIASES.has(named) else text


static func call_text(row: Dictionary, run_seed: int) -> String:
	var text = row.get("text", "")
	if not text is Array:
		return String(text)
	var options: Array = text
	return "" if options.is_empty() else String(options[absi(hash([run_seed, String(row.get("id", ""))])) % options.size()])


static func call_signals() -> Array:
	var out: Array = []
	for row in CALLS:
		if not out.has(row["on"]):
			out.append(row["on"])
	return out


const CAMP_QUIPS := [
	{"id": "camp.quip.sable", "speaker": "sable", "pilot": "pylon_engineer",
		"text": ["Nice roll. I'd have launched off the lamp post.", "Gate's slow. I go over it. Don't tell Moss.", "The fence is a perfectly good ramp, you know."]},
	{"id": "camp.quip.rivet", "speaker": "rivet", "pilot": "runner_gunner",
		"text": ["Heard you roll past. Lovely. Which way's the fire?", "Felt that through the bench. Good shift coming.", "I'm already at the gate. Or a bench. Something wooden."]},
	{"id": "camp.quip.kest", "speaker": "kest", "pilot": "demolitions_caster",
		"text": ["Measured your line twice. You'll be fine. Probably.", "Still deciding about the tea. Don't wait for me.", "You went straight past. I'd have circled first. Twice."]},
	{"id": "camp.quip.tarn", "speaker": "tarn", "pilot": "tarn",
		"text": ["Mind the bench. It's had a long day.", "Say sorry to the gate on your way out.", "Easy. The fire's only just got comfortable."]},
	{"id": "camp.quip.tally", "speaker": "tally", "pilot": "tally",
		"text": ["Rolled past at speed. Logged as present. Well done.", "One lap of camp. No charge. I checked.", "Ledger says you owe Moss a biscuit. Interest waived."]},
	{"id": "camp.quip.cannon", "speaker": "cannon", "pilot": "remembered_cannon",
		"text": ["Good roll. Very efficient. Sorry. Old habit.", "I used to count shots. Now I count biscuits.", "Nice line. I have told nobody. That is a compliment."]},
	{"id": "camp.quip.patch", "speaker": "patch", "pilot": "line_splicer",
		"text": ["Did three jobs before lunch. All of them were lunch.", "Your spanner's back. It was never gone. It was resting.", "Do not put me on the roster. Put me near tea."]},
]


static func camp_quip(class_id: String) -> Dictionary:
	for row in CAMP_QUIPS:
		if row["pilot"] == class_id:
			return row
	return {}


static func camp_quip_text(row: Dictionary, visit: int) -> String:
	var lines: Array = row.get("text", [])
	if lines.is_empty():
		return ""
	return String(lines[posmod(absi(hash(String(row.get("id", "")))) + visit, lines.size())])

const ROWS := [
	{
		"id": "lore.spillway.moss.spare", "kind": "exchange", "zone": "1-1",
		"exchange": "lore.spillway.exchange", "speaker": "Moss", "skippable": true,
		"text": "Packed you a spare seal. The river doesn't take promises.",
	},
	{
		"id": "lore.spillway.crew.leak", "kind": "exchange", "zone": "1-1",
		"exchange": "lore.spillway.exchange", "speaker": "Pump crew", "skippable": true,
		"text": "We fixed that leak yesterday.",
	},
	{
		"id": "lore.spillway.moss.yesterday", "kind": "exchange", "zone": "1-1",
		"exchange": "lore.spillway.exchange", "speaker": "Moss", "skippable": true,
		"text": "Yesterday's seal is in my bucket. Take today's.",
	},
	{
		"id": "lore.park_dam.note.gate_log", "kind": "field_note", "zone": "1-1", "fragment": "dam_era_gate_flags",
		"text": "Gate log: spillway gates opened four times before breakfast. Wheel chained. Chain still warm.",
	},
	{
		"id": "lore.park_dam.note.plumb", "kind": "field_note", "zone": "1-1", "fragment": "dam_era_survey_deck",
		"text": "Survey deck: plumb bob hangs toward the dam. Wind from the south. Bob reported to the foreman.",
	},
	{
		"id": "lore.park_dam.note.eye", "kind": "field_note", "zone": "1-1", "fragment": "ancient_eye_marks",
		"text": "Eye inspection: wind through the fin whistles one note. Crew tuned the compressor to match. Compressor now refuses other notes.",
	},
	{
		"id": "lore.park_dam.note.incline", "kind": "field_note", "zone": "1-1", "fragment": "dam_era_incline_tally",
		"text": "Incline ticket: brake shoes replaced. Bucket went down anyway. Bucket came back up full of river.",
	},
	{
		"id": "lore.park_dam.note.apron", "kind": "field_note", "zone": "1-1", "fragment": "dam_dedication_plaque",
		"text": "Toe apron stencil: STAND CLEAR OF THE FACE. Chalk tally underneath counts the balls that didn't.",
	},
	{
		"id": "lore.park_dam.note.fleet", "kind": "field_note", "zone": "1-1", "fragment": "dam_era_haul_sign",
		"text": "Fleet docket: east bench cleared for landing. Dam listed as surplus concrete. Relic listed twice.",
	},
	{
		"id": "lore.world_spillway.note.notice", "kind": "field_note", "zone": "1-1",
		"text": "Fleet notice, posted at both ends of the river: ALL WATER IS NOW INVENTORY. Below it, in chalk: Tell the river.",
	},
	{
		"id": "lore.spillway.note.shift", "kind": "field_note", "zone": "1-1",
		"text": "Shift log: intake cleared. Fleet took the spare grate. Fish now larger than permitted.",
	},
	{
		"id": "lore.spillway.note.handwheel", "kind": "field_note", "zone": "1-1",
		"text": "Maintenance tag: handwheel replaced with a serving tray. Turns fine. Return before supper.",
	},
	{
		"id": "lore.spillway.note.old_marks", "kind": "field_note", "zone": "1-1",
		"text": "Survey scrap: old flood marks inside the sealed housing. Outside stone is dry. Left the question on the next shift's sheet.",
	},
	{
		"id": "lore.spillway.note.shift_board", "kind": "field_note", "zone": "1-1",
		"text": "Shift board, pump house: FOREMAN column reads MIND. HANDS column wiped clean. Chalk dust under it is fresh every morning.",
	},
	{
		"id": "lore.spillway.note.gloves", "kind": "field_note", "zone": "1-1",
		"text": "Locker row: one pair of work gloves set out per shift. Nobody on the roster draws them. A fresh pair is laid out anyway.",
	},
	{
		"id": "lore.park_dam.intro.warden", "kind": "intro", "zone": "1-1", "subject": "warden",
		"text": "Warden on the dam. Gates open on its count, not ours.",
	},
	{
		"id": "lore.spillway.intro.brindle", "kind": "intro", "zone": "1-1", "subject": "brindle",
		"text": "Brindle: Your repair reserve is now Fleet inventory. Thank you.",
	},

	{
		"id": "lore.park_flume.crew.warm", "kind": "exchange", "zone": "1-2",
		"exchange": "lore.park_flume.exchange", "speaker": "Flume crew", "skippable": true,
		"text": "Water you let through the dam just delivered three cooked fish.",
	},
	{
		"id": "lore.park_flume.moss.flask", "kind": "exchange", "zone": "1-2",
		"exchange": "lore.park_flume.exchange", "speaker": "Moss", "skippable": true,
		"text": "Brindle's boiling the whole river. Good thing I packed you a flask.",
	},
	{
		"id": "lore.park_flume.crew.weir", "kind": "exchange", "zone": "1-2",
		"exchange": "lore.park_flume.exchange", "speaker": "Flume crew", "skippable": true,
		"text": "You filled it at the weir. We'll call it fish soup.",
	},
	{
		"id": "lore.park_flume.note.weir", "kind": "field_note", "zone": "1-2", "fragment": "dam_era_flume_survey",
		"text": "Weir gauge: reservoir steady. Flume carrying more than the weir lets through. Difference logged as rain. No rain.",
	},
	{
		"id": "lore.park_flume.note.bents", "kind": "field_note", "zone": "1-2", "fragment": "dam_era_trestle_tag",
		"text": "Trestle crew: bents numbered downhill. Count comes out one higher walking back up.",
	},
	{
		"id": "lore.park_flume.note.siphon", "kind": "field_note", "zone": "1-2", "fragment": "dam_era_siphon_plate",
		"text": "Siphon card: water goes under the hollow and comes up warmer. Pipe is cold the whole way.",
	},
	{
		"id": "lore.park_flume.note.milepost", "kind": "field_note", "zone": "1-2", "fragment": "dam_era_rim_milepost",
		"text": "Rim road milepost: someone painted the bend's depth on it. Crossed out. Painted deeper.",
	},
	{
		"id": "lore.park_flume.note.boom", "kind": "field_note", "zone": "1-2", "fragment": "dam_era_boom_tag",
		"text": "Crane boom log: boom 3 locked for the night. Found swung toward the tower by morning. Lock still on.",
	},
	{
		"id": "lore.park_flume.note.drum", "kind": "field_note", "zone": "1-2", "fragment": "headhouse_relic_plate",
		"text": "Head house log: flume poured onto the drum floor all shift. Floor dry by supper. Drains never fitted.",
	},
	{
		"id": "lore.park_flume.note.fleet", "kind": "field_note", "zone": "1-2",
		"text": "Fleet tally: flume flow, eleven hundred buckets an hour. Rounded to twelve. Crew asked where the hundred went.",
	},
	{
		"id": "lore.park_flume.note.wasteway", "kind": "field_note", "zone": "1-2", "fragment": "dam_era_wasteway_gauge",
		"text": "Wasteway log: weir dumped at first light. Chute ran full for a minute. Floor dry when the crew arrived. Gauge still reading high.",
	},
	{
		"id": "lore.park_flume.note.annex", "kind": "field_note", "zone": "1-2", "fragment": "dam_era_annex_dial",
		"text": "Annex shift: heat exchanger run cold all night to keep the relic calm. Coffee left on it came back boiling.",
	},
	{
		"id": "lore.park_flume.intro.warden", "kind": "intro", "zone": "1-2", "subject": "warden",
		"text": "Warden guards the head house. Brindle's waiting in the Slag Bowl.",
	},
	{
		"id": "lore.park_flume.intro.brindle", "kind": "intro", "zone": "1-2", "subject": "brindle",
		"text": "Brindle: A boiling flume. Twelve hundred tons of steam. Thank you.",
	},

	{
		"id": "lore.dig_entry.exchange.1", "kind": "exchange", "zone": "2-1",
		"exchange": "lore.dig_entry.exchange",
		"speaker": "Moss",
		"skippable": true,
		"text": "Brought spare lamps. Keep one for the walk back.",
	},
	{
		"id": "lore.dig_entry.exchange.2", "kind": "exchange", "zone": "2-1",
		"exchange": "lore.dig_entry.exchange",
		"speaker": "Dig crew",
		"skippable": true,
		"text": "The wall knocked first. We stopped calling it settling.",
	},
	{
		"id": "lore.dig_entry.exchange.3", "kind": "exchange", "zone": "2-1",
		"exchange": "lore.dig_entry.exchange",
		"speaker": "Moss",
		"skippable": true,
		"text": "Good. Put the tools down when it answers.",
	},
	{
		"id": "lore.park_pit.note.haul", "kind": "field_note", "zone": "2-1", "fragment": "mining_haul_grade",
		"text": "Haul road log: last truck down at shift end. Engine heard climbing all night. No truck at the top.",
	},
	{
		"id": "lore.park_pit.note.rope", "kind": "field_note", "zone": "2-1", "fragment": "mining_headframe_cage",
		"text": "Hoist ticket: rope paid out to the collar. Drum kept turning. Rope length now exceeds shaft.",
	},
	{
		"id": "lore.park_pit.note.devil", "kind": "field_note", "zone": "2-1", "fragment": "mining_tailings_pond",
		"text": "Dust devil report: spun up on bench 2, crossed the floor, climbed the haul road at posted speed.",
	},
	{
		"id": "lore.park_pit.note.seam", "kind": "field_note", "zone": "2-1", "fragment": "mining_bench_survey",
		"text": "Face survey: turquoise seam on the north wall moved a bench lower overnight. Survey pins stayed put.",
	},
	{
		"id": "lore.park_pit.note.belt", "kind": "field_note", "zone": "2-1", "fragment": "mining_dump_tally",
		"text": "Conveyor sign-out: belt stopped for lunch. Lunch tins arrived at the hoist house anyway.",
	},
	{
		"id": "lore.park_pit.note.fleet", "kind": "field_note", "zone": "2-1", "fragment": "mining_adit_docket",
		"text": "Fleet docket: drill barge assigned to bench 3. Pit listed as a hole, pre-dug. Crew credit withheld.",
	},
	{
		"id": "lore.dig_entry.note.1", "kind": "field_note", "zone": "2-1",
		"text": "Lamp tally: six issued, six returned, seven lit. Nobody has gone down to ask.",
	},
	{
		"id": "lore.dig_entry.note.2", "kind": "field_note", "zone": "2-1",
		"text": "Shift board: knock twice before drilling. Wait for the second knock to finish.",
	},
	{
		"id": "lore.dig_entry.note.3", "kind": "field_note", "zone": "2-1",
		"text": "Rail repair: bent axle replaced. Cart still leans toward the sealed tunnel.",
	},
	{
		"id": "lore.dig_entry.note.4", "kind": "field_note", "zone": "2-1",
		"text": "Lunch tin: KEEP CLOSED. Something below has learned the sound of the latch.",
	},
	{
		"id": "lore.dig_entry.note.5", "kind": "field_note", "zone": "2-1",
		"text": "Survey mark: measured the same shaft twice. Second measurement includes a landing.",
	},
	{
		"id": "lore.dig_entry.note.6", "kind": "field_note", "zone": "2-1",
		"text": "Lunch notice: tins stay above the ramp. Whoever collected yesterday's returns washed the lids from inside.",
	},
	{
		"id": "lore.dig_entry.note.hoist_bell", "kind": "field_note", "zone": "2-1",
		"text": "Hoist bell log: rung for crew up, rung for crew down. Nobody rode. Bell rope worn smooth at a height no crew could reach.",
	},
	{
		"id": "lore.dig_entry.intro.warden", "kind": "intro", "zone": "2-1",
		"subject": "warden",
		"text": "Crew notice: borrowed lights go back on the rack. Even found ones.",
	},
	{
		"id": "lore.dig_entry.intro.waking", "kind": "intro", "zone": "2-1",
		"subject": "waking",
		"text": "Waking: I heard the sweepings. You can put the broom down.",
	},

	{
		"id": "lore.park_sinkhole.moss.skylights", "kind": "exchange", "zone": "2-2",
		"exchange": "lore.park_sinkhole.exchange", "speaker": "Moss", "skippable": true,
		"text": "I brought six lamps down from the Pit. How many are lit?",
	},
	{
		"id": "lore.park_sinkhole.crew.caisson", "kind": "exchange", "zone": "2-2",
		"exchange": "lore.park_sinkhole.exchange", "speaker": "Caisson crew", "skippable": true,
		"text": "Seven. Knocked on the caisson to check. Got seven knocks back.",
	},
	{
		"id": "lore.park_sinkhole.moss.ring", "kind": "exchange", "zone": "2-2",
		"exchange": "lore.park_sinkhole.exchange", "speaker": "Moss", "skippable": true,
		"text": "Leave that last one burning. Someone's still down there.",
	},
	{
		"id": "lore.park_sinkhole.note.skylight", "kind": "field_note", "zone": "2-2", "fragment": "ancient_brood_count",
		"text": "Skylight log: noon light through skylight three. Lamp swarm under it went dark. Then lit, one at a time.",
	},
	{
		"id": "lore.park_sinkhole.note.echo", "kind": "field_note", "zone": "2-2", "fragment": "ancient_polish_band",
		"text": "Great room ticket: echo test passed. Shout returned in the foreman's voice. Foreman was outside.",
	},
	{
		"id": "lore.park_sinkhole.note.ring", "kind": "field_note", "zone": "2-2", "fragment": "lava_cenote_note",
		"text": "Gallery ring card: hundred-metre shelf checked. Water mark on the timbers sits above the shelf. Pool has never reached it. Yet.",
	},
	{
		"id": "lore.park_sinkhole.note.mist", "kind": "field_note", "zone": "2-2", "fragment": "mining_pump_caisson",
		"text": "Mist report: cave mist settles in rings above the pool. Ring count matches the pump strokes. Pump is off.",
	},
	{
		"id": "lore.park_sinkhole.note.monsoon", "kind": "field_note", "zone": "2-2", "fragment": "lava_cone_note",
		"text": "Dust card: dust settled on everything in the sinkhole. Nothing on the pool. Gauge noted it was busy.",
	},
	{
		"id": "lore.park_sinkhole.note.rack", "kind": "field_note", "zone": "2-2", "fragment": "mining_pump_ticket",
		"text": "Lamp rack: every lamp hung back facing the sinkhole. The rack faces the door.",
	},
	{
		"id": "lore.dig_depths.note.2", "kind": "field_note", "zone": "2-2",
		"text": "Cover inspection: middle bench plates seated. Fresh grit on top. Something underneath has swept its side clean.",
	},
	{
		"id": "lore.dig_depths.note.6", "kind": "field_note", "zone": "2-2",
		"text": "Repair ticket: west cover needs new bolts. Brood returned the old ones in size order. No washers.",
	},
	{
		"id": "lore.park_sinkhole.intro.warden", "kind": "intro", "zone": "2-2", "subject": "warden",
		"text": "Lamp Warden at the pool. That's the Waking knocking underneath.",
	},
	{
		"id": "lore.dig_depths.intro.waking", "kind": "intro", "zone": "2-2",
		"subject": "waking",
		"text": "Pump report: water clear. Sediment forms neat circles around every bolt.",
	},

	{
		"id": "lore.highdraft_deck.exchange.1", "kind": "exchange", "zone": "3-1",
		"exchange": "lore.highdraft_deck.exchange",
		"speaker": "Deck crew",
		"skippable": true,
		"text": "Wind took the wrench. Sent back a spoon.",
	},
	{
		"id": "lore.highdraft_deck.exchange.2", "kind": "exchange", "zone": "3-1",
		"exchange": "lore.highdraft_deck.exchange",
		"speaker": "Moss",
		"skippable": true,
		"text": "Fits the same nut. Keep it.",
	},
	{
		"id": "lore.highdraft_deck.exchange.3", "kind": "exchange", "zone": "3-1",
		"exchange": "lore.highdraft_deck.exchange",
		"speaker": "Deck crew",
		"skippable": true,
		"text": "Had our initials on it already.",
	},
	{
		"id": "lore.park_islands.note.lookout", "kind": "field_note", "zone": "3-1", "fragment": "dam_era_lookout_log",
		"text": "Lookout log: isle's waterfall. Mist never reaches the net. Net is wet anyway.",
	},
	{
		"id": "lore.park_islands.note.balloon", "kind": "field_note", "zone": "3-1", "fragment": "fleet_cage_manifest",
		"text": "Balloon lift ticket: envelope patched again. Patch came back sewn in a stitch nobody here knows.",
	},
	{
		"id": "lore.park_islands.note.tram", "kind": "field_note", "zone": "3-1", "fragment": "mining_tram_ledger",
		"text": "Tram ticket: cable sags toward the isle at golden hour. Straightens after dark. Towers not adjusted.",
	},
	{
		"id": "lore.park_islands.note.tilt", "kind": "field_note", "zone": "3-1", "fragment": "ancient_keel_grip",
		"text": "Pendulum note: isle tipped ten degrees toward the lookout. Then back. Lookout had only waved.",
	},
	{
		"id": "lore.park_islands.note.fleet", "kind": "field_note", "zone": "3-1", "fragment": "fleet_mooring_tags",
		"text": "Mooring tag: balloon reclassified as cargo. Cargo reclassified as ballast. Ballast keeps trying to leave.",
	},
	{
		"id": "lore.world_highdraft.note.handbook", "kind": "field_note", "zone": "3-1",
		"text": "Net crew handbook: strung under every gap from the Lookout to the Crown. Rule one, check the knots. Rule two, check who checked them.",
	},
	{
		"id": "lore.highdraft_deck.note.1", "kind": "field_note", "zone": "3-1",
		"text": "Deck ledger: three loose panels, two recovered. Third panel seen flying level.",
	},
	{
		"id": "lore.highdraft_deck.note.2", "kind": "field_note", "zone": "3-1",
		"text": "Rigging card: tension holds. Cable sings before the gust reaches the mast.",
	},
	{
		"id": "lore.highdraft_deck.note.3", "kind": "field_note", "zone": "3-1",
		"text": "Galley notice: lids tethered during supper. Soup now travels farther than gossip.",
	},
	{
		"id": "lore.highdraft_deck.note.4", "kind": "field_note", "zone": "3-1",
		"text": "Flight log: flotilla turned together. No signal sent from the bridge.",
	},
	{
		"id": "lore.highdraft_deck.note.5", "kind": "field_note", "zone": "3-1",
		"text": "Repair stencil: PATCH HERE. Paint underneath names tomorrow's shift.",
	},
	{
		"id": "lore.highdraft_deck.note.6", "kind": "field_note", "zone": "3-1",
		"text": "Harpoon post docket: every rim post checked. One fresh hook mark faces away from every island.",
	},
	{
		"id": "lore.highdraft_deck.note.work_order", "kind": "field_note", "zone": "3-1",
		"text": "Work order, issued by MIND: hold the island up, keep supper warm, count the crew. Signed in the HANDS box. Ink still wet.",
	},
	{
		"id": "lore.highdraft_deck.intro.warden", "kind": "intro", "zone": "3-1",
		"subject": "warden",
		"text": "Tool locker: spoon filed as wrench. Wrench filed as weather loss.",
	},
	{
		"id": "lore.highdraft_deck.intro.mind", "kind": "intro", "zone": "3-1",
		"subject": "mind",
		"text": "Mind: I entered your return trip. Please leave the time blank.",
	},

	{
		"id": "lore.park_crown.moss.storm", "kind": "exchange", "zone": "3-2",
		"exchange": "lore.park_crown.exchange", "speaker": "Moss", "skippable": true,
		"text": "Heard your wheels on the west cable all the way from the islands.",
	},
	{
		"id": "lore.park_crown.crew.beat", "kind": "exchange", "zone": "3-2",
		"exchange": "lore.park_crown.exchange", "speaker": "Crown crew", "skippable": true,
		"text": "The Foreman's got the lightning keeping time with them now.",
	},
	{
		"id": "lore.park_crown.moss.offbeat", "kind": "exchange", "zone": "3-2",
		"exchange": "lore.park_crown.exchange", "speaker": "Moss", "skippable": true,
		"text": "Then miss a beat. I'll keep supper warm.",
	},
	{
		"id": "lore.park_crown.note.watch", "kind": "field_note", "zone": "3-2", "fragment": "ancient_crown_count",
		"text": "Watch log: storm cell over the Crown since noon. Wind from every side. Cloud has not moved.",
	},
	{
		"id": "lore.park_crown.note.bajada", "kind": "field_note", "zone": "3-2",
		"text": "Landing sheet card: three slung sailcloth decks climb into the storm. Crew checked the sag by rolling a kettle down the seam.",
	},
	{
		"id": "lore.park_crown.note.meander", "kind": "field_note", "zone": "3-2",
		"text": "Scorch log: one ball-wide char line runs dead straight from a needle to each thrower. Zero wobble. First time up.",
	},
	{
		"id": "lore.park_crown.note.needles", "kind": "field_note", "zone": "3-2",
		"text": "Needle survey: forty needles counted at dusk. Recount by lightning: forty-one. The new one is taller.",
	},
	{
		"id": "lore.park_crown.note.perches", "kind": "field_note", "zone": "3-2",
		"text": "Perch inspection: three spire tops, three palm-wide dishes. Two dry after rain. One warm.",
	},
	{
		"id": "lore.park_crown.note.gauntlet", "kind": "field_note", "zone": "3-2", "fragment": "fleet_gauntlet_winch",
		"text": "Drum Terrace net mends: every tear stitched from the spire side. No crew posted on the spire side.",
	},
	{
		"id": "lore.park_crown.note.fleet", "kind": "field_note", "zone": "3-2", "fragment": "fleet_collector_tag",
		"text": "Collector tag: storm delivered twelve strikes. Fleet billed for eleven. The Admiral rounded up.",
	},
	{
		"id": "lore.park_crown.note.hoodoos", "kind": "field_note", "zone": "3-2", "fragment": "net_weaver_hoodoo_knots",
		"text": "Deaf needle note: east wing needle never hums in the wind. Riggers knocked twice, heard it ring hollow, left spares inside.",
	},
	{
		"id": "lore.park_crown.note.turnstone", "kind": "field_note", "zone": "3-2",
		"text": "Summit rim watch: shelter door hangs loose on the east hinge. Wind bangs it on the storm count. Thermos still capped inside.",
	},
	{
		"id": "lore.park_crown.note.masts", "kind": "field_note", "zone": "3-2", "fragment": "fleet_kite_mooring",
		"text": "Mast log: stays rigged mast to mast up every canvas wing. Message sent up the line at dusk. Reply came back before dark.",
	},
	{
		"id": "lore.park_crown.note.updraft", "kind": "field_note", "zone": "3-2",
		"text": "Yard lip card: one lacing left undone on the west edge. Roll straight out, drop onto the raft, let the cable lift you back.",
	},
	{
		"id": "lore.park_crown.note.cloudburst", "kind": "field_note", "zone": "3-2",
		"text": "Cloudburst report: rain on the Landing, rain on the Yard, none inside the summit bowl. Bowl floor wet by morning. Gauge empty.",
	},
	{
		"id": "lore.park_crown.note.cannon", "kind": "field_note", "zone": "3-2",
		"text": "Thrower docket: three iron cradles tuned to the sag of each sheet. Hold a live strike in the mouth and it climbs you one storey.",
	},
	{
		"id": "lore.park_crown.note.kite", "kind": "field_note", "zone": "3-2",
		"text": "Kite Raft log: storm kites steal strikes off the main sheets. Take the west cable down and quiet the winch.",
	},
	{
		"id": "lore.park_crown.note.kite_strike", "kind": "field_note", "zone": "3-2",
		"text": "Relay card, under Yard lip: backup radio lamp still blinks straight down into the first throw. Riggers hung it there so no pilot missed it.",
	},
	{
		"id": "lore.park_crown.note.deck_lease", "kind": "field_note", "zone": "3-2",
		"text": "Raft deck lease: weavers lend the deck to the Fleet for one storm. Lease renewed every storm. Nobody has seen a dry day.",
	},
	{
		"id": "lore.park_crown.note.winch", "kind": "field_note", "zone": "3-2",
		"text": "Winch post tally: six posts along the west lacing, hooks facing the spire. Crew turned them round at dusk. By dawn, facing the spire.",
	},
	{
		"id": "lore.park_crown.note.weaver_knots", "kind": "field_note", "zone": "3-2",
		"text": "Weaver rule card: tie every knot twice, once for the line and once for whoever rides it. A third knot turns up on every post. Nobody ties three.",
	},
	{
		"id": "lore.park_crown.note.hammock", "kind": "field_note", "zone": "3-2",
		"text": "Sailcloth check: canvas slack at dusk, drum-tight after the first strike. Weavers say the storm sits in the sag.",
	},
	{
		"id": "lore.park_crown.note.lips", "kind": "field_note", "zone": "3-2",
		"text": "Catch-sail survey: weavers hauled the far ends up so nobody overshoots a thrower. Wind now helps you turn around.",
	},
	{
		"id": "lore.park_crown.note.trade", "kind": "field_note", "zone": "3-2",
		"text": "Trade ledger, Drum Terrace: one Fleet winch for one weaver net. Winch returned oiled. Net returned with a Fleet number stencilled on every knot.",
	},
	{
		"id": "lore.highdraft_core.note.5", "kind": "field_note", "zone": "3-2",
		"text": "West cable inspection: knots hold. Voice in the line asks which knot belongs to which worker.",
	},
	{
		"id": "lore.park_crown.note.glove_numbers", "kind": "field_note", "zone": "3-2",
		"text": "Crown watch: four fingers of the big glove stencilled 01 to 04, numbers off the old roster. Thumb reads FOREMAN. All five still clock in.",
	},
	{
		"id": "lore.park_crown.intro.warden", "kind": "intro", "zone": "3-2", "subject": "warden",
		"text": "Crown Warden. Three perches. The Foreman's counting every turn.",
	},
	{
		"id": "lore.highdraft_core.intro.mind", "kind": "intro", "zone": "3-2",
		"subject": "mind",
		"text": "Lookout scrap: island lights blink in order. Count starts before the first.",
	},
	{
		"id": "lore.reach.intro.brindle.pylon_engineer", "kind": "intro", "zone": "1-2",
		"subject": "brindle", "pilot": "pylon_engineer",
		"text": "Brindle: Fastest fox on record. I've rounded you up to two.",
	},
	{
		"id": "lore.reach.intro.brindle.runner_gunner", "kind": "intro", "zone": "1-2",
		"subject": "brindle", "pilot": "runner_gunner",
		"text": "Brindle: Rivet, a perfect record. Fleet policy is to audit perfect records.",
	},
	{
		"id": "lore.reach.intro.brindle.demolitions_caster", "kind": "intro", "zone": "1-2",
		"subject": "brindle", "pilot": "demolitions_caster",
		"text": "Brindle: Take your time measuring, Kest. The Fleet bills by the hour.",
	},
	{
		"id": "lore.reach.intro.brindle.tarn", "kind": "intro", "zone": "1-2",
		"subject": "brindle", "pilot": "tarn",
		"text": "Brindle: A gentle tiger in a snarling machine. I'll address the machine.",
	},
	{
		"id": "lore.reach.intro.brindle.tally", "kind": "intro", "zone": "1-2",
		"subject": "brindle", "pilot": "tally",
		"text": "Brindle: Tally. My rival ledger. Tonight we see whose columns balance.",
	},
	{
		"id": "lore.reach.intro.brindle.remembered_cannon", "kind": "intro", "zone": "1-2",
		"subject": "brindle", "pilot": "remembered_cannon",
		"text": "Brindle: Ancient ordnance. Yes, I see the shape. Log it as artillery.",
	},
	{
		"id": "lore.reach.intro.brindle.line_splicer", "kind": "intro", "zone": "1-2",
		"subject": "brindle", "pilot": "line_splicer",
		"text": "Brindle: Unsigned splicer on my wire. I'll invoice the chalk too.",
	},
	{
		"id": "lore.dig_depths.intro.waking.pylon_engineer", "kind": "intro", "zone": "2-2",
		"subject": "waking", "pilot": "pylon_engineer",
		"text": "Waking: Fast fox. Your pylons were planted in my back.",
	},
	{
		"id": "lore.dig_depths.intro.waking.runner_gunner", "kind": "intro", "zone": "2-2",
		"subject": "waking", "pilot": "runner_gunner",
		"text": "Waking: Another mole digging in my dark. At least you aim.",
	},
	{
		"id": "lore.dig_depths.intro.waking.demolitions_caster", "kind": "intro", "zone": "2-2",
		"subject": "waking", "pilot": "demolitions_caster",
		"text": "Waking: Kest. I knocked back the whole time. You never knocked again.",
	},
	{
		"id": "lore.dig_depths.intro.waking.tarn", "kind": "intro", "zone": "2-2",
		"subject": "waking", "pilot": "tarn",
		"text": "Waking: Your machine growls at me, tiger. You only said sorry.",
	},
	{
		"id": "lore.dig_depths.intro.waking.tally", "kind": "intro", "zone": "2-2",
		"subject": "waking", "pilot": "tally",
		"text": "Waking: Itemize this, Tally. Floor. Floor. Ceiling.",
	},
	{
		"id": "lore.dig_depths.intro.waking.remembered_cannon", "kind": "intro", "zone": "2-2",
		"subject": "waking", "pilot": "remembered_cannon",
		"text": "Waking: I know your rings, old gun. You shook my sleep.",
	},
	{
		"id": "lore.dig_depths.intro.waking.line_splicer", "kind": "intro", "zone": "2-2",
		"subject": "waking", "pilot": "line_splicer",
		"text": "Waking: You bridged my quiet wires. Put the chalk away.",
	},
	{
		"id": "lore.highdraft_core.intro.mind.pylon_engineer", "kind": "intro", "zone": "3-2",
		"subject": "mind", "pilot": "pylon_engineer",
		"text": "Mind: My gun remembered you, fox. I've hummed you since the Spillway.",
	},
	{
		"id": "lore.highdraft_core.intro.mind.runner_gunner", "kind": "intro", "zone": "3-2",
		"subject": "mind", "pilot": "runner_gunner",
		"text": "Mind: Lift the visor, Rivet. I'd like to see who listened.",
	},
	{
		"id": "lore.highdraft_core.intro.mind.demolitions_caster", "kind": "intro", "zone": "3-2",
		"subject": "mind", "pilot": "demolitions_caster",
		"text": "Mind: Welcome home, Kest. I kept your sky. Commit to staying.",
	},
	{
		"id": "lore.highdraft_core.intro.mind.tarn", "kind": "intro", "zone": "3-2",
		"subject": "mind", "pilot": "tarn",
		"text": "Mind: Quiet tiger. Let the machine snarl. I only want the duet.",
	},
	{
		"id": "lore.highdraft_core.intro.mind.tally", "kind": "intro", "zone": "3-2",
		"subject": "mind", "pilot": "tally",
		"text": "Mind: Tally, enter one more line. Likes: you. Balance that.",
	},
	{
		"id": "lore.highdraft_core.intro.mind.remembered_cannon", "kind": "intro", "zone": "3-2",
		"subject": "mind", "pilot": "remembered_cannon",
		"text": "Mind: You were my gun. Now you play my song backwards.",
	},
	{
		"id": "lore.highdraft_core.intro.mind.line_splicer", "kind": "intro", "zone": "3-2",
		"subject": "mind", "pilot": "line_splicer",
		"text": "Mind: You left your time card blank, Patch. I signed it.",
	},
]

const WORLD_TWO_COLD_OPEN := {
	"headframe": {
		"id": "lore.dig.cold_open",
		"zone": "2-1",
		"speaker": "Moss",
		"line": "Five steps down to the headframe. Mind the last one.",
		"skippable": true,
		"duration_s": 3.4,
	},
	"sinkhole": {
		"id": "lore.sinkhole.cold_open",
		"zone": "2-2",
		"speaker": "Moss",
		"line": "Skylight's behind you now. Follow the crew lamps down to the water.",
		"skippable": true,
		"duration_s": 3.4,
	},
}

const WAKING_INTRO_CARD := {
	"id": "lore.dig_depths.waking_card",
	"zone": "2-2",
	"title": "THE WAKING",
	"subtitle": "ORE SORTER",
	"fallback_line": "Small bolts first. Then the washers.",
	"skippable": true,
	"duration_s": 2.4,
}


# What Moss says first in a park with this landmark or map id, after everybody's hello. Empty: nothing.
static func arrival_line(landmark_kind: String, map_id := "") -> Dictionary:
	if map_id != "" and WORLD_FOUR_COLD_OPEN.has(map_id):
		return WORLD_FOUR_COLD_OPEN[map_id]
	return WORLD_TWO_COLD_OPEN.get(landmark_kind, WORLD_THREE_COLD_OPEN.get(landmark_kind, {}))


const WORLD_THREE_COLD_OPEN := {
	"sky_island": {
		"id": "lore.isle.cold_open",
		"zone": "3-1",
		"speaker": "Moss",
		"line": "There's a cage past the nets. It's humming.",
		"skippable": true,
		"duration_s": 3.4,
	},
	"spire": {
		"id": "lore.crown.cold_open",
		"zone": "3-2",
		"speaker": "Moss",
		"line": "Storm's in. The lightning has started keeping time.",
		"skippable": true,
		"duration_s": 3.4,
	},
}

const WORLD_FOUR_COLD_OPEN := {
	"park_kilns": {
		"id": "lore.kilns.cold_open",
		"zone": "4-1",
		"speaker": "Moss",
		"line": "Kilns are lit on a timer. Nobody here sets timers.",
		"skippable": true,
		"duration_s": 3.4,
	},
	"park_track": {
		"id": "lore.track.cold_open",
		"zone": "4-2",
		"speaker": "Moss",
		"line": "One clean groove to the bowl. Keep your own steering.",
		"skippable": true,
		"duration_s": 3.4,
	},
}

# Said by the boss itself in the middle of its own scene, never queued and never rolled.
const BOSS_LINES := {
	"waking.downstairs": {"speaker": "waking", "text": "Oh. It was downstairs."},
}

const HIRED_CEREMONY := {
	"id": "lore.crown.hired",
	"zone": "3-2",
	"stamp": "HIRED",
	"memo": "I am humbled to announce that I have accepted a position on the crew.",
	"skippable": true,
	"duration_s": 2.4,
}


static func world_three_cold_open(landmark_kind: String) -> Dictionary:
	return WORLD_THREE_COLD_OPEN.get(landmark_kind, {})


static func waking_intro_line(pilot_id: String) -> String:
	for row in ROWS:
		if row.get("kind") == "intro" and row.get("zone") == "2-2" and row.get("pilot", "") == pilot_id:
			return String(row["text"])
	return String(WAKING_INTRO_CARD["fallback_line"])


const PATCH_CAMP_QUIPS := [
	"Not asleep. Guarding the bench. With my eyes shut.",
	"Your spanner's back. It was never gone. It was resting.",
	"Did three jobs before lunch. All of them were lunch.",
	"Do not put me on the roster. Put me near tea.",
]


static func patch_quip_text(visit: int) -> String:
	if PATCH_CAMP_QUIPS.is_empty():
		return ""
	return String(PATCH_CAMP_QUIPS[posmod(visit, PATCH_CAMP_QUIPS.size())])


const YARD_HANDOFFS := [
	{"id": "call.yard.relay_camp", "after": "hold_the_relay", "next_stop": "enemy_camp", "speaker": "caisson_crew",
		"text": "Relay's quiet. Somebody's still up at the outpost."},
	{"id": "call.yard.camp_relay", "after": "enemy_camp", "next_stop": "hold_the_relay", "speaker": "caisson_crew",
		"text": "Outpost's dark. The relay's still talking to itself."},
	{"id": "call.yard.hauler_camp", "after": "hauler_bounty", "next_stop": "enemy_camp", "speaker": "crown_watch",
		"text": "Hauler's stopped. Its friends are at the outpost."},
	{"id": "call.yard.camp_hauler", "after": "enemy_camp", "next_stop": "hauler_bounty", "speaker": "crown_watch",
		"text": "Outpost's empty. They sent the hauler out first."},
	{"id": "call.yard.relay_hauler", "after": "hold_the_relay", "next_stop": "hauler_bounty", "speaker": "crown_watch",
		"text": "Relay's ours. There's a hauler leaving without us."},
	{"id": "call.yard.hauler_relay", "after": "hauler_bounty", "next_stop": "hold_the_relay", "speaker": "crown_watch",
		"text": "Hauler's down. It was carrying the relay's post."},
]


static func job_handoff(done: String, target: Dictionary) -> Dictionary:
	if target.get("step", 0) == 2 and target.after == done:
		for row in YARD_HANDOFFS:
			if done == row.after and target.kind == row.next_stop:
				return row
	return {}


# Of these and of CALLS only the rows marked "spoken" are still said: what a player needs to
# follow a fight or a job there and then. "through_fight" ones go up and stay up in a fight.
const WORLD_CALLS := [
	{"id": "call.spillway.east_bench", "on": "event_started", "arg": [0, "east_bench_dropship"], "world": 1, "speaker": "pump_crew",
		"text": ["Fleet landed on the east bench. There goes our lunch spot.", "Dropship on the east bench. Nobody here ordered one."]},
	{"id": "call.spillway.wasteway", "on": "event_started", "arg": [0, "wasteway_flash_flood"], "world": 1, "speaker": "flume_crew",
		"text": ["Dam water just hit the chute. Brindle can bill the river.", "Chute's running full. There goes Brindle's nice dry paperwork."]},
	{"id": "call.spillway.bench_drop", "on": "event_started", "arg": [0, "bench_dropship"], "world": 1, "speaker": "flume_crew",
		"text": ["Dropship on the canal bench. Mind the ramp.", "Fleet's down on the bench. They parked across the canal."]},
	{"id": "call.dig.barge", "on": "event_started", "arg": [0, "bench3_drill_barge"], "world": 2, "speaker": "dig_crew",
		"text": ["Drill crew's off the barge. Knocking started before they landed.", "Ore cage came up full. We sent it down empty."]},
	{"id": "call.dig.west_roof", "on": "event_started", "arg": [0, "west_roof_cave_in"], "world": 2, "speaker": "caisson_crew",
		"text": ["West roof fell in. That seventh lamp hasn't moved.", "Lost the west roof. Still hear knocking through the floor."]},
	{"id": "call.draft.mooring", "on": "event_started", "arg": [0, "mooring_dropship"], "world": 3, "speaker": "roost_crew",
		"text": ["Fleet on the mooring. Heard their boots through the cable.", "Company at the mooring. They brought their own ropes."]},
	{"id": "call.spillway.squall", "on": "event_started", "arg": [0, "dust_squall"], "world": 1, "speaker": "flume_crew",
		"text": ["Dust in the flume. Brindle's hook is cutting through it.", "Can't see the crane. Can still hear Brindle winding it up."]},
	{"id": "call.dig.monsoon", "on": "event_started", "arg": [0, "afternoon_monsoon"], "world": 2, "speaker": "caisson_crew",
		"text": ["Six lamps out in this dust. Don't count seven.", "Dust got six. Don't tell the one below."]},
	{"id": "call.draft.cloudburst", "on": "event_started", "arg": [0, "cloudburst"], "world": 3, "speaker": "crown_watch",
		"text": ["Rain on every cable. The Foreman's counting drops now.", "Storm broke. The Foreman just ordered the rain to stop."]},
	{"id": "call.draft.gauntlet", "on": "event_started", "arg": [0, "gauntlet_dropship"], "world": 3, "speaker": "crown_watch",
		"text": ["Dropship. Five to, and nobody wiped their feet.", "Dropship. Quarter past, and not enough cups."]},
	{"id": "call.spillway.ambush", "on": "activity_done", "arg": [0, "ambush_altar"], "world": 1, "speaker": "flume_crew",
		"text": ["Ambush over. Their boots are coming down the flume.", "We heard the trap spring. Then we heard you."]},
	{"id": "call.spillway.plunge_pool", "on": "event_started", "arg": [0, "plunge_pool_flood"], "world": 1, "speaker": "pump_crew",
		"text": ["Pool's filling. Someone put a price tag on the river.", "Intake's running backwards. So much for the new arrows."]},
	{"id": "call.spillway.trestle", "spoken": true, "on": "world_fact", "arg": [0, "trestle_landed"], "world": 1, "speaker": "flume_crew",
		"text": ["Trestle's down. We've still got the canal.", "Lost the trestle. Take the canal past the siphon."]},
	{"id": "call.dig.warden_pit", "on": "beacon_unsealed", "arg": [0, 3], "world": 2, "speaker": "dig_crew",
		"text": ["Headframe gates unsealed. Pit stopped knocking for six seconds.", "Warden off the bench. Hoist bell rang once by itself.", "Pit Warden clocked out. We counted our fingers twice to check."]},
	{"id": "call.dig.warden_sinkhole", "on": "beacon_unsealed", "arg": [0, 4], "world": 2, "speaker": "caisson_crew",
		"text": ["Lamp Warden quiet. Pool dropped two rungs while nobody looked.", "Sinkhole gates open. Lamps turned back toward the door.", "Warden down in the dark. Our pumps finally agree on direction."]},
	{"id": "call.dig.tailings", "on": "event_started", "arg": [0, "tailings_slump"], "world": 2, "speaker": "dig_crew",
		"text": ["Bench slipped. Heard the knock before the stones went.", "That cut just settled. Nobody's digging on this shift."]},
	{"id": "call.dig.drain", "on": "event_started", "arg": [0, "cenote_drain"], "world": 2, "speaker": "caisson_crew",
		"text": ["Water's dropping. Somebody chalked our names below the old line.", "Pool's draining. There's a lit lamp on the bottom."]},
	{"id": "call.dig.ambush", "on": "activity_done", "arg": [0, "ambush_altar"], "world": 2, "speaker": "dig_crew",
		"text": ["That was the last of them. The rest is echo.", "Ambush cleared. We can hear the picks again."]},
	{"id": "call.dig.hauler", "on": "activity_done", "arg": [0, "hauler_bounty"], "world": 2, "speaker": "moss",
		"text": ["Found the missing lamps on that hauler. All six.", "Hauler's stopped. Why's the load still knocking?"]},
	{"id": "call.dig.breach", "on": "world_fact", "arg": [0, "wall_crumbled"], "world": 2, "speaker": "dig_crew",
		"text": ["Wall gave way cleanly. Survey pins stayed right where they were.", "Straight through the seam. We owe you a shovel.", "New way through. The rock looks relieved."]},
	{"id": "call.dig.camp", "on": "activity_done", "arg": [0, "enemy_camp"], "world": 2, "speaker": "dig_crew",
		"text": ["Pit outpost cleared. Their kettle is cold, ours is not.", "Bench quiet again. We put the safety chalk back out."]},
	{"id": "call.dig.relay", "on": "activity_done", "arg": [0, "hold_the_relay"], "world": 2, "speaker": "caisson_crew",
		"text": ["Deep relay ours again. Still humming a tune nobody taught it.", "Gallery wire clean. The echo only answered once this time."]},
	{"id": "call.dig.swarm", "on": "swarm_scattered", "at_least": [1, 2], "world": 2, "speaker": "waking",
		"text": ["My triangles were sorted by size. You rolled through them.", "Do not scatter the fitters. They only wanted to sweep."]},
	{"id": "call.dig.gamble", "on": "trade_taken", "arg": [0, "trade_risk"], "world": 2, "speaker": "moss",
		"text": ["Another gamble in the dark. Two more lamps, then.", "Shook on it underground. Bold choice, thin ceiling.", "Keeper odds in a sinkhole. I've put dry socks by the stove."]},
	{"id": "call.dig.kindness", "on": "trade_taken", "arg": [0, "trade_safe"], "world": 2, "speaker": "mind",
		"text": ["You said yes in the dark. We heard.", "Thank you. We keep a place for you here too."]},
	{"id": "call.dig.quick_break", "on": "quick_break", "arg": [0, 3], "world": 2, "speaker": "mind",
		"text": ["That was quick. We had planned a whole morning.", "Please slow down. We count in order."]},
	{"id": "call.dig.patch_ult", "on": "ultimate_landed", "at_least": [2, 3], "world": 2, "speaker": "patch", "requires_chapter": "patch.ch2",
		"text": ["Not dead. That rattled my kettle.", "That woke me. I was not asleep."]},
	{"id": "call.highdraft.warden_isles", "on": "beacon_unsealed", "arg": [0, 5], "world": 3, "speaker": "roost_crew",
		"text": ["Isles Warden down. Cable stopped singing early for once.", "Mooring gates open. Even the wind leaned out of your way.", "Isles clear. Net crew untied the spare banner just in time."]},
	{"id": "call.highdraft.warden_crown", "on": "beacon_unsealed", "arg": [0, 6], "world": 3, "speaker": "crown_watch",
		"text": ["Crown Warden broken. Three perches quiet, storm still on time.", "Last gate open. Crown watch marked your arrival in ink.", "Spire gates unlocked. Set your own return time up there."]},
	{"id": "call.highdraft.rim", "on": "event_started", "arg": [0, "fin_rim_collapse"], "world": 3, "speaker": "roost_crew",
		"text": ["Rim's gone. West cable's still singing.", "Lost a chunk of the rim. Net caught our lunch."]},
	{"id": "call.highdraft.strikes", "on": "event_started", "arg": [0, "needle_strikes"], "world": 3, "speaker": "crown_watch",
		"text": ["Needle took a strike. Foreman wants the sky grounded.", "Strike on the needle. Ink's still smoking on his order."]},
	{"id": "call.highdraft.hauler", "on": "activity_done", "arg": [0, "hauler_bounty"], "world": 3, "speaker": "mind",
		"text": ["Freight stopped. The wind will cover the remaining shift.", "Missing freight charged to the nearest cloud."]},
	{"id": "call.highdraft.surge", "on": "activity_done", "arg": [0, "surge_run"], "world": 3, "speaker": "roost_crew",
		"text": ["Beat the chute. We heard you over the wind.", "Chute's clear. That's your whistle we heard downwind."]},
	{"id": "call.highdraft.ring_out", "on": "enemy_ringed_out", "world": 3, "speaker": "roost_crew",
		"text": ["Over the cloud lip. We call that weather.", "One less on the deck. The net's asking for a rest."]},
	{"id": "call.highdraft.camp", "on": "activity_done", "arg": [0, "enemy_camp"], "world": 3, "speaker": "crown_watch",
		"text": ["Highdraft outpost quiet. The wind took their clipboard anyway.", "Deck cleared at golden hour. Tea stays tethered up here."]},
	{"id": "call.highdraft.relay", "on": "activity_done", "arg": [0, "hold_the_relay"], "world": 3, "speaker": "crown_watch",
		"text": ["Signal mast back on our beat. Lightning sounded slightly annoyed.", "Crown relay ours. We turned the Foreman's hold music off."]},
	{"id": "call.highdraft.adapted", "spoken": true, "through_fight": true, "on": "mind_adapted", "world": 3, "speaker": "mind",
		"text": ["You do that a lot. So I prepared.", "I know that one. I laid out gloves.", "Same again? I kept a place for it."]},
	{"id": "call.highdraft.gamble", "on": "trade_taken", "arg": [0, "trade_risk"], "world": 3, "speaker": "moss",
		"text": ["Gambling up in the clouds. Supper stays hot either way.", "Long odds, that high up. I've kept the kettle going."]},
	{"id": "call.highdraft.kindness", "on": "trade_taken", "arg": [0, "trade_safe"], "world": 3, "speaker": "mind",
		"text": ["Thank you. I had hoped you would say yes.", "Your seat is ready. Your return time stays blank."]},
	{"id": "call.highdraft.patch_ult", "on": "ultimate_landed", "at_least": [2, 3], "world": 3, "speaker": "patch", "requires_chapter": "patch.ch2",
		"text": ["Played dead through that one. Very comfortable.", "Is it over? I was pretending."]},
	{"id": "call.embers.warden_kilns", "on": "beacon_unsealed", "arg": [0, 7], "world": 4, "speaker": "kiln_crew",
		"text": ["Kiln gates open. The timer just filed a formal complaint.", "Way through the kilns is clear. Keep off its neat track."]},
	{"id": "call.embers.warden_track", "on": "beacon_unsealed", "arg": [0, 8], "world": 4, "speaker": "kiln_crew",
		"text": ["Last gate's open. The Governor's bowl waits past the arch.", "Track is open. Don't let it steer for you in there."]},
	{"id": "call.embers.camp", "on": "activity_done", "arg": [0, "enemy_camp"], "world": 4, "speaker": "kiln_crew",
		"text": ["Kiln post quiet. Their checklists are blowing into the ash.", "Outpost cleared. First unplanned silence on this shift."]},
	{"id": "call.embers.relay", "on": "activity_done", "arg": [0, "hold_the_relay"], "world": 4, "speaker": "governor",
		"text": ["Manual relay override logged. Efficiency fell nine percent. Regrettable.", "You reclaimed a noisy channel. Silence would have served you better."]},
	{"id": "call.embers.gamble", "on": "trade_taken", "arg": [0, "trade_risk"], "world": 4, "speaker": "governor",
		"text": ["Unhedged variance accepted. This is why living beings need rails.", "A gamble near my kilns. Your expected outcome is untidy."]},
	{"id": "call.embers.kindness", "on": "trade_taken", "arg": [0, "trade_safe"], "world": 4, "speaker": "governor",
		"text": ["Measured choice. You are almost ready to stop choosing altogether.", "Predictable compliance detected. I have reserved a smooth groove."]},
	{"id": "call.embers.low_hull", "on": "player_hit", "when": "low_hull", "world": 4, "speaker": "moss",
		"text": ["Hull's running thin in that heat. Mind the last seal.", "Getting warm in there, love. Don't let it take the wheel."]},
	{"id": "call.embers.patch_ult", "on": "ultimate_landed", "at_least": [2, 3], "world": 4, "speaker": "patch", "requires_chapter": "patch.ch2",
		"text": ["Splice held through the ash. Governor hates unscheduled sparks.", "Cut its neat wire right across the kiln. Still napping."]},
]

const CAMP_EXCHANGES := [
	{
		"id": "ex.sable_ch2_ramp",
		"requires_chapter": "pylon_engineer.ch2",
		"pilots": ["pylon_engineer", "runner_gunner"],
		"lines": [
			{"speaker": "sable", "text": "Brindle billed me for two foxes. I only paid for one."},
			{"speaker": "rivet", "text": "Heard one fox. Twice."},
		],
	},
	{
		"id": "ex.rivet_ch3_seam",
		"requires_chapter": "runner_gunner.ch3",
		"pilots": ["runner_gunner", "demolitions_caster"],
		"lines": [
			{"speaker": "rivet", "text": "Knocked on the Dig. It knocked back."},
			{"speaker": "kest", "text": "That was me. Three knocks. Well, four."},
		],
	},
	{
		"id": "ex.kest_ch4_roost",
		"requires_chapter": "demolitions_caster.ch4",
		"pilots": ["demolitions_caster", "pylon_engineer"],
		"lines": [
			{"speaker": "kest", "text": "My old roost sits higher than I remembered. Even the thermals shifted."},
			{"speaker": "sable", "text": "Good. Taller jump off the top perch next shift."},
		],
	},
	{
		"id": "ex.tarn_ch2_claw",
		"requires_chapter": "tarn.ch2",
		"pilots": ["tarn", "tally"],
		"lines": [
			{"speaker": "tarn", "text": "I filed the burs off the claw after Brindle. Less noisy now."},
			{"speaker": "tally", "text": "Thank you. My jumper clips were picking up the rattle on every channel."},
		],
	},
	{
		"id": "ex.tally_ch3_trunk",
		"requires_chapter": "tally.ch3",
		"pilots": ["tally", "runner_gunner"],
		"lines": [
			{"speaker": "tally", "text": "Found an old punch-code trunk under the sinkhole. Same wiring as camp."},
			{"speaker": "rivet", "text": "Means somebody laid that rail before the Fleet ever painted a tag."},
		],
	},
	{
		"id": "ex.cannon_ch4_recital",
		"requires_chapter": "remembered_cannon.ch4",
		"pilots": ["remembered_cannon", "tarn"],
		"lines": [
			{"speaker": "cannon", "text": "I played the whole thing. Nobody told me when to stop."},
			{"speaker": "tarn", "text": "I noticed. I've let the tea go cold. Worth it."},
		],
	},
	{
		"id": "ex.moss_ch3_lamps",
		"requires_chapter": "moss.ch3",
		"pilots": ["pylon_engineer", "demolitions_caster"],
		"lines": [
			{"speaker": "moss", "text": "Waking went back under. Kept six lamps dry for the next run."},
			{"speaker": "kest", "text": "Six came back up, Moss. One is still lit down there."},
			{"speaker": "sable", "text": "Leave it. Good light to come home by."},
		],
	},
	{
		"id": "ex.crew_ch5_supper",
		"requires_chapter": "moss.ch5",
		"pilots": ["pylon_engineer", "runner_gunner", "tally"],
		"lines": [
			{"speaker": "moss", "text": "Mind stamped HIRED and took a bench. Supper is actually on time."},
			{"speaker": "tally", "text": "Trunk lines are quiet. First clean circuit since the Spillway flooded."},
			{"speaker": "rivet", "text": "There's an extra plate. I counted. Leave it there."},
		],
	},
]

const CAMP_QUIPS_BY_CHAPTER := {
	"pylon_engineer": {
		2: ["Brindle gave my landing a receipt. I'm having it framed.", "Two foxes, it says in his ledger. I'll take that."],
		4: ["Somebody hung socks on my best cable. I went round. Twice.", "Flew past the lookout. They held up a four. A four."],
		5: ["That second mug's clean. I cleaned it. It was clean.", "Left my card blank. Somebody small can fill it in."],
	},
	"runner_gunner": {
		2: ["Brindle wanted a statement. Gave him one. No.", "That furnace has a lovely low note. Shame about the owner."],
		4: ["Wind's out of tune up there. Told it so.", "Roost tuned a cable for me. Didn't know what to say."],
		5: ["Somebody's sat on my stool. Still warm. Left it.", "New handle on the kettle. It whistles lower. Better."],
	},
	"demolitions_caster": {
		2: ["Brindle charges by the hour. I hover. You see the problem.", "Moss asked, one lump or two. That was Monday."],
		4: ["Went to see my old bed. Lovely view. No biscuits.", "Somebody small is asleep on my old perch. I went round."],
		5: ["Answered Moss while the tea was hot. Moss dropped the lid.", "Left or right, they asked. I said left. Only took a minute."],
	},
	"tarn": {
		2: ["Brindle talked to the claw. I waved from the cockpit.", "Gave the gate a gentle tap. We have no gate."],
		4: ["Wished them all good morning. Then I pushed them off. Gently.", "Nobody up there owns a big chair. I stood for tea."],
		5: ["I told the sky no. I've never told anybody no.", "Carried the good teapot past the fire. Everybody held their breath."],
	},
	"tally": {
		2: ["Brindle hung up on me. Nobody's ever been so quick.", "I told the fire about Brindle. The fire went out."],
		4: ["The Foreman's ringing itself. It's always engaged. Serves it right.", "Lovely echo up there. We got on very well."],
		5: ["Every line rings here now. I've had to sit on two.", "Somebody rang and only breathed. It was Moss. Wrong button."],
	},
	"remembered_cannon": {
		2: ["Brindle filed me under surplus. There was a stamp and everything.", "Somebody left the gate open for me. I have shut it. Gently."],
		4: ["Somebody hummed along today. I slowed down so they could.", "They put a cushion behind me. I have not dared to move."],
		5: ["Played the old tune for everybody. Moss joined in with a spoon.", "There is a hook on the wall. It holds my scarf."],
	},
	"line_splicer": {
		2: ["Found my blanket behind the gate. Still warm. So was I.", "Brindle asked who I was. I said asleep."],
		4: ["Windy up there. My excuses blew off.", "Nobody can nap on an island. It keeps looking down."],
		5: ["Every bench wire ends back at this fire. Kettle is hot.", "Somebody's washed my mug. I'd only just got it right."],
	},
}
