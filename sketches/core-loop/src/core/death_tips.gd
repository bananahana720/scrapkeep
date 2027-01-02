extends RefCounted

const EventKinds := preload("res://src/core/event_kinds.gd")
const DeathCause := preload("res://src/core/death_cause.gd")


const HEAD := "Next shift"
const MAX_CHARS := 82
const GAP_RATIO := 0.7
const GAP := "Punch %d met %s's plating %d. Roll up more scrap for more punch."
const DRAWN := "Every hit is drawn on the floor first. Read the mark, then move."

const ROWS := {
	"E01": "Ram a chaser while it crouches to lunge. The lunge never comes.",
	"E02": "A shell lands on the ring it draws ahead of you. Change line once it is down.",
	"E03": "The drop hammer lands on its ring. Roll out, then hit its core when it opens.",
	"E04": "The drop hammer charges down its lane. Step aside, then hit its open core.",
	"E26": "The Dispatcher's pod lands on its ring. Roll out, then go up the mast after it.",
	"E34": "The hook swings down its lane and back. Step out, then hit the core when it opens.",
	"E35": "The gate leaf falls where the crane marks. Roll clear, then hit its open core.",
	"E40": "Cross a boom at top speed and its floats pop. Slower, and it pins you.",
	"E41": "A tail loader throws behind itself. Ram its open nose while the tail is up.",
	"E42": "When a toller's stay cracks, count one second and jump.",
	"E43": "Slag burns as long as it glows. Jump it, or go round behind the pot.",
	"E44": "When a powder car lets a keg go, ram the keg. It flies the way you roll.",
	"B02": "Jump the slag ring, or cross it on a water vent.",
	"B03": "Leave the charge lane sideways. A lane that ends in the rim wall stuns him open.",
	"W08": "The rope lies down across your way before it strikes. Jump it.",
	"W09": "The stone hangs before it falls. Shoot it there, or turn off its ring.",
	"W10": "It breathes over the side its head turns to. The other side is safe.",
	"W11": "Curled, it rolls down its lane and stops for nothing. Step aside.",
	"W12": "Hit it once, then leave the ring. Its tail comes round.",
	"W13": "It comes down on the ring in the middle. Wait beside it.",
	"brindle_crate": "Crates drop where your line is going. Change it once the ring stops moving.",
	"plated_brute": "The brute marks its slam on the floor and its hurl in the air. Leave the mark.",
	"warden": "Back off the Warden as its ring fills. Jump any slag it leaves.",
	"warden_caisson": "He only opens when you come flying out of the lit tube.",
	"warden_pulse": "Its circle lands short of where you roll. Boost on or turn before it closes.",
	"warden_counter": "A staggered Warden charges one counter-pulse. Hit the core, then clear its ring.",
	"waking_bite": "The mark lies where you are heading. Turn, jump or boost before its bars are full.",
	"waking_fall": "A slab lands where you are heading. Change your line before its bars are full.",
	"waking_broom": "Jump the broom as it comes round, or roll fast along with it.",
	"curse_ball": "Your curse rolls the line you rolled. Let its front pass, then hit its back.",
	"silt_boil": "Mud boils up where you stay too long. Keep rolling.",
	"lightning": "The bolt you carry bursts when its ring closes. Reach a thrower before that.",
}

const BY_THREAT := {
	"threat_lane": "The rails on the floor are its lane. Step out before the fill arrives.",
	"threat_instant": "The striped ring closes, then hits. Be outside it when it shuts.",
	"threat_projectile": "The reticle marks the landing. Change line before it arrives.",
	"threat_wave": "The bright front is the wave. Be over it or past it when it arrives.",
}


# `fight` is the row of a fight that has one thing to say, whatever landed.
static func line(source: String, attack := "", gap := {}, fight := "") -> String:
	if source == "":
		return ""
	if ROWS.has(fight):
		return String(ROWS[fight])
	if short_build(gap):
		return GAP % [int(gap["punch"]), String(gap.get("who", "the Warden")), int(gap["plating"])]
	var id := DeathCause.row_id(source, attack)
	for key in [id, "%s_%s" % [source, attack], source]:
		if ROWS.has(key):
			return String(ROWS[key])
	if id != "":
		return String(BY_THREAT.get(EventKinds.attack_threat(id), DRAWN))
	return DRAWN if source in DeathCause.MIXED else ""


static func shown(tip: String) -> String:
	return "%s: %s" % [HEAD, tip] if tip != "" else ""


static func short_build(gap: Dictionary) -> bool:
	var plating := float(gap.get("plating", 0.0))
	return plating > 0.0 and float(gap.get("punch", 0.0)) < plating * GAP_RATIO
