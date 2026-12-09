extends RefCounted

const ROWS := {
	"boss_defeated": {"clip": "big_cheer", "priority": 80, "cooldown": 4.0, "blend": 0.08},
	"stage_cleared": {"clip": "big_cheer", "priority": 80, "cooldown": 4.0, "blend": 0.08},
	"player_hit": {"clip": "wince", "priority": 60, "cooldown": 0.8},
	"harpoon_bit": {"clip": "brace", "priority": 35, "cooldown": 1.5},
	"harpoon_smashed": {"clip": "heave", "priority": 50, "cooldown": 1.0},
	"player_died": {"clip": "slump", "priority": 100, "cooldown": 2.0},
	"near_miss": {"clip": "phew", "priority": 20, "cooldown": 4.0, "blend": 0.08},
	"part_gained": {"clip": "big_cheer", "priority": 30, "cooldown": 12.0, "blend": 0.08},
	"hold_broken": {"clip": "phew", "priority": 20, "cooldown": 4.0, "blend": 0.08},
	"missed_drop": {"clip": "wince", "priority": 40, "cooldown": 3.0},
	"evolution_fired": {"clip": "big_cheer", "priority": 80, "cooldown": 4.0, "blend": 0.08},
	"drop_landed": {"clip": "drop_land", "priority": 30, "cooldown": 1.5, "queue": 1.0},
	"slammed": {"clip": "smash", "priority": 36, "cooldown": 1.0},
	"ultimate_ready": {"clip": "ult_ready", "priority": 28, "cooldown": 10.0, "blend": 0.08, "queue": 1.0},
	"ultimate_started": {"clip": "ult_windup", "priority": 70, "cooldown": 0.0},
	"ultimate_peak": {"clip": "ult_strike", "priority": 68, "cooldown": 0.0, "blend": 0.05},
	"ultimate_landed": {"clip": "ult_recover", "priority": 69, "cooldown": 0.0},
	"ultimate_cancelled": {"clip": "ult_recover", "priority": 72, "cooldown": 0.0},
	"slot_cast": {"clip": "cast_special", "priority": 30, "cooldown": 1.0, "arg": [0, "special"]},
	"line_skill_fired": {"clip": "cast_line", "priority": 32, "cooldown": 1.0},
	"heft_class_changed": {"clip": "class_up", "priority": 50, "cooldown": 4.0, "blend": 0.08},
}

const BASES := {
	"idle": {"clip": "idle_loop", "priority": -1},
	"flight": {"clip": "ult_ride_loop", "priority": 64},
}
const BASE_BLEND := 0.1


static func seat_idle(animator: AnimationPlayer, pilot: Node) -> String:
	if animator == null or pilot == null:
		return ""
	var idle: String = BASES.idle.clip
	if animator.has_animation(idle):
		if animator.current_animation != idle or not animator.is_playing():
			animator.play(idle, BASE_BLEND if animator.is_playing() else 0.0)
			animator.advance(0.0)
		return idle
	animator.stop()
	for skeleton in pilot.find_children("*", "Skeleton3D", true, false):
		skeleton.reset_bone_poses()
	return ""
const RIDE_PHASES := ["windup", "flight"]
const ENDS_ON_RIDE := ["ult_windup", "ult_strike", "ult_ride_loop"]
const RECOVER := {"clip": "ult_recover", "priority": 69}
const UNLOCK := "unlock"


static func clip_for(row: Dictionary, pilot_class: String) -> String:
	return row.get("class_clips", {}).get(pilot_class, row.clip)


static func signal_of(row_id: String) -> String:
	return String(ROWS.get(row_id, {}).get("signal", row_id))


static func rows_for(event: String) -> Array:
	var ids: Array = []
	for row_id in ROWS:
		if signal_of(row_id) == event:
			ids.append(row_id)
	return ids


const REACTION_IMPULSES := {
	"shot_fired": {"recoil": 2.9, "bounce": -0.38, "lean": -0.48, "secondary": -2.0},
	"enemy_killed": {"recoil": -0.52, "bounce": 1.15, "lean": -0.30, "secondary": 1.35},
	"strike_deflected": {"recoil": 1.65, "bounce": -0.65, "lean": 0.78, "secondary": -1.1},
	"player_hit": {"recoil": 3.8, "bounce": -1.65, "lean": -1.4, "secondary": -2.75},
	"wince": {"recoil": 3.4, "bounce": -1.4, "lean": -1.15, "secondary": -2.3},
	"harpoon_bit": {"recoil": 2.1, "bounce": -0.72, "lean": 1.65, "secondary": 1.9},
	"brace": {"recoil": 1.85, "bounce": -0.70, "lean": 1.50, "secondary": 1.75},
	"harpoon_smashed": {"recoil": 3.2, "bounce": -1.9, "lean": 2.1, "secondary": 2.55},
	"heave": {"recoil": 2.9, "bounce": -1.45, "lean": 1.85, "secondary": 2.2},
	"drop_landed": {"recoil": 0.95, "bounce": -3.1, "lean": 1.75, "secondary": 2.45},
	"drop_land": {"recoil": 0.95, "bounce": -2.85, "lean": 1.65, "secondary": 2.35},
	"slammed": {"recoil": 2.35, "bounce": -3.3, "lean": 2.15, "secondary": 2.9},
	"smash": {"recoil": 2.1, "bounce": -2.95, "lean": 1.9, "secondary": 2.55},
	"slot_cast": {"recoil": 2.75, "bounce": 0.48, "lean": -0.95, "secondary": -1.9},
	"line_skill_fired": {"recoil": 2.3, "bounce": 0.28, "lean": 1.1, "secondary": -1.45},
	"boss_defeated": {"recoil": -0.95, "bounce": 2.55, "lean": -0.72, "secondary": 2.75},
	"big_cheer": {"recoil": -0.95, "bounce": 2.35, "lean": -0.72, "secondary": 2.55},
	"player_died": {"recoil": 1.15, "bounce": -2.1, "lean": 2.45, "secondary": 1.45},
}


static func impulse_for(event_or_clip: String) -> Dictionary:
	return REACTION_IMPULSES.get(event_or_clip, {})


static func arg_matches(row: Dictionary, args: Array) -> bool:
	if not row.has("arg"):
		return true
	var index := int(row.arg[0])
	return args.size() > index and args[index] == row.arg[1]
