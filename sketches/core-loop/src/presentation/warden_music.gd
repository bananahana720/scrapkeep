extends RefCounted

# How a Warden's fight music rises and falls, per band (a pack's theme). The packs' files stay as
# they are: a row turns the band's own stems up or down in a section and brings in guests, stems of
# other packs that play only while that section does. The sequencer opens a guest with its section
# and lets it go with it, so the music follows the fight and never holds it up. A band without a
# row plays as its pack is written.
#
# own: dB on the band's stems by section.
# swells: how a stem moves as its section opens: swell [from dB, to dB, bars it waits, bars it takes];
# open_hz, the voice starts with nothing above this pitch and is whole after open_bars.
# guests: the stems of other packs by section, with the same swell and open_hz.
# fill: a guest that plays from a landed hit up to the drop's beat, ending at its end_bar.
# ring: the bars the band takes to fade when a breath cuts in, by stem.
# Bars are the section's own; a guest's start_bar counts the bars of its own clip,
# and an on_entry guest starts there wherever in the bar its section begins.

const SILENT_DB := -80.0
const HELD := {"drums": -4.5, "bass": -4.5, "other": -4.5}
# The entrance: a far drum over the bass, the tune last, so the Warden's first warning is heard.
const FAR := {"drums": -12.5, "bass": 0.0, "other": SILENT_DB}
const WAKE := {
	"drums": {"swell": [-8.0, 0.0, 0.0, 4.0], "open_hz": 2500.0, "open_bars": 4.0},
	"bass": {"swell": [4.5, 0.0, 2.5, 1.5]},
	"other": {"swell": [SILENT_DB, 0.0, 3.5, 0.5]},
}
# World 3's bands carry their bass inside the tune, so there the tune starts dark in its place.
const FAR_TUNE := {"drums": -12.5, "bass": SILENT_DB, "other": -4.5}
const WAKE_TUNE := {
	"drums": {"swell": [-8.0, 0.0, 0.0, 4.0], "open_hz": 2500.0, "open_bars": 4.0},
	"other": {"swell": [-3.0, 0.0, 0.0, 4.0], "open_hz": 300.0, "open_bars": 4.0},
}
const DARK := {"other": {"open_hz": 300.0, "open_bars": 1000.0}}
# The band's last notes under the breath, in bars.
const RING := {"drums": 0.75, "bass": 0.5, "other": 1.0}
# The park's tune is back at once over a softer band. Its bass rests in these bars and thin armour takes the tune
# away, so the drums carry the way home from its first beat.
const HOME := {
	"drums": {"swell": [-5.0, 0.0, 0.0, 2.0]},
	"bass": {"swell": [-6.0, 0.0, 0.0, 2.0]},
}
const HIT := {"pack": "mind", "clip": "pivot", "stem": "drums", "volume_db": 0.0, "lowpass_hz": null, "on_entry": true, "swell": [0.0, SILENT_DB, 0.25, 0.5]}
const HOME_HIT := {"pack": "mind", "clip": "pivot", "stem": "drums", "volume_db": 1.0, "lowpass_hz": null, "on_entry": true, "swell": [0.0, SILENT_DB, 0.25, 0.75]}
# One world's guests: the drums of its older boss climb in as the guard gives, and the tune the
# player rolled to there is what is left when it breaks.
const W1_DRUMS := {"pack": "boss_brindle", "clip": "build", "stem": "drums", "volume_db": 0.0, "lowpass_hz": null, "late_ms": 8.0, "swell": [-14.0, 0.0, 0.0, 4.0]}
const W1_TUNE := {"pack": "roam_spillway", "clip": "calm", "stem": "other", "volume_db": 6.0, "lowpass_hz": null, "swell": [-12.0, 0.0, 0.0, 1.5], "open_hz": 900.0, "open_bars": 2.0}
const W2_DRUMS := {"pack": "boss_waking", "clip": "build", "stem": "drums", "volume_db": 0.0, "lowpass_hz": null, "late_ms": -8.0, "swell": [-14.0, 0.0, 0.0, 4.0]}
const W2_TUNE := {"pack": "roam_dig", "clip": "calm", "stem": "other", "volume_db": 5.0, "lowpass_hz": null, "start_bar": 8.0, "swell": [-12.0, 0.0, 0.0, 1.5], "open_hz": 900.0, "open_bars": 2.0}
# World 3's two bands are cut from one take, so each is the other's second drummer and both keep one beat. For
# the crown it starts at bar 5: the four bars before are the crown's own.
const W3_DRUMS := {"pack": "highdraft_crown", "clip": "build", "stem": "drums", "volume_db": -2.0, "lowpass_hz": null, "swell": [-14.0, 0.0, 0.0, 4.0]}
const CROWN_DRUMS := {"pack": "highdraft", "clip": "build", "stem": "drums", "volume_db": -2.0, "lowpass_hz": null, "start_bar": 4.0, "swell": [-14.0, 0.0, 0.0, 4.0]}
const W3_TUNE := {"pack": "roam_highdraft", "clip": "calm", "stem": "other", "volume_db": 6.0, "lowpass_hz": null, "swell": [-12.0, 0.0, 0.0, 1.5], "open_hz": 900.0, "open_bars": 2.0}
# After the fall the same tune lies under the relief, 4 to 5 dB under the level the park is rolled at, over four even
# bars. Each lifts its quiet end, World 2's most, so the bed never sinks into a hole before the tune is back.
const W1_BED := {"pack": "roam_spillway", "clip": "travel", "stem": "other", "volume_db": -5.2, "lowpass_hz": null, "start_bar": 4.0, "swell": [0.0, 1.0, 1.5, 0.5]}
const W2_BED := {"pack": "roam_dig", "clip": "travel", "stem": "other", "volume_db": -7.0, "lowpass_hz": null, "start_bar": 0.0, "swell": [0.0, 4.0, 2.0, 1.0]}
const W3_BED := {"pack": "roam_highdraft", "clip": "travel", "stem": "other", "volume_db": -7.9, "lowpass_hz": null, "start_bar": 12.0, "swell": [0.0, 1.0, 3.0, 1.0]}
# Out of the relief the fight's own drums climb back in from afar, the last four bars of their phrase, so the closing chord
# is led up to and does not fall out of an empty bar. The first bar stays the tune's alone.
const DAM_RISE := {"pack": "spillway", "clip": "build", "stem": "drums", "volume_db": 0.0, "lowpass_hz": null, "start_bar": 12.0, "swell": [-16.0, -2.0, 0.75, 3.25], "open_hz": 400.0, "open_bars": 3.5}
const FLUME_RISE := {"pack": "cable_reach", "clip": "build", "stem": "drums", "volume_db": 0.0, "lowpass_hz": null, "start_bar": 12.0, "swell": [-16.0, -2.0, 0.75, 3.25], "open_hz": 400.0, "open_bars": 3.5}
const UPPER_RISE := {"pack": "dig_upper", "clip": "build", "stem": "drums", "volume_db": 0.0, "lowpass_hz": null, "start_bar": 12.0, "swell": [-16.0, -2.0, 0.75, 3.25], "open_hz": 400.0, "open_bars": 3.5}
const DEEP_RISE := {"pack": "dig_deep", "clip": "build", "stem": "drums", "volume_db": 0.0, "lowpass_hz": null, "start_bar": 12.0, "swell": [-16.0, -2.0, 0.75, 3.25], "open_hz": 400.0, "open_bars": 3.5}
const ISLES_RISE := {"pack": "highdraft", "clip": "build", "stem": "drums", "volume_db": 0.0, "lowpass_hz": null, "start_bar": 12.0, "swell": [-16.0, -2.0, 0.75, 3.25], "open_hz": 400.0, "open_bars": 3.5}
const CROWN_RISE := {"pack": "highdraft_crown", "clip": "build", "stem": "drums", "volume_db": 0.0, "lowpass_hz": null, "start_bar": 12.0, "swell": [-16.0, -2.0, 0.75, 3.25], "open_hz": 400.0, "open_bars": 3.5}
const DROP_HIT := {"pack": "mind", "clip": "pivot", "stem": "drums", "volume_db": 6.0, "lowpass_hz": null, "on_entry": true, "swell": [0.0, SILENT_DB, 0.25, 0.5]}
# The flume's own drop is written without a bass, so the bass of its bars before the drop plays on through it.
const FLUME_BASS := {"pack": "cable_reach", "clip": "open", "stem": "bass", "volume_db": 4.0, "lowpass_hz": null}
# The second act's drums over the first's sparse ones, both cut from one take. They strike 5.7 ms after them.
const UPPER_DRUMS := {"pack": "dig_deep", "clip": "drop", "stem": "drums", "volume_db": -3.0, "lowpass_hz": null, "late_ms": -5.7}
# A hardstyle kick the game makes itself (deck_fx.gd), under drops that are written without a low end: one a beat,
# its tail on midi, the note both bands stand on.
const KICKS := {"pack": "made", "clip": "kick", "stem": "drums", "midi": 31, "volume_db": -9.0, "lowpass_hz": null}
# Outside the dam a drop brings drums only: no tune from another key.
const W1 := {
	"own": {"pivot": FAR, "build": HELD, "telegraph": HELD, "open": HELD, "break": HELD, "drop": {"drums": -1.5, "bass": SILENT_DB, "other": 1.0}},
	"swells": {"build": WAKE, "home": HOME},
	"ring": RING,
	"guests": {"telegraph": [W1_DRUMS], "open": [W1_TUNE, HIT], "break": [W1_BED, FLUME_RISE, HIT], "home": [HOME_HIT], "drop": [DROP_HIT, FLUME_BASS]},
}
const W2 := {
	"own": {"pivot": FAR, "build": HELD, "telegraph": HELD, "open": HELD, "break": HELD, "drop": {"drums": -1.5, "bass": 4.0, "other": 1.0}},
	"swells": {"build": WAKE, "home": HOME},
	"ring": RING,
	"guests": {"telegraph": [W2_DRUMS], "open": [W2_TUNE, HIT], "break": [W2_BED, DEEP_RISE, HIT], "home": [HOME_HIT], "drop": [DROP_HIT]},
}
const W3 := {
	"own": {"pivot": FAR_TUNE, "build": HELD, "telegraph": HELD, "open": HELD, "break": HELD, "drop": {"drums": 0.0, "other": 2.0}},
	"swells": {"pivot": DARK, "build": WAKE_TUNE, "home": HOME},
	"ring": RING,
	"guests": {"telegraph": [W3_DRUMS], "open": [W3_TUNE, HIT], "break": [W3_BED, ISLES_RISE, HIT], "home": [HOME_HIT], "drop": [DROP_HIT, KICKS]},
}
const ROWS := {
	"cable_reach": W1,
	"dig_upper": {
		"own": W2["own"],
		"swells": W2["swells"],
		"ring": RING,
		"guests": {"telegraph": [W2_DRUMS], "open": [W2_TUNE, HIT], "break": [W2_BED, UPPER_RISE, HIT], "home": [HOME_HIT], "drop": [DROP_HIT, UPPER_DRUMS]},
	},
	"dig_deep": W2,
	"highdraft": W3,
	"highdraft_crown": {
		"own": W3["own"],
		"swells": W3["swells"],
		"ring": RING,
		"guests": {"telegraph": [CROWN_DRUMS], "open": [W3_TUNE, HIT], "break": [W3_BED, CROWN_RISE, HIT], "home": [HOME_HIT], "drop": [DROP_HIT, KICKS]},
	},
	"spillway": {
		"own": {"pivot": FAR, "build": HELD, "telegraph": HELD, "open": HELD, "break": HELD, "drop": {"drums": -1.5, "bass": 4.0, "other": 1.0}},
		"swells": {"build": WAKE, "home": HOME},
		"ring": RING,
		"guests": {
			"telegraph": [W1_DRUMS],
			"open": [W1_TUNE, HIT],
			"break": [W1_BED, DAM_RISE, HIT],
			"home": [HOME_HIT],
			"drop": [
				DROP_HIT,
				# The first beat belongs to the hit; the second drummer follows it.
				{"pack": "boss_brindle", "clip": "drop", "stem": "drums", "volume_db": 2.0, "lowpass_hz": null, "late_ms": 8.0, "swell": [SILENT_DB, 0.0, 0.2, 0.04]},
				{"pack": "waking", "clip": "build", "stem": "other", "volume_db": -3.0, "lowpass_hz": null, "start_bar": 12.0},
			],
		},
		"fill": {"pack": "boss_brindle", "clip": "pivot", "stem": "drums", "volume_db": -1.0, "lowpass_hz": null, "end_bar": 0.5},
	},
}

# A hard blow of the ball takes a phase off the Warden: it stands alone, the band is silent, and the drop
# comes on the first beat this long after it. A half bar could put it on the warning a Warden gives 1.5 s after the
# blow. The blow that beats the Warden is not one of these.
const PHASE_RETURN := {"wait_s": 0.6, "per_bar": 4}

# A test's rows, in place of ROWS.
static var stand_in := {}


static func reset_for_tests() -> void:
	stand_in = {}


static func row(theme: String) -> Dictionary:
	return (stand_in if not stand_in.is_empty() else ROWS).get(theme, {})


# resumed: the band comes back into a running fight, so its pivot is as loud as the fight itself.
static func own_db(form: Dictionary, section: String, stem: String, resumed := false) -> float:
	var level_of := "build" if resumed and section == "pivot" else section
	return float((form.get("own", {}) as Dictionary).get(level_of, {}).get(stem, 0.0))


# The band's own swells as a section opens. The build has them only as the fight's entrance, never
# when it comes back after a drop, a breath or an ultimate.
static func swells(form: Dictionary, section: String, after: String, resumed := false) -> Dictionary:
	if (section == "build" and after != "pivot") or (resumed and section in ["pivot", "build"]):
		return {}
	return (form.get("swells", {}) as Dictionary).get(section, {})


static func level(db: float) -> float:
	return 0.0 if db <= SILENT_DB else db_to_linear(db)


static func guests(form: Dictionary, section: String) -> Array:
	return (form.get("guests", {}) as Dictionary).get(section, [])


# Every guest a band can bring in, so all of them are read with the band and none in a fight.
static func cast(form: Dictionary) -> Array:
	var all: Array = []
	for section in form.get("guests", {}):
		all.append_array(form["guests"][section])
	if form.has("fill"):
		all.append(form["fill"])
	return all
