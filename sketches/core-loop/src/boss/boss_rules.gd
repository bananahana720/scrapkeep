extends RefCounted

const BigBlow := preload("res://src/boss/big_blow.gd")
const QUIET_HITS := preload("res://src/core/hit_marks.gd").QUIET

const POSTURE := {"curve": 2.0, "ram_shatters": false, "mult_max": 1.5}
const MAX_HP := 4.0
const MIND_FAMILIES := ["lane", "split_lane", "rush", "plate"]
const PHASE_NAMES := ["Requisition", "Furnace", "Scuttle"]
const PHASE_MIN_SECONDS := [28.0, 24.0, 22.0]
const HELD_BANK := 50.0
const REEL_GAP := 0.5
const REEL_HITS := 12
const REEL_SCRAP := 10
const REEL_PICKUPS := 2
const REEL_REACH := 9.0
const REEL_SPREAD := 1.6
const REEL_PERIOD_MULT := 1.5
const REEL_MAX_GAP := 5.5
const REEL_SLAG_PERIOD := 3.0
const REEL_SLAG_LIVE := 3.0
const INTRO_SECONDS := 3.0

const HULL_PLATING := 110.0
const CLASH_PUNCH := 150.0
const CLASH_STUN := 2.0
# A ball that saw the crash from the far bank rolls 40 m to him inside this window.
const WALL_STUN := 5.0
# Slag keeps this far from him while he is open, and his next lane waits until he has shut.
const OPEN_DRY_R := 14.0
# A ram that stops his run only opens him. The next one counts, from here on. After the ram that counts he shuts this soon.
const CLASH_RAM_AFTER := 0.4
# He learns from it: no ball breaks a bow this thick, and only the wall takes the plate off it again.
const BOW_SET := 900.0
# On his last plate he runs twice: out of the first crash he comes straight back, the second one opens him. Two horns say so.
const SECOND_HORN := 0.4
const OPEN_AFTER_RAM := 0.6
const SHUT_BEAT := 0.5
# The wall burns only after this many runs, so he never lets the player wait out a fire right after an opening.
const RUNS_PER_FIRE := 2
const REBUFF_GAP := 0.8
const CAP_MULT := 1.5
const CONTACT_KINDS := ["stomp", "ram", "slam"]
const CAP_KINDS := ["stomp", "slam"]
const CAP_REACH := 2.6
const OPEN_PLATING := 0.01
# The sand ring where he will land. Catching him is a contact, never a radius.
const SCOOTER_LANDING := 3.5
const ABOVE := 1.2

const CRANE_PERIOD := 2.7
const CRANE_WARN := 1.4
# From the moment one lane is clear until the other bar strikes.
const CRANE_BREATH := 1.5
const CRANE_SWEEP := 1.2
const CRANE_SPAN := 1.3962634
const CRANE_BAND := Vector2(3.0, 20.0)
const CRANE_REACH := 5.0
const STEAL_SHARE := 0.2
const STEAL_MIN := 10
const STEAL_MAX := 60
const DRIP := 0.2
const PICKUP_REACH := 2.6
const PICKUP_LIFE := 12.0
const SPILL_PILES := 6
const SPILL_AHEAD := 9.0
const SPILL_SIDE := 4.5
# With no sweep to answer for this long he shakes a hanging load loose and sweeps with the free crane.
const SHAKE_AFTER := 3.5
const SHAKE_TELL := 1.0
const CIRCLE_SPEED := 4.0
const CIRCLE_RADIUS := 16.0

const FURNACE_CLOSE_BAND := Vector2(5.5, 16.0)
const SLAG_WARN := 2.5
const SLAG_LIVE := 3.0
const SLAG_GAP := 0.5
const SLAG_REACH := 1.8
const SLAG_BOUNCE_UP := 14.0
const SLAG_BOUNCE_OUT := 10.0
const QUENCH_SECONDS := 8.0
const VENT_COOLDOWN := 10.0
const VENT_REACH := 2.8

# The head of every warning: he aims, and the empty mark slides. What is left of it is the player's.
const AIM_SECONDS := 0.5
# A ball at full speed sees the finished mark for this long. A shorter warning comes off the aim.
const FAST_SEES := 0.9

const CHARGE_WARN := 2.4
# An inner ring or a charge that he calls out first warns this long.
const CUED_WARN := 0.9
const CHARGE_SPEED := 30.0
const CHARGE_OVERSHOOT := 10.0
const CHARGE_RECOVER := 1.0
const CHARGE_REST := 1.4
const CHARGE_HOLD := 0.8
const CHARGE_SEEK := 1.6
const CHARGE_SIDLE := 7.0
const CHARGE_BRAKE := 25.0
# Hull and ball together. With less room than this in front of the wall he stops dead at the ball.
const CHARGE_PASS := 16.0
const CHARGE_SHOVE_SIDE := 12.0
const CHARGE_SHOVE_UP := 9.0
const CHARGE_GRACE := 1.0
const CHARGE_STOP_R := 49.0
const CHARGE_TURN_RATE := 2.88
const CHARGE_TURN_SETTLE := 0.15
const CHARGE_TURN_SNAP := 0.001
const HOOK_BRACE_LEAD := 0.2
const SCUTTLE_HINT := "hint_wall_bait"

const EJECT_FLIGHT := 2.5
const SCOOTER_SPEED := 11.0
const SCOOTER_SLOW := 0.75
const SCOOTER_SLOW_SECONDS := 1.5
const SCOOTER_MIN_SPEED := 5.0
const SCOOTER_RING := 52.0
# He sees a blocked way this far ahead and spins about.
const SCOOTER_STOP := 5.0
# A ball slower than RUSH_SLOW for RUSH_AFTER seconds is charged on the scooter.
const RUSH_SLOW := 6.0
const RUSH_AFTER := 4.0
const RUSH_BRAKE := 30.0
const RUSH_WARN := 1.6
const RUSH_SPEED := 30.0
const RUSH_RAM := 8.0
const RUSH_BACK := 14.0
const RUSH_SEEK := 24.0
const RUSH_PAST := 6.0
const RUSH_REACH := 3.4
const RUSH_HALF_WIDTH := 2.5
# Over the scooter's deck by a ball. A ball whose middle is higher has jumped it, though its rider is drawn taller.
const RUSH_HIGH := 3.0
const RUSH_MIN_LANE := 14.0
const RUSH_END_R := 56.0
const RUSH_RETURN := 5.0

const CREST_PART := "admirals_crest"
const BREAK_SPILL := 80
const BREAK_PICKUPS := 16
const BREAK_RADIUS := 10.0


# How long he aims at the head of a warning. The big blow's extra second is all aim, and what is left after it is
# never shorter than after an ordinary one.
static func aim_of(warn: float, big := false) -> float:
	var longer := BigBlow.longer(big)
	return clampf(warn - longer - FAST_SEES, 0.0, AIM_SECONDS) + longer
