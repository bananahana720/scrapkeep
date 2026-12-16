extends RefCounted

# Shared per-frame time budget for concurrent background stage-prep and warm-up builders.
# Prevents ParkTerrain, ParkRows, GroundScatter, Contraptions, SpillwayScenery,
# NaturalEvents, Interact, and BakeWarm from stacking multiple slices onto one frame.
# State is stored on the active SceneTree (same pattern as StageReaper) so there is
# no cross-test static leakage.

const FRAME_BUDGET_USEC := 4500
const STATE_META := "_build_budget_state"


static func _state() -> Dictionary:
	var loop := Engine.get_main_loop()
	if loop == null:
		return {}
	if loop.has_meta(STATE_META):
		var existing: Variant = loop.get_meta(STATE_META)
		if existing is Dictionary:
			return existing
	var fresh := {
		"frame_id": -1,
		"spent_usec": 0,
		"priority_until_frame": -1,
		"frame_overruns": 0,
		"frame_max_usec": 0,
		"active_builders": 0,
	}
	loop.set_meta(STATE_META, fresh)
	return fresh


static func _reset() -> void:
	var loop := Engine.get_main_loop()
	if loop != null and loop.has_meta(STATE_META):
		loop.remove_meta(STATE_META)


static func reset_for_tests() -> void:
	_reset()


static func _sync_frame(st: Dictionary) -> int:
	var frame := Engine.get_process_frames()
	if st.is_empty():
		return frame
	if int(st["frame_id"]) != frame:
		st["frame_id"] = frame
		st["spent_usec"] = 0
		st["active_builders"] = 0
	return frame


static func mark_priority(hold_frames := 1) -> void:
	var st := _state()
	if st.is_empty():
		return
	var frame := _sync_frame(st)
	st["priority_until_frame"] = maxi(int(st["priority_until_frame"]), frame + hold_frames)


static func priority_active() -> bool:
	var st := _state()
	if st.is_empty():
		return false
	return _sync_frame(st) <= int(st["priority_until_frame"])


static func spent_usec() -> int:
	var st := _state()
	if st.is_empty():
		return 0
	_sync_frame(st)
	return int(st["spent_usec"])


static func has_room(budget_usec := FRAME_BUDGET_USEC) -> bool:
	var st := _state()
	if st.is_empty():
		return true
	_sync_frame(st)
	return int(st["spent_usec"]) < budget_usec


static func remaining_usec(cap_usec: int, budget_usec := FRAME_BUDGET_USEC) -> int:
	var st := _state()
	if st.is_empty():
		return cap_usec
	_sync_frame(st)
	return maxi(0, mini(cap_usec, budget_usec - int(st["spent_usec"])))


static func record(usec: int) -> void:
	var st := _state()
	if st.is_empty() or usec <= 0:
		return
	_sync_frame(st)
	var spent := int(st["spent_usec"]) + usec
	st["spent_usec"] = spent
	st["active_builders"] = int(st["active_builders"]) + 1
	st["frame_max_usec"] = maxi(int(st["frame_max_usec"]), spent)
	if spent > FRAME_BUDGET_USEC:
		st["frame_overruns"] = int(st["frame_overruns"]) + 1


static func stats() -> Dictionary:
	var st := _state()
	if st.is_empty():
		return {"spent_usec": 0, "frame_max_usec": 0, "frame_overruns": 0, "active_builders": 0}
	_sync_frame(st)
	return {
		"spent_usec": int(st["spent_usec"]),
		"frame_max_usec": int(st["frame_max_usec"]),
		"frame_overruns": int(st["frame_overruns"]),
		"active_builders": int(st["active_builders"]),
	}
