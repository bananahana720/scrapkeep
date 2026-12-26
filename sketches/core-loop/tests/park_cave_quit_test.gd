# smoke: solo timeout=300s fixed-fps=90
extends "res://tests/park_cave_sides_test.gd"

# While a cave-in warns, a worker reads what lies on its lid. A game that quits just then, or lets go of the park, ends in
# order: its exit code is 0. A test cannot read its own exit code, so each way to end is a game of its own, asked from
# here. A lid taken out of the park while it is read for still finds everything when it goes down later.
# `-- --end=quits` runs one of them.
# PLANT --plant-reader -> [ends in order]: nobody waits for the worker

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Reaper := preload("res://src/core/stage_reaper.gd")

const ENDS := ["quits", "quits later", "park freed", "park changed", "comes back"]
const CHILD_S := 90.0
const READS := "READS"


func _run() -> void:
	t = T.new("park_cave_quit_test")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--end="):
			await _end(arg.trim_prefix("--end="))
			return
	var jobs := ENDS.map(func(end: String) -> Dictionary:
		return {"script": "res://tests/park_cave_quit_test.gd", "args": ["--end=" + end] + Array(OS.get_cmdline_user_args())})
	var results := ChildRuns.run(jobs, CHILD_S, 3)
	for k in ENDS.size():
		var result: Dictionary = results[k]
		var said := ChildRuns.summary(result)
		for line: String in said.checks + said.errors:
			print(line)
		t.check("%s: the worker still had to be waited for" % ENDS[k], READS in result.log)
		t.check("%s: the game ends in order" % ENDS[k], result.code == 0 and not result.timed_out and said.errors.is_empty(), "exit code %d" % result.code)
	quit(t.verdict())


func _end(end: String) -> void:
	_build_park()
	await process_frame
	EventGround.ready_roof(roof)
	if T.plant_active("--plant-reader"):
		for link: Dictionary in roof.body.tree_exiting.get_connections():
			roof.body.tree_exiting.disconnect(link.callable)
	if roof.has("search"):
		print(READS)
	match end:
		"quits later":
			await process_frame
			await process_frame
		"park freed":
			w.free()
		"park changed":
			Reaper.take(w, [w.terrain.geometry_root(1)])
			await process_frame
		"comes back":
			var park: Node = roof.body.get_parent()
			park.remove_child(roof.body)
			t.check("nothing reads for a lid that is out of the park", not roof.has("search"))
			park.add_child(roof.body)
			EventGround.lower_roof(roof, DEPTH_M)
			t.check("what lies on it is found when it goes down", roof.has("loose"))
			quit(t.verdict())
			return
	quit()
