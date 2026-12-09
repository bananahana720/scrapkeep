extends RefCounted

const EventKinds := preload("res://src/core/event_kinds.gd")
const Augments := preload("res://src/movement/augments.gd")

const STYLES := {
	Augments.AIM_NONE: {"row": "searching", "shape": "cross", "word": ""},
	Augments.AIM_REACH: {"row": "locked", "shape": "ring", "word": "in reach"},
	Augments.AIM_ASSIST: {"row": "locked", "shape": "diamond", "word": "magnet assist"},
	Augments.AIM_BODY: {"row": "locked", "shape": "brackets", "word": ""},
}
const FAR_STYLE := {"shape": "hollow_ring", "word": "out of range"}


static func of(aim: Dictionary, far := false, chain_grace := 0.0) -> Dictionary:
	var state: int = aim.get("state", Augments.AIM_NONE)
	var grip := String(aim.get("grip", ""))
	var warden_guarded := bool(aim.get("warden_guarded", false))
	var target_body = aim.get("body")
	if not warden_guarded and target_body != null and is_instance_valid(target_body) and String(target_body.get("kind")) == "warden":
		if target_body.has_method("staggered"):
			warden_guarded = not bool(target_body.staggered())
	var carrier := ""
	if warden_guarded:
		carrier = "ward_x"
	elif grip == "pole":
		carrier = "pole_ring"
	elif grip == "flail":
		carrier = "flail_hook"
	elif grip == "reel" or state == Augments.AIM_BODY:
		carrier = "reel_chevrons"
	elif state == Augments.AIM_REACH or state == Augments.AIM_ASSIST:
		carrier = "swing_arc"
	if far and state == Augments.AIM_NONE:
		var style := FAR_STYLE.duplicate()
		style["color"] = EventKinds.role_color("slate")
		style["carrier_shape"] = ""
		style["grip"] = ""
		style["warden_guarded"] = false
		style["chain_grace"] = chain_grace
		return style
	var style: Dictionary = STYLES[state].duplicate()
	style["color"] = EventKinds.line_color(style["row"])
	style["carrier_shape"] = carrier
	style["grip"] = grip
	style["warden_guarded"] = warden_guarded
	style["chain_grace"] = chain_grace
	return style
