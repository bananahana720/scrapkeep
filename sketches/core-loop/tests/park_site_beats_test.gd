extends SceneTree

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/event_director.gd")
const Beats := preload("res://src/world/events/site_beats.gd")
const Parks := preload("res://src/core/park_defs.gd")
const FAR := Vector3(3000, 1, 3000)
var t := T.new("park_site_beats_test")


class Map:
	var park: Dictionary


func _initialize() -> void:
	for stage in range(1, Parks.COUNT + 1):
		var path := "res://src/world/park/%s.json" % Parks.of(stage).map
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for row in park.event_rows:
			var map := Map.new()
			map.park = {"park_rows": park.park_rows, "event_rows": [row], "routes": park.routes}
			if row == park.event_rows[0]:
				_seeded(map, row)
			var reference := []
			for hz in [60, 90, 120]:
				var sample := _play(map, row, hz)
				if reference.is_empty():
					reference = sample
				t.eq("%s beat times at %d Hz" % [row.id, hz], sample, reference)
				_gate(map, row, hz)
	quit(t.verdict())


func _start(map: Map, row: Dictionary, hz: int, beats: Beats, seed_n := 7) -> Director:
	var director := Director.new(seed_n, {}, map, 14.0, func(_x, _z): return 0.0)
	beats.setup(director)
	if row.trigger.on == "activity":
		director.notify_activity(row.trigger.value)
	elif row.trigger.on == "warden_phase":
		director.notify_warden_phase(row.trigger.value)
	director.advance(0.0, FAR, Vector3.ZERO, {"clock_tier": 5, "bar_s": 1.0, "pilot_lines": []})
	t.eq("%s warns at %d Hz" % [row.id, hz], beats.get_child_count(), 1)
	return director


func _seeded(map: Map, row: Dictionary) -> void:
	var angles := []
	for seed_n in [7, 8, 7]:
		var beats := Beats.new()
		_start(map, row, 90, beats, seed_n)
		angles.append(beats.get_child(0).rotation.y)
		beats.release()
		beats.free()
	t.check(row.id + " spray direction varies and replays", angles[0] == angles[2] and angles[0] != angles[1])


func _play(map: Map, row: Dictionary, hz: int) -> Array:
	var beats := Beats.new()
	var director := _start(map, row, hz, beats)
	var state: Dictionary = director.park_states()[0]
	var spray: MultiMeshInstance3D = beats.get_child(0)
	var mat: StandardMaterial3D = spray.multimesh.mesh.surface_get_material(0)
	var sample := []
	var dt := 1.0 / hz
	var ticks := roundi(float(state.due_s) * hz)
	var ctx := {"bar_s": 1.0, "pilot_lines": []}
	for frame in ticks:
		if frame in [0, ticks / 2, ticks - hz / 10]:
			beats.refresh()
			sample.append(roundi(mat.emission_energy_multiplier * 1000))
		director.advance(dt, FAR, Vector3.ZERO, ctx)
	t.check(row.id + " swells before landing", sample[1] > sample[0] and sample[1] > sample[2], str(sample))
	if state.phase == Director.ANNOUNCED:
		director.advance(dt, FAR, Vector3.ZERO, ctx)
	t.check(row.id + " lands on the cue", state.phase == Director.LIVE and mat.emission_energy_multiplier * 1000 > sample[1])
	director.advance(1.5, FAR, Vector3.ZERO, ctx)
	beats.refresh()
	t.eq(row.id + " fragments and glow settle even on permanent changes", beats.get_child_count(), 0)
	if row.live_s > 0:
		director.advance(row.live_s - 1.5, FAR, Vector3.ZERO, ctx)
		t.check(row.id + " temporary event restores", state.phase in [Director.DONE, Director.COOLDOWN] and beats.get_child_count() == 0)
	beats.release()
	beats.free()
	return sample


func _gate(map: Map, row: Dictionary, hz: int) -> void:
	var beats := Beats.new()
	var director := _start(map, row, hz, beats)
	var dt := 1.0 / hz
	director.notify_warden_phase("broken")
	var facts := director.advance(dt, FAR, Vector3.ZERO)
	t.check(row.id + " unlock removes the warning", beats.get_child_count() == 0 and facts.any(func(f): return f.kind == "ended"))
	if row.trigger.on == "activity":
		director.finish_activity(row.trigger.value)
	director.advance(20.0, FAR, Vector3.ZERO)
	var state: Dictionary = director.park_states()[0]
	if row.trigger.on == "clock_tier":
		t.check(row.id + " restarts with full lead", state.phase == Director.ANNOUNCED and state.due_s >= director.stage_time + row.telegraph.lead_s - 0.000001)
	else:
		t.eq(row.id + " finished job or Warden stays silent", beats.get_child_count(), 0)
	beats.release()
	t.eq(row.id + " stage release clears everything", beats.get_child_count(), 0)
	beats.free()
