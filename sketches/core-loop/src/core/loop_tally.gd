extends RefCounted


static func reset(run) -> void:
	if run == null:
		return
	run.loop_tally = {}


static func note(run, loop_id: String) -> void:
	if run == null:
		return
	run.loop_tally[loop_id] = int(run.loop_tally.get(loop_id, 0)) + 1


static func counts(run) -> Dictionary:
	return run.loop_tally.duplicate() if run != null else {}
