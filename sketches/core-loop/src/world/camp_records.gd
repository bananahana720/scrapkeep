extends RefCounted


const SKEE_STAT := "camp_skee_best"

var profile
var _mem := {}


func _init(profile_ref = null) -> void:
	profile = profile_ref


func _doc() -> Dictionary:
	if profile != null and profile.has_method("camp"):
		return profile.camp()
	return _mem.duplicate(true)


func _store(doc: Dictionary) -> void:
	if profile != null and profile.has_method("set_camp"):
		profile.set_camp(doc)
		if profile.can_save and not profile.save():
			push_warning("camp: record not saved: %s" % profile.last_error)
	else:
		_mem = doc.duplicate(true)


func skee_best() -> int:
	var best := int(_doc().get("skee_best", 0))
	if profile != null and profile.has_method("stat"):
		best = maxi(best, int(profile.stat(SKEE_STAT)))
	return best


func submit_skee(score: int) -> bool:
	if score <= skee_best():
		return false
	var doc := _doc()
	doc["skee_best"] = score
	if profile != null and not profile.has_method("set_camp") and profile.has_method("set_stat"):
		profile.set_stat(SKEE_STAT, float(score))
		if profile.can_save and not profile.save():
			push_warning("camp: record not saved: %s" % profile.last_error)
	else:
		_store(doc)
	return true
