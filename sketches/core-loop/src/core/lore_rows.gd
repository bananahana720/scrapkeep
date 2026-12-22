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
		"text": ["Outpost's quiet. We logged it quiet last week too.", "Outpost's down. We'll log it down. In pencil, in case.", "Outpost's clear. Their brew's still hot. We'll mind it."]},
	{"id": "call.spillway.relay", "on": "activity_done", "arg": [0, "hold_the_relay"], "world": 1, "speaker": "signal_crew",
		"text": ["Relay's back. It never stopped sending. Nobody says to whom.", "Relay's up. Signal's clean. Cleaner than we ever got it.", "Relay's ours again. Still sending somewhere. We're listening."]},
	{"id": "call.spillway.surge", "on": "activity_done", "arg": [0, "surge_run"], "world": 1, "speaker": "flume_crew",
		"text": ["Sluice shut behind you. We never opened it.", "You beat the surge. The sluice shut itself. Polite of it.", "Surge spent. We'll mark the water line. Lower, for once."]},
	{"id": "call.spillway.gamble", "on": "trade_taken", "arg": [0, "trade_risk"], "world": 1, "speaker": "moss",
		"text": ["Keeper's gamble, was it? I packed for either way.", "A gamble. I packed bandages. And a cake.", "Took the gamble, then. My grandmother did too. Mostly won."]},
	{"id": "call.spillway.kindness", "on": "trade_taken", "arg": [0, "trade_safe"], "world": 1, "speaker": "mind",
		"text": ["Thank you for choosing alignment. Your feedback has been pre-recorded.", "Synergistic efficiency achieved. Your judgement is freed for higher priorities.", "A frictionless choice. It has been added to your quarterly schedule."]},
	{"id": "call.spillway.dam_warden", "on": "beacon_unsealed", "arg": [0, 1], "world": 1, "speaker": "pump_crew",
		"text": ["Gates open on our count now. We count on fingers.", "Warden's down. Gates answer to us again. Mostly.", "That's the Warden off shift. We'll take the gates from here."]},
	{"id": "call.spillway.flume_warden", "on": "beacon_unsealed", "arg": [0, 2], "world": 1, "speaker": "flume_crew",
		"text": ["Gate's yours. Brindle's crane just turned our way.", "We're sending Brindle his water back. Mind the steam.", "Flume's clear. That's the Admiral's kettle boiling up ahead."]},
	{"id": "call.spillway.evolved", "on": "evolution_fired", "world": 1, "speaker": "moss",
		"text": ["I didn't pack it like that. Keep it like that.", "That's not how it came out of the box. Better.", "Never seen it bolt up that way. I'm writing that down."]},
	{"id": "call.spillway.heft", "on": "heft_class_changed", "world": 1, "speaker": "moss",
		"text": ["You're riding low. Good ballast, that scrap. Bad brakes.", "Heavy now. The ground will notice before you do.", "Sitting low. Hits harder, stops later. Plan the corners."]},
	{"id": "call.spillway.low_hull", "on": "player_hit", "when": "low_hull", "world": 1, "speaker": "moss",
		"text": ["That spare seal I packed. Left pocket. About now.", "Hull's thin. Spare plate's in the boot. I checked twice.", "Spare patch, under the seat. I tape it there every morning."]},
	{"id": "call.spillway.drop.sable", "on": "drop_landed", "at_least": [0, 3], "world": 1, "speaker": "sable", "pilot": "pylon_engineer",
		"text": ["Nice drop. I'd have gone from higher.", "Ooh. Next time, from the top of the dam."]},
	{"id": "call.spillway.drop.rivet", "on": "drop_landed", "at_least": [0, 3], "world": 1, "speaker": "rivet", "pilot": "runner_gunner",
		"text": ["Nice drop. I'd be at the next one already.", "Heard that from here. Didn't see it. Never do."]},
	{"id": "call.spillway.drop.kest", "on": "drop_landed", "at_least": [0, 3], "world": 1, "speaker": "kest", "pilot": "demolitions_caster",
		"text": ["You dropped early. Worked anyway. Annoying.", "I'd still be measuring that one. You just went."]},
	{"id": "call.spillway.drop.tarn", "on": "drop_landed", "at_least": [0, 3], "world": 1, "speaker": "tarn", "pilot": "tarn",
		"text": ["All of them at once. I'd have said sorry first.", "That was a lot of them. Gently, next time. Maybe."]},
	{"id": "call.spillway.drop.tally", "on": "drop_landed", "at_least": [0, 3], "world": 1, "speaker": "tally", "pilot": "tally",
		"text": ["One drop, several down. Logged as several. Honest work.", "Entered as one drop, many results. The ledger likes you."]},
	{"id": "call.spillway.drop.cannon", "on": "drop_landed", "at_least": [0, 3], "world": 1, "speaker": "cannon", "pilot": "remembered_cannon",
		"text": ["Efficient. Sorry. Old habit.", "Clean grouping. Forget I said that."]},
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


static func spoken(row: Dictionary) -> String:
	var text := String(row.get("text", ""))
	var named := text.get_slice(": ", 0)
	return text.trim_prefix(named + ": ") if SPEAKERS.find_key(named) != null else text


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
		"text": ["Good roll. Very efficient. Sorry. Old habit.", "I used to count shots. Now I count biscuits.", "Nice line. I'd have scheduled it. I don't do that now."]},
	{"id": "camp.quip.patch", "speaker": "patch", "pilot": "line_splicer",
		"text": ["Cut three command lines before lunch. Kettle stayed warm.", "Left your jumper clips cleaner than I found them. Mostly.", "Do not put me on the roster. Put me near tea."]},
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
		"id": "lore.park_dam.note.slot", "kind": "field_note", "zone": "1-1",
		"text": "Slot canyon tag: flood line painted at the narrows. Line repainted higher each season. The rim has not moved.",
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
		"id": "lore.world_spillway.note.water_board", "kind": "field_note", "zone": "1-1",
		"text": "Water board ledger: dam fills the reservoir, reservoir feeds the flume, flume feeds the head house. Head house returns more than it was sent.",
	},
	{
		"id": "lore.world_spillway.note.roster", "kind": "field_note", "zone": "1-1",
		"text": "Crew roster, Spillway: dam shift, flume shift, one keeper on the ball. Keeper column left blank. Moss fills it in after supper.",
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
		"id": "lore.spillway.note.paint", "kind": "field_note", "zone": "1-1",
		"text": "Wall stencil: HIGH WATER. Below it, in chalk: Which time?",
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
		"id": "lore.spillway.note.grease", "kind": "field_note", "zone": "1-1",
		"text": "Grease tin label: FOR THE PUMP. Someone has added: The pump knows who you are.",
	},
	{
		"id": "lore.spillway.note.hook", "kind": "field_note", "zone": "1-1",
		"text": "Repair bill: one bent hook, one missing lunch pail. Crew insists these are separate incidents.",
	},
	{
		"id": "lore.spillway.note.spares", "kind": "field_note", "zone": "1-1",
		"text": "Stores ledger: spare bearings requisitioned. Pump still expected to run. Filed request for spare expectations.",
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
		"id": "lore.park_dam.note.crane", "kind": "field_note", "zone": "1-1",
		"text": "Crane log: cab empty, keys on the hook. Jib swung once during the noon tune. Lift signed for in a hand nobody on shift writes.",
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
		"id": "lore.park_flume.note.surge", "kind": "field_note", "zone": "1-2",
		"text": "Surge tower card: green light on top since the relic came in. Bulb removed for inspection. Light stayed on. Bulb filed under spares.",
	},
	{
		"id": "lore.park_flume.note.penstocks", "kind": "field_note", "zone": "1-2",
		"text": "Penstock inspection: four pipes down the bluff to the gorge. Flow measured at the bottom. Water arrives before the gate is opened.",
	},
	{
		"id": "lore.park_flume.note.catwalk", "kind": "field_note", "zone": "1-2",
		"text": "Catwalk ticket: hollow lift raised to the trestle walk. Lift stops a hand short of the top every trip. Lift was built level.",
	},
	{
		"id": "lore.park_flume.note.squall", "kind": "field_note", "zone": "1-2",
		"text": "Weather card: dust squall from the south at mid-morning. Flume carried sand the length of the run. Head house received it sorted by size.",
	},
	{
		"id": "lore.park_flume.note.zip", "kind": "field_note", "zone": "1-2",
		"text": "Zip line tag: mesa line tested with a sandbag. Bag arrived at the butte gap. Second bag arrived first.",
	},
	{
		"id": "lore.park_flume.note.culvert", "kind": "field_note", "zone": "1-2",
		"text": "Culvert notice: the wall beside the wasteway is not a door. Wall disagrees at speed. Repairs billed to the wall.",
	},
	{
		"id": "lore.park_flume.note.shadows", "kind": "field_note", "zone": "1-2",
		"text": "Morning card: trestle shadows fall west across the fields. Shadow count matches the bents until noon. After noon, one extra, standing still.",
	},
	{
		"id": "lore.park_flume.note.gap", "kind": "field_note", "zone": "1-2",
		"text": "Butte gap survey: flume clears the gap by a hand's width each side. Clearance measured again in wind. Buttes leaned in to look.",
	},
	{
		"id": "lore.park_flume.note.bend", "kind": "field_note", "zone": "1-2",
		"text": "Bend overlook: crew lunch taken on the rim. Echo from the river below repeated the grace, then asked for seconds.",
	},
	{
		"id": "lore.park_flume.note.gorge", "kind": "field_note", "zone": "1-2",
		"text": "Gorge rope tally: ninety-five metres paid down the bluff to the river. Rope came back wet to the top knot. River is lower than that.",
	},
	{
		"id": "lore.park_flume.note.annex", "kind": "field_note", "zone": "1-2", "fragment": "dam_era_annex_dial",
		"text": "Annex shift: heat exchanger run cold all night to keep the relic calm. Coffee left on it came back boiling.",
	},
	{
		"id": "lore.park_flume.note.forecourt", "kind": "field_note", "zone": "1-2",
		"text": "Forecourt notice: heavy plant parks clear of the drum doors. The heavy plant parked itself. It is still there.",
	},
	{
		"id": "lore.park_flume.note.drones", "kind": "field_note", "zone": "1-2",
		"text": "Bent inspection: winch drones roosting under trestles 12 to 19. Crew asked them to move. They moved down one bent and kept the count.",
	},
	{
		"id": "lore.park_flume.note.south_bench", "kind": "field_note", "zone": "1-2",
		"text": "Fleet notice, south bench: landing pads painted overnight. Bench was rock yesterday. Today it is listed as a Fleet asset, rock included.",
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
		"id": "lore.park_pit.note.sheave", "kind": "field_note", "zone": "2-1",
		"text": "Sheave inspection: both wheels true. One turns when the other stops. Rope not threaded yet.",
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
		"id": "lore.world_dig.note.mine_plan", "kind": "field_note", "zone": "2-1",
		"text": "Mine plan: open pit above, deep works below, one buried lens between. Plan stamped APPROVED by a hand older than the stamp.",
	},
	{
		"id": "lore.world_dig.note.assay", "kind": "field_note", "zone": "2-1",
		"text": "Assay office: copper from the pit, copper from the tubes. Same seam. Seam runs toward the sinkhole and does not stop.",
	},
	{
		"id": "lore.world_dig.note.headcount", "kind": "field_note", "zone": "2-1",
		"text": "Shift change rule: count heads at the collar and again at the gallery ring. Write both numbers down. Do not compare them.",
	},
	{
		"id": "lore.dig_entry.note.1", "kind": "field_note", "zone": "2-1",
		"text": "Lamp tally: six issued, seven returned. Extra lamp burns cold. Nobody claimed it.",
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
		"id": "lore.dig_entry.note.7", "kind": "field_note", "zone": "2-1",
		"text": "Survey sheet: cliff height unchanged. Chalk marks below the plates sit one boot higher each morning.",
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
		"text": "Monsoon card: rain poured into the sinkhole all afternoon. Pool level unchanged. Gauge noted it was busy.",
	},
	{
		"id": "lore.park_sinkhole.note.rack", "kind": "field_note", "zone": "2-2", "fragment": "mining_pump_ticket",
		"text": "Lamp rack: every lamp hung back facing the sinkhole. The rack faces the door.",
	},
	{
		"id": "lore.park_sinkhole.note.fleet", "kind": "field_note", "zone": "2-2",
		"text": "Fleet docket: drill barge to bore the east plateau. Hole requested for the hole below. Request approved in duplicate.",
	},
	{
		"id": "lore.dig_depths.note.1", "kind": "field_note", "zone": "2-2",
		"text": "Deep shift: beacon reached by the east ramp. Return tally includes one descent nobody remembers making.",
	},
	{
		"id": "lore.dig_depths.note.2", "kind": "field_note", "zone": "2-2",
		"text": "Cover inspection: middle bench plates seated. Fresh grit on top. Something underneath has swept its side clean.",
	},
	{
		"id": "lore.dig_depths.note.3", "kind": "field_note", "zone": "2-2",
		"text": "Gate docket: deep tier hinges oiled. Gate opened toward the beacon while the crew held it shut.",
	},
	{
		"id": "lore.dig_depths.note.4", "kind": "field_note", "zone": "2-2",
		"text": "Survey note: second cliff measured. Same height as yesterday. Echo came back with an extra number.",
	},
	{
		"id": "lore.dig_depths.note.5", "kind": "field_note", "zone": "2-2",
		"text": "Camp stores: drill bits boxed on the middle bench. Box warm. Lamp swarm gathered around the packing list.",
	},
	{
		"id": "lore.dig_depths.note.6", "kind": "field_note", "zone": "2-2",
		"text": "Repair ticket: west cover needs new bolts. Brood returned the old ones in size order. No washers.",
	},
	{
		"id": "lore.dig_depths.note.7", "kind": "field_note", "zone": "2-2",
		"text": "Last shift: lamp left at the second ramp. Found it facing uphill. Nobody volunteered to turn it back.",
	},
	{
		"id": "lore.park_sinkhole.intro.warden", "kind": "intro", "zone": "2-2", "subject": "warden",
		"text": "Brood Warden at the pool. That's the Waking knocking underneath.",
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
		"text": "Fire lookout log: isle's waterfall seen from the tower. Mist never reaches the net. Net is wet anyway.",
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
		"id": "lore.park_islands.note.thermal", "kind": "field_note", "zone": "3-1",
		"text": "Thermal card: column over the Anvil lifts at golden hour only. Kest's roost crew calls it the evening lift. Logged as weather.",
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
		"id": "lore.world_highdraft.note.roost_chart", "kind": "field_note", "zone": "3-1",
		"text": "Roost chart, Highdraft: islands at golden hour, the Crown at dusk. Every bearing on the chart ends at the Crown, including north.",
	},
	{
		"id": "lore.world_highdraft.note.handbook", "kind": "field_note", "zone": "3-1",
		"text": "Net crew handbook: strung under every gap from the Lookout to the Crown. Rule one, check the knots. Rule two, check who checked them.",
	},
	{
		"id": "lore.world_highdraft.note.wind", "kind": "field_note", "zone": "3-1",
		"text": "Fleet weather report: Highdraft wind requisitioned for fleet sails. Wind declined. Report filed under weather.",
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
		"id": "lore.highdraft_deck.note.7", "kind": "field_note", "zone": "3-1",
		"text": "Beacon watch: lens steady across both bridges. Shadow on the middle island keeps arriving before the light.",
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
		"text": "Bajada card: a hundred washes, one fan. Every wash runs toward the Crown, including the uphill ones.",
	},
	{
		"id": "lore.park_crown.note.meander", "kind": "field_note", "zone": "3-2",
		"text": "Meander card: flash flood filled the gooseneck in minutes. Drained in hours. Left one ball track, going upstream.",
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
		"text": "Gauntlet net mends: every tear stitched from the Crown side. No crew posted on the Crown side.",
	},
	{
		"id": "lore.park_crown.note.fleet", "kind": "field_note", "zone": "3-2", "fragment": "fleet_collector_tag",
		"text": "Collector tag: storm delivered twelve strikes. Fleet billed for eleven. The Admiral rounded up.",
	},
	{
		"id": "lore.park_crown.note.hoodoos", "kind": "field_note", "zone": "3-2", "fragment": "net_weaver_hoodoo_knots",
		"text": "Hoodoo count: caps checked after the wind. All present. One cap now faces the other way. Stone underneath has not turned.",
	},
	{
		"id": "lore.park_crown.note.turnstone", "kind": "field_note", "zone": "3-2",
		"text": "Turnstone watch: rock balanced on its point all night. Crew balanced a cup beside it. Cup fell. Rock logged as steady, cup as weather.",
	},
	{
		"id": "lore.park_crown.note.masts", "kind": "field_note", "zone": "3-2", "fragment": "fleet_kite_mooring",
		"text": "Signal mast log: wire strung mast to mast toward the Crown. Message sent down the wire at dusk. Reply came back up it before dark.",
	},
	{
		"id": "lore.park_crown.note.updraft", "kind": "field_note", "zone": "3-2",
		"text": "Updraft card: column at the Crown's foot tested with smoke. Smoke rose straight, stopped level with the perch tops, then waited.",
	},
	{
		"id": "lore.park_crown.note.cloudburst", "kind": "field_note", "zone": "3-2",
		"text": "Cloudburst report: rain on the Watch Butte, rain on the bajada, none in the bowl. Bowl floor wet by morning. Gauge empty.",
	},
	{
		"id": "lore.park_crown.note.cannon", "kind": "field_note", "zone": "3-2",
		"text": "Shelf cannon docket: fired toward the bowl for range. Shot landed one ball's width short. Every shot since lands in the same mark.",
	},
	{
		"id": "lore.park_crown.note.kite", "kind": "field_note", "zone": "3-2",
		"text": "Mooring crew log: storm kite up off the Signal Butte. Lightning took the kite line instead of the masts. Line logged as a mast.",
	},
	{
		"id": "lore.park_crown.note.kite_strike", "kind": "field_note", "zone": "3-2",
		"text": "Strike card, Signal Butte top: lightning every thirty seconds, on the mark. Crew set the kettle by it. Kettle never late.",
	},
	{
		"id": "lore.park_crown.note.deck_lease", "kind": "field_note", "zone": "3-2",
		"text": "Mooring deck lease: weavers lend the deck to the Fleet for one storm. Lease renewed every storm. Nobody has seen a dry day.",
	},
	{
		"id": "lore.park_crown.note.winch", "kind": "field_note", "zone": "3-2",
		"text": "Winch post tally: six posts on the west butte, hooks facing the Crown. Crew turned them round at dusk. By dawn, facing the Crown.",
	},
	{
		"id": "lore.park_crown.note.weaver_knots", "kind": "field_note", "zone": "3-2",
		"text": "Weaver rule card: tie every knot twice, once for the line and once for whoever rides it. A third knot turns up on every post. Nobody ties three.",
	},
	{
		"id": "lore.park_crown.note.hammock", "kind": "field_note", "zone": "3-2",
		"text": "Hammock check: needle hammock slack at dusk, taut after the first strike. Weavers say the storm sits in it. They leave it a blanket.",
	},
	{
		"id": "lore.park_crown.note.lips", "kind": "field_note", "zone": "3-2",
		"text": "Gust lip survey: weavers cut the lips where the wind already jumped. Wind now jumps a hand early, to be helpful.",
	},
	{
		"id": "lore.park_crown.note.trade", "kind": "field_note", "zone": "3-2",
		"text": "Trade ledger, Gauntlet shelf: one Fleet winch for one weaver net. Winch returned oiled. Net returned with a Fleet number stencilled on every knot.",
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
		"title": "THE DIG: RED RIM",
		"speaker": "Moss",
		"line": "Five copper benches down to the headframe. Keep your speed on the red rock.",
		"skippable": true,
		"duration_s": 3.4,
	},
	"sinkhole": {
		"id": "lore.sinkhole.cold_open",
		"zone": "2-2",
		"title": "THE SINKHOLE: MALPAIS",
		"speaker": "Moss",
		"line": "Skylight's behind you now. Follow the crew lamps down to the water.",
		"skippable": true,
		"duration_s": 3.4,
	},
}

const KEST_RESCUE_BANTER := [
	{
		"id": "lore.dig.kest_rescue.1",
		"zone": "2-1",
		"speaker": "Kest",
		"line": "Bolt jammed three shifts ago. Good thing you roll heavier than the Fleet.",
		"skippable": true,
		"duration_s": 2.8,
	},
	{
		"id": "lore.dig.kest_rescue.2",
		"zone": "2-1",
		"speaker": "Moss",
		"line": "Kest is clear of the sump. Watch the headframe cables; Swarm's awake.",
		"skippable": true,
		"duration_s": 2.8,
	},
]

const WAKING_INTRO_CARD := {
	"id": "lore.dig_depths.waking_card",
	"zone": "2-2",
	"title": "THE WAKING",
	"subtitle": "COLLAPSING SHAFT EXCAVATOR",
	"fallback_line": "Three floors down. Stay on the rim.",
	"skippable": true,
	"duration_s": 2.4,
}


static func world_two_cold_open(landmark_kind: String) -> Dictionary:
	return WORLD_TWO_COLD_OPEN.get(landmark_kind, {})


static func kest_rescue_banter() -> Array:
	return KEST_RESCUE_BANTER


const WORLD_THREE_COLD_OPEN := {
	"sky_island": {
		"id": "lore.isle.cold_open",
		"zone": "3-1",
		"title": "THE HANGING ISLE",
		"speaker": "Moss",
		"line": "Mesas gone gold, cloud sea below. Tally's cage hangs past the nets.",
		"skippable": true,
		"duration_s": 3.4,
	},
	"spire": {
		"id": "lore.crown.cold_open",
		"zone": "3-2",
		"title": "CROWN WORKS",
		"speaker": "Moss",
		"line": "Storm's in. Lightning walks the 330-metre Crown Spire on the beat.",
		"skippable": true,
		"duration_s": 3.4,
	},
}

const FOREMAN_CALL_IN := {
	"id": "lore.crown.foreman_call_in",
	"zone": "3-2",
	"title": "THE FOREMAN",
	"line": "Calling as scheduled. You are exactly on time.",
	"stats": [["SHIFTS RUN", "all of them"], ["WASTE", "designed out"], ["HANDS", "four, for now"]],
	"likes": ["LIKES", "YOU"],
	"cue": "foreman_chime",
	"skippable": true,
	"duration_s": 3.2,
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
	"Not dead. Just compiling a nicer bypass for the gate.",
	"Left your jumper clips cleaner than I found them. Mostly.",
	"Cut three command lines before lunch. Kettle stayed warm.",
	"Do not put me on the roster. Put me near tea.",
]


static func patch_quip_text(visit: int) -> String:
	if PATCH_CAMP_QUIPS.is_empty():
		return ""
	return String(PATCH_CAMP_QUIPS[posmod(visit, PATCH_CAMP_QUIPS.size())])


const YARD_HANDOFFS := [
	{"id": "call.yard.relay_camp", "after": "hold_the_relay", "next_stop": "enemy_camp", "speaker": "caisson_crew",
		"text": "Relay held. Clear the outpost and we'll open the yard."},
	{"id": "call.yard.camp_relay", "after": "enemy_camp", "next_stop": "hold_the_relay", "speaker": "caisson_crew",
		"text": "Outpost's clear. Hold the relay and we'll open the yard."},
	{"id": "call.yard.hauler_camp", "after": "hauler_bounty", "next_stop": "enemy_camp", "speaker": "crown_watch",
		"text": "Hauler down. Clear the outpost and the yard opens."},
	{"id": "call.yard.camp_hauler", "after": "enemy_camp", "next_stop": "hauler_bounty", "speaker": "crown_watch",
		"text": "Outpost's clear. Stop the hauler and the yard opens."},
	{"id": "call.yard.relay_hauler", "after": "hold_the_relay", "next_stop": "hauler_bounty", "speaker": "crown_watch",
		"text": "Relay held. Just the hauler between you and an open yard."},
	{"id": "call.yard.hauler_relay", "after": "hauler_bounty", "next_stop": "hold_the_relay", "speaker": "crown_watch",
		"text": "Hauler down. Hold the relay and we'll open the yard."},
]


static func job_handoff(done: String, target: Dictionary) -> Dictionary:
	if target.get("step", 0) == 2 and target.after == done:
		for row in YARD_HANDOFFS:
			if done == row.after and target.kind == row.next_stop:
				return row
	return {}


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
	{"id": "call.draft.meander", "on": "event_started", "arg": [0, "meander_flash_flood"], "world": 3, "speaker": "crown_watch",
		"text": ["Water round the bend. First thing all day running off beat.", "Bend's flooded. The Foreman wants the water back in line."]},
	{"id": "call.spillway.squall", "on": "event_started", "arg": [0, "dust_squall"], "world": 1, "speaker": "flume_crew",
		"text": ["Dust in the flume. Brindle's hook is cutting through it.", "Can't see the crane. Can still hear Brindle winding it up."]},
	{"id": "call.dig.monsoon", "on": "event_started", "arg": [0, "afternoon_monsoon"], "world": 2, "speaker": "caisson_crew",
		"text": ["Rain put six lamps out. The seventh's burning underwater.", "Water's over the lamps. One light still moving down there."]},
	{"id": "call.draft.cloudburst", "on": "event_started", "arg": [0, "cloudburst"], "world": 3, "speaker": "crown_watch",
		"text": ["Rain on every cable. The Foreman's counting drops now.", "Storm broke. The Foreman just ordered the rain to stop."]},
	{"id": "call.spillway.ambush", "on": "activity_done", "arg": [0, "ambush_altar"], "world": 1, "speaker": "flume_crew",
		"text": ["Ambush over. Their boots are coming down the flume.", "We heard the trap spring. Then we heard you."]},
	{"id": "call.spillway.plunge_pool", "on": "event_started", "arg": [0, "plunge_pool_flood"], "world": 1, "speaker": "pump_crew",
		"text": ["Pool's filling. Someone put a price tag on the river.", "Intake's running backwards. So much for the new arrows."]},
	{"id": "call.spillway.trestle", "on": "world_fact", "arg": [0, "trestle_landed"], "world": 1, "speaker": "flume_crew",
		"text": ["Trestle's down. We've still got the canal.", "Lost the trestle. Take the canal past the siphon."]},
	{"id": "call.spillway.patch_maker", "on": "maker_set_completed", "world": 1, "speaker": "patch", "requires_chapter": "patch.ch2",
		"text": ["Three from one maker. Warranty voided in chalk on your behalf.", "Nice rig splice. I added a paperclip so it hums better."]},
	{"id": "call.dig.warden_pit", "on": "beacon_unsealed", "arg": [0, 3], "world": 2, "speaker": "dig_crew",
		"text": ["Headframe gates unsealed. Pit stopped knocking for six seconds.", "Warden off the bench. Hoist bell rang once by itself.", "Pit Warden clocked out. We counted our fingers twice to check."]},
	{"id": "call.dig.warden_sinkhole", "on": "beacon_unsealed", "arg": [0, 4], "world": 2, "speaker": "caisson_crew",
		"text": ["Brood quieted. Pool dropped two rungs while nobody looked.", "Sinkhole gates open. Lamps turned back toward the door.", "Warden down in the dark. Our pumps finally agree on direction."]},
	{"id": "call.dig.tailings", "on": "event_started", "arg": [0, "tailings_slump"], "world": 2, "speaker": "dig_crew",
		"text": ["Bench slipped. Heard the knock before the stones went.", "That cut just settled. Nobody's digging on this shift."]},
	{"id": "call.dig.drain", "on": "event_started", "arg": [0, "cenote_drain"], "world": 2, "speaker": "caisson_crew",
		"text": ["Water's dropping. Somebody chalked our names below the old line.", "Pool's draining. There's a lit lamp on the bottom."]},
	{"id": "call.dig.ambush", "on": "activity_done", "arg": [0, "ambush_altar"], "world": 2, "speaker": "bench_crew",
		"text": ["That was the last of them. The rest is echo.", "Ambush cleared. We can hear the picks again."]},
	{"id": "call.dig.hauler", "on": "activity_done", "arg": [0, "hauler_bounty"], "world": 2, "speaker": "moss",
		"text": ["Found the missing lamps on that hauler. All seven.", "Hauler's stopped. Why's the load still knocking?"]},
	{"id": "call.dig.breach", "on": "world_fact", "arg": [0, "wall_crumbled"], "world": 2, "speaker": "bench_crew",
		"text": ["Wall gave way cleanly. Survey pins stayed right where they were.", "Broke straight through the seam. Bench crew owes you a shovel.", "New shortcut logged. The rock looked relieved, honestly."]},
	{"id": "call.dig.carve", "on": "carved", "at_least": [1, 0.8], "world": 2, "speaker": "dig_crew",
		"text": ["Good line on the red rim. Floor never even caught you.", "Riding the bank high. Safer than the pit floor today.", "Clean wall carve. The benches prefer fast wheels to slow boots."]},
	{"id": "call.dig.camp", "on": "activity_done", "arg": [0, "enemy_camp"], "world": 2, "speaker": "dig_crew",
		"text": ["Pit outpost cleared. Their kettle is cold, ours is not.", "Bench quiet again. We put the safety chalk back out."]},
	{"id": "call.dig.relay", "on": "activity_done", "arg": [0, "hold_the_relay"], "world": 2, "speaker": "caisson_crew",
		"text": ["Deep relay ours again. Still humming a tune nobody taught it.", "Gallery wire clean. The echo only answered once this time."]},
	{"id": "call.dig.swarm", "on": "swarm_scattered", "at_least": [1, 2], "world": 2, "speaker": "waking",
		"text": ["My triangles were sorted by size. You rolled through them.", "Do not scatter the fitters. They only wanted to sweep."]},
	{"id": "call.dig.evolved", "on": "evolution_fired", "world": 2, "speaker": "moss",
		"text": ["Bolted up in the dark. Still fits better than factory spec.", "Whatever just fused down there, keep it dry until supper."]},
	{"id": "call.dig.heft", "on": "heft_class_changed", "world": 2, "speaker": "moss",
		"text": ["Heavy in the pit. Good for walls, unkind to floors.", "Rolling deep now. Tell the timber shoring I said sorry."]},
	{"id": "call.dig.gamble", "on": "trade_taken", "arg": [0, "trade_risk"], "world": 2, "speaker": "moss",
		"text": ["Another gamble in the dark. I packed two extra lamps.", "Shook on it underground. Bold choice, thin ceiling.", "Keeper odds in a sinkhole. I brought dry socks just in case."]},
	{"id": "call.dig.kindness", "on": "trade_taken", "arg": [0, "trade_safe"], "world": 2, "speaker": "mind",
		"text": ["Subsurface alignment accepted. Grateful for your predictable metrics.", "Frictionless certainty below grade. Sunsetting your hesitation now.", "Synergistic choice logged underground. We appreciate your compliance."]},
	{"id": "call.dig.quick_break", "on": "quick_break", "arg": [0, 3], "world": 2, "speaker": "mind",
		"text": ["Accelerated pit deliverable noted. Please slow down for our forecast.", "Ahead of subsurface schedule. Your enthusiasm is being right-sized."]},
	{"id": "call.dig.patch_maker", "on": "maker_set_completed", "world": 2, "speaker": "patch", "requires_chapter": "patch.ch2",
		"text": ["Full maker stack underground. That voids two warranties and one governor.", "Spliced three matching parts. Even the pit echo approved."]},
	{"id": "call.dig.patch_ult", "on": "ultimate_landed", "at_least": [2, 3], "world": 2, "speaker": "patch", "requires_chapter": "patch.ch2",
		"text": ["Loud landing. Tripped four Foreman audit relays in one bar.", "Not dead, just admiring how hard that rattled my kettle."]},
	{"id": "call.chapter.sable_drop", "on": "drop_landed", "at_least": [0, 3], "world": 2, "speaker": "sable", "pilot": "pylon_engineer", "requires_chapter": "pylon_engineer.ch3",
		"text": ["Dropped clean into the pit. Next time vault the headframe first.", "Good drop down there. The arches make even better launch ramps."]},
	{"id": "call.dig.drop.sable", "on": "drop_landed", "at_least": [0, 3], "world": 2, "speaker": "sable", "pilot": "pylon_engineer",
		"text": ["Nice pit drop. I would have launched off the hoist beam.", "Big landing underground. Left a dent shaped like an encore."]},
	{"id": "call.dig.drop.rivet", "on": "drop_landed", "at_least": [0, 3], "world": 2, "speaker": "rivet", "pilot": "runner_gunner",
		"text": ["Heard that drop three benches up. Sounded right on seam.", "Clean underground smash. I would still be moving past it."]},
	{"id": "call.dig.drop.kest", "on": "drop_landed", "at_least": [0, 3], "world": 2, "speaker": "kest", "pilot": "demolitions_caster",
		"text": ["Zero seismic measurement before dropping. Somehow worked anyway.", "Loud hit on the pit floor. Mind the ceiling next time."]},
	{"id": "call.dig.drop.tarn", "on": "drop_landed", "at_least": [0, 3], "world": 2, "speaker": "tarn", "pilot": "tarn",
		"text": ["Hope the pit timbers forgave that landing. Sounded heavy.", "Several down at once. Tell the benches excuse me for me."]},
	{"id": "call.dig.drop.tally", "on": "drop_landed", "at_least": [0, 3], "world": 2, "speaker": "tally", "pilot": "tally",
		"text": ["One drop, three rigs clocked out. Clean entry on the wire.", "Logged as a subsurface bulk settlement. Honest ledger work."]},
	{"id": "call.dig.drop.cannon", "on": "drop_landed", "at_least": [0, 3], "world": 2, "speaker": "cannon", "pilot": "remembered_cannon",
		"text": ["Textbook subterranean grouping. Sorry. Trying to sound less tidy.", "Nice crater down there. Waking probably heard every note."]},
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
	{"id": "call.highdraft.carve", "on": "carved", "at_least": [1, 0.8], "world": 3, "speaker": "roost_crew",
		"text": ["Clean rim ride over open cloud. Net crew applauds politely.", "Holding the lip in crosswind. Our knots hold under you.", "Fine carving on the sky edge. Kept both wheels above cloud."]},
	{"id": "call.highdraft.ring_out", "on": "enemy_ringed_out", "world": 3, "speaker": "roost_crew",
		"text": ["Over the cloud lip. Net crew filed it under weather.", "Clean ring-out. That slab crew finally gets a break.", "Down into the cloud sea. Tell the weavers to bill Brindle."]},
	{"id": "call.highdraft.camp", "on": "activity_done", "arg": [0, "enemy_camp"], "world": 3, "speaker": "crown_watch",
		"text": ["Highdraft outpost quiet. The wind took their clipboard anyway.", "Deck cleared at golden hour. Tea stays tethered up here."]},
	{"id": "call.highdraft.relay", "on": "activity_done", "arg": [0, "hold_the_relay"], "world": 3, "speaker": "crown_watch",
		"text": ["Signal mast back on our beat. Lightning sounded slightly annoyed.", "Crown relay ours. We turned the Foreman's hold music off."]},
	{"id": "call.highdraft.adapted", "on": "mind_adapted", "world": 3, "speaker": "mind",
		"text": ["Behavioural alignment updated. Grateful for your predictable key learnings.", "Habit telemetry ingested. We have right-sized our response accordingly.", "Predictive synergy active. Please consider varying your deliverables."]},
	{"id": "call.highdraft.evolved", "on": "evolution_fired", "world": 3, "speaker": "moss",
		"text": ["Fused mid-air over cloud. I did not pack instructions for that.", "That bolt-up holds at altitude. Keep it pointed at the Crown."]},
	{"id": "call.highdraft.heft", "on": "heft_class_changed", "world": 3, "speaker": "moss",
		"text": ["Heavy for a hanging island. Watch the gust lips out there.", "Serious heft up high. The sky cables are earning their keep."]},
	{"id": "call.highdraft.gamble", "on": "trade_taken", "arg": [0, "trade_risk"], "world": 3, "speaker": "moss",
		"text": ["Gambling up in the clouds. Supper stays hot either way.", "Took the long odds at altitude. Kept the kettle going.", "Keeper gamble on the Crown run. Proud of the nerve."]},
	{"id": "call.highdraft.kindness", "on": "trade_taken", "arg": [0, "trade_safe"], "world": 3, "speaker": "mind",
		"text": ["Upper deck efficiency confirmed. Sunsetting your variance automatically.", "Comfort selected at the Crown. Grateful for your loyal metrics.", "Synergistic alignment near summit. Your return time stays blank."]},
	{"id": "call.highdraft.patch_maker", "on": "maker_set_completed", "world": 3, "speaker": "patch", "requires_chapter": "patch.ch2",
		"text": ["Wok dish picked up that maker synergy. Foreman logs look confused.", "Three matched parts at altitude. My spare capacitor salutes you."]},
	{"id": "call.highdraft.patch_ult", "on": "ultimate_landed", "at_least": [2, 3], "world": 3, "speaker": "patch", "requires_chapter": "patch.ch2",
		"text": ["Nice sky strike. Spiked the Crown switchboard clean off grid.", "Played dead through the shockwave. Checked telemetry. Very tidy mess."]},
	{"id": "call.chapter.tally_drop", "on": "drop_landed", "at_least": [0, 3], "world": 3, "speaker": "tally", "pilot": "tally", "requires_chapter": "tally.ch3",
		"text": ["Three grounded on one drop. Clean jumper tap, zero line drift.", "Nice spike on the trunk line. Relay board caught every spark."]},
	{"id": "call.highdraft.drop.sable", "on": "drop_landed", "at_least": [0, 3], "world": 3, "speaker": "sable", "pilot": "pylon_engineer",
		"text": ["High altitude drop. Now launch off the spire and beat that.", "Clean smash over the clouds. That was practically my episode."]},
	{"id": "call.highdraft.drop.rivet", "on": "drop_landed", "at_least": [0, 3], "world": 3, "speaker": "rivet", "pilot": "runner_gunner",
		"text": ["Felt that landing through the wind line. Straight and loud.", "Good drop up top. Crosswind never even nudged your arc."]},
	{"id": "call.highdraft.drop.kest", "on": "drop_landed", "at_least": [0, 3], "world": 3, "speaker": "kest", "pilot": "demolitions_caster",
		"text": ["Committed straight through the updraft. Even I would not wait.", "Three rigs cleared on my old roost. Tidy work."]},
	{"id": "call.highdraft.drop.tarn", "on": "drop_landed", "at_least": [0, 3], "world": 3, "speaker": "tarn", "pilot": "tarn",
		"text": ["Big drop on a narrow island. Hope the nets caught everyone.", "Gentle landing, comparatively. The whole deck still rattled."]},
	{"id": "call.highdraft.drop.tally", "on": "drop_landed", "at_least": [0, 3], "world": 3, "speaker": "tally", "pilot": "tally",
		"text": ["Three down in crosswind. Audited as one efficient swing.", "Logged three outages on the Crown ledger. No drift."]},
	{"id": "call.highdraft.drop.cannon", "on": "drop_landed", "at_least": [0, 3], "world": 3, "speaker": "cannon", "pilot": "remembered_cannon",
		"text": ["Off-beat landing at the Crown. The Foreman hates that.", "Clean drop in the storm. Reminds me why I switched sides."]},
]

const CAMP_EXCHANGES := [
	{
		"id": "ex.sable_ch2_ramp",
		"requires_chapter": "pylon_engineer.ch2",
		"pilots": ["pylon_engineer", "runner_gunner"],
		"lines": [
			{"speaker": "sable", "text": "Brindle logged my mark as a structural hazard. I kept the slip."},
			{"speaker": "rivet", "text": "You cleared the dam rim at speed. Hazards do not steer that clean."},
		],
	},
	{
		"id": "ex.rivet_ch3_seam",
		"requires_chapter": "runner_gunner.ch3",
		"pilots": ["runner_gunner", "demolitions_caster"],
		"lines": [
			{"speaker": "rivet", "text": "The Dig benches echo straight down. Good acoustics for a fast line."},
			{"speaker": "kest", "text": "You ran past three seismic pins without blinking. I counted them."},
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
			{"speaker": "cannon", "text": "All four families answered in order today. First time off the grid."},
			{"speaker": "tarn", "text": "Sounded softer from the bench. Like you meant the last note."},
		],
	},
	{
		"id": "ex.moss_ch3_lamps",
		"requires_chapter": "moss.ch3",
		"pilots": ["pylon_engineer", "demolitions_caster"],
		"lines": [
			{"speaker": "moss", "text": "Waking went back under. Kept six lamps dry for the next run."},
			{"speaker": "kest", "text": "Seven came back up, Moss. The extra one is still humming."},
			{"speaker": "sable", "text": "Leave it on the fence. Good beacon for the landing."},
		],
	},
	{
		"id": "ex.crew_ch5_supper",
		"requires_chapter": "moss.ch5",
		"pilots": ["pylon_engineer", "runner_gunner", "tally"],
		"lines": [
			{"speaker": "moss", "text": "Mind stamped HIRED and took a bench. Supper is actually on time."},
			{"speaker": "tally", "text": "Trunk lines are quiet. First clean circuit since the Spillway flooded."},
			{"speaker": "rivet", "text": "Visor up for stew. Nobody mention the extra plate."},
		],
	},
]

const CAMP_QUIPS_BY_CHAPTER := {
	"pylon_engineer": {
		2: ["Brindle's mark is on my hull. Makes the ramp faster.", "Slag Bowl owes me a fresh paint coat. Next shift."],
		4: ["Highdraft cable makes a fair slingshot. Mind the cloud shelf.", "Flew past the lookout tower twice. Nobody waved back."],
		5: ["Off the clock, still rolling. Moss left the gate propped.", "Foreman asked for my schedule. Handed it an empty card."],
	},
	"runner_gunner": {
		2: ["Brindle audited my speed. Came up short by two gears.", "Good footing past the dam now. Keep the line straight."],
		4: ["Wind tries to bend the rail up top. Let it try.", "Heard the Crown masts hum. Clear path straight through."],
		5: ["Visor up for one shift. Camp looks smaller than it sounds.", "Never clocked out, still here for supper. Fair trade."],
	},
	"demolitions_caster": {
		2: ["Measured Brindle's charge twice. Still committed half a beat early.", "Good smoke over the Spillway. Hardly hesitated at all."],
		4: ["Back over the Highdraft roosts. The updraft remembers my wings.", "Old perch still holds weight. Checked it before landing."],
		5: ["No second pass this time. Picked a line and kept it.", "Tea is hot and I decided immediately. Mark the calendar."],
	},
	"tarn": {
		2: ["Brindle talked to the claw. I waved from the cockpit.", "Gave the gate a gentle tap. It still fell over."],
		4: ["Highdraft rims are narrow. Told the heavy frames to watch out.", "Knocked a slab crew over the cloud line. Felt rude."],
		5: ["The Mind asked for a duet. We kept the volume low.", "Quiet fire, quiet claw. Good evening for the bench."],
	},
	"tally": {
		2: ["Splice held through the Slag Bowl. Zero voltage sag on return.", "Brindle's tags run on thin wire. Easy tap at speed."],
		4: ["Counter-audited the Crown relay. Jumper clips ran warm all shift.", "Every trunk up there answers an older switchboard code."],
		5: ["Final patch seated clean. No ghost traffic left on the wire.", "Oxblood rig is cool for once. Put the kettle on."],
	},
	"remembered_cannon": {
		2: ["Brindle filed me as surplus artillery. Flattering, mostly.", "Kept the barrel low past the dam. Old habits fade slowly."],
		4: ["Four families sang in order today. Nobody scheduled the bar.", "Highdraft lanes feel familiar. Better from the crew's side."],
		5: ["Played the old tune backwards until it belonged to us.", "Foreman sits on the bench now. Still counts the biscuits."],
	},
	"line_splicer": {
		2: ["Found my old jumper lead behind the gate. Still warm.", "Chalk arrow pointed straight at Brindle's relay box."],
		4: ["Highdraft trunk lines carry two signals now. Both clean.", "Re-spliced the ridge drop without breaking stride."],
		5: ["Every bench wire ends back at this fire. Kettle is hot.", "Took my name off the wall and put it on the board."],
	},
}
