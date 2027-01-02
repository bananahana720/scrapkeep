extends RefCounted

const RunState := preload("res://src/core/run_state.gd")
const Build := preload("res://src/build/build.gd")


# A part leaves the ball as it does when another takes its place at a rack. False when the run does not hold it.
static func part(run: RunState, build: Build, id: String) -> bool:
	var held := run.remove_part(id)
	build.recompute()
	return held
