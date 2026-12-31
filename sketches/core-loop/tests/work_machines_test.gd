extends "res://tools/support/work_machines_model.gd"

const GameEvents := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")

# Looping workers (work_machines.gd, BACKLOG W1-93). The placement: every footing stands at least
# LINE_CLEAR_M off every pilot line and the boom's tip never swings within TIP_CLEAR_M of one, so no
# fight lands under a machine and no line gains a wall; nothing stands inside a built park row. The
# cycle: periodic, inside its sweep and drop, and smooth at 60 Hz. The view: the real GLB builds
# with its named nodes, its footings are one world-layer body that watches nothing, the slew and the
# hoist move, and the module publishes no event and deals no damage.

# A machine is there to be seen from the ride: of the line within SIGHT_M of it, at least SIGHT_SHARE
# has a clear sight line over the baked ground from chase height to the machine's middle.
# A row this tall (masts, stacks, piers) hides a machine behind it, so none stands within TALL_CLEAR_M.
# Some stretch of line within this sees the machine whole, so it reads at a size, not as a speck (the PC
# film: a sluice or conveyor seen only from 90 m is a speck; a 26 m derrick still reads there).
# Scatter props this tall or taller block a sightline and may not stand inside a machine's footprint.
# The baked ground under a machine's footings may differ by this much at most: it is seated on the
# lowest, so the highest footing is buried by the difference and none floats.
const SOURCE := "res://src/presentation/work_machines.gd"
const BANNED := ["emit_signal", ".emit(", "damage", "add_to_group", "GameEvents", "collision_mask = 1"]

var _t := T.new("work_machines_test")


class FakeStage:
	extends RefCounted
	var map := "park_dam"


class FakeStages:
	extends RefCounted
	var stage := FakeStage.new()
	func of(_stage: int) -> FakeStage:
		return stage


class FakeTerrain:
	extends RefCounted
	var stage := 1
	func is_ready(_stage: int) -> bool:
		return true
	func ground_callable(_stage: int) -> Callable:
		return func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, 3.0 + 0.01 * x + lift, z)


class FakeCtx:
	extends RefCounted
	var events: Node
	var stages := FakeStages.new()
	var terrain := FakeTerrain.new()


func _initialize() -> void:
	_main()


func _main() -> void:
	await process_frame
	if not _t.check("work_machines.gd compiles", (WorkMachines as GDScript).can_instantiate()):
		quit(_t.verdict())
		return
	_placement("park_dam")
	_placement("park_flume")
	_placement("park_pit")
	_coat()
	_cycle()
	await _view()
	_source()
	quit(_t.verdict())


# The pilot lines as event_director.gd _park_read_lines resolves them.
func _placement(map_id: String) -> void:
	var map := ParkMap.new("res://src/world/park/%s.json" % map_id)
	var park: Dictionary = map.park
	var lines := _lines(park)
	_t.check("%s has pilot lines" % map_id, lines.size() >= 4, str(lines.size()))
	var heights := ParkTerrain._read_zstd(ParkTerrain.bake_dir(map_id) + "/ground.bin", ParkTerrain.SIDE * ParkTerrain.SIDE * 4).to_float32_array()
	_scatter = _scatter_of(map_id, map, heights)
	var rows := WorkMachines.rows_for(map_id)
	_t.check("%s stands two or three machines (%d)" % [map_id, rows.size()], rows.size() >= 2 and rows.size() <= 3)
	for row in rows:
		var j := _judge(row, park, lines, heights)
		_t.check("%s %s: ground under the footings spans %.2f m" % [map_id, row.id, j.spread], j.spread <= FOOT_SPREAD_M)
		_t.check("%s %s: footings %.1f m off every line" % [map_id, row.id, j.foot_gap], j.foot_gap >= LINE_CLEAR_M)
		if j.has("tip_gap"):
			_t.check("%s %s: the tip swings %.1f m off every line at worst" % [map_id, row.id, j.tip_gap], j.tip_gap >= TIP_CLEAR_M)
		_t.check("%s %s: %.0f m from the nearest enemy home's site" % [map_id, row.id, j.home_gap], j.home_gap >= HOME_CLEAR_M)
		_t.check("%s %s: outside the Warden's ring (%.0f m, ring %.0f m)" % [map_id, row.id, j.beacon_gap, j.ring], j.beacon_gap >= j.ring)
		_t.check("%s %s: seen from %d%% of the line within %d m (%d samples)" % [map_id, row.id, int(j.seen * 100.0), int(SIGHT_M), j.samples], j.samples > 0 and j.seen >= SIGHT_SHARE)
		_t.check("%s %s: some line within %d m sees it whole (nearest %.0f m)" % [map_id, row.id, int(NEAR_SEEN_M[row.kind]), j.near_seen], j.near_seen <= NEAR_SEEN_M[row.kind])
		_t.check("%s %s: no scatter prop stands inside it" % [map_id, row.id], j.props_inside.is_empty(), str(j.props_inside))
		_t.check("%s %s: clear of every built row" % [map_id, row.id], j.rows.is_empty(), str(j.rows))
		_t.check("%s %s: no tall row within %d m to hide it" % [map_id, row.id, int(TALL_CLEAR_M)], j.tall.is_empty(), str(j.tall))


# Teal is the player's: a painted row carries none of the petrol coat, and an unpainted one keeps its own.
func _coat() -> void:
	var derrick: PackedScene = load(String(WorkMachines.KINDS.derrick.model))
	for paint: String in ["", "75654f"]:
		var machine: Node3D = derrick.instantiate()
		WorkMachines.dress(machine, paint)
		var petrol := 0
		for view: MeshInstance3D in machine.find_children("*", "MeshInstance3D", true, false):
			var colors: PackedColorArray = view.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			for c in colors:
				petrol += int(minf(c.g, c.b) > c.r * 1.5)
		var own := paint == ""
		var _ok := _t.check("a derrick with the coat \"%s\" has %s petrol on it" % [paint, "its own" if own else "no"], (petrol > 0) == own, str(petrol))
		machine.free()


const STEP_MAX := {"slew_deg": 2.0, "drop_m": 0.25, "lift_m": 0.1, "run_m": 0.1}


func _cycle() -> void:
	for kind in WorkMachines.KINDS:
		var cycle := WorkMachines.cycle_s(kind)
		var a := WorkMachines.pose(kind, 0.0)
		var b := WorkMachines.pose(kind, cycle)
		var closes := true
		var wrap := float(WorkMachines.KINDS[kind].get("belt", {}).get("spacing_m", 0.0))
		for channel in a:
			var va := float(a[channel])
			var vb := float(b[channel])
			if channel == "run_m":
				va = fposmod(va, wrap)
				vb = fposmod(vb, wrap)
				closes = closes and (is_equal_approx(va, vb) or is_equal_approx(absf(va - vb), wrap))
			else:
				closes = closes and is_equal_approx(va, vb)
		_t.check("%s cycle closes (%.0f s)" % [kind, cycle], closes)
		var bounded := true
		var smooth := true
		var seen := {}
		var prev := a
		for i in range(1, int(cycle * 60.0) + 1):
			var p := WorkMachines.pose(kind, i / 60.0)
			for channel in p:
				var span := _span(kind, channel)
				var v := float(p[channel])
				bounded = bounded and v >= span.x - 1e-4 and v <= span.y + 1e-4
				var dv := absf(v - float(prev[channel]))
				if channel == "run_m":
					dv = minf(dv, absf(dv - _span(kind, channel).y))
				smooth = smooth and dv <= STEP_MAX.get(channel, 0.0)
				var got: Vector2 = seen.get(channel, Vector2(INF, -INF))
				seen[channel] = Vector2(minf(got.x, v), maxf(got.y, v))
			prev = p
		_t.check("%s stays inside its targets" % kind, bounded)
		_t.check("%s never snaps between frames" % kind, smooth)
		var full := true
		for channel in seen:
			full = full and seen[channel].is_equal_approx(_span(kind, channel))
		_t.check("%s works every channel's whole range" % kind, full, str(seen))


func _view() -> void:
	var events := GameEvents.new()
	root.add_child(events)
	var ctx := FakeCtx.new()
	ctx.events = events
	var view := WorkMachines.new()
	root.add_child(view)
	view.setup(ctx)
	var rows := WorkMachines.rows_for("park_dam")
	_t.eq("one machine built per park_dam row", view.machines.size(), rows.size())
	if view.machines.is_empty():
		return
	var m: Dictionary = view.machines[0]
	_t.check("the derrick GLB carries Slew, Hook, Fall and Load", m.kind == "derrick" and m.nodes.has_all(["Slew", "Hook", "Fall", "Load"]))
	var bodies := view.find_children("*", "CollisionObject3D", true, false)
	var one_world_body := bodies.size() == rows.size()
	for body: CollisionObject3D in bodies:
		one_world_body = one_world_body and body is StaticBody3D and body.collision_layer == 1 and body.collision_mask == 0
		one_world_body = one_world_body and not m.nodes.Slew.is_ancestor_of(body)
	_t.check("each machine has one static world-layer body that watches nothing, off the moving parts", one_world_body, str(bodies.size()))
	var primitive := false
	for mesh_view: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
		primitive = primitive or mesh_view.mesh is PrimitiveMesh
	_t.check("no plain Godot shape is drawn", not primitive)
	var foot: Vector3 = ctx.terrain.ground_callable(1).call(rows[0].at.x, rows[0].at.y, 0.0)
	var seat: float = m.root.global_position.y + float(WorkMachines.KINDS.derrick.sunk_m)
	_t.check("seated at or under the ground at its pivot", seat <= foot.y + 1e-4 and seat > foot.y - 1.0)
	_low_solids(view, ctx.terrain.ground_callable(1))
	var slews := []
	var drops := []
	var sway := 0.0
	for i in 600:
		view._process(1.0 / 30.0)
		slews.append(m.nodes.Slew.rotation.y)
		drops.append(m.nodes.Load.position.y)
		sway = maxf(sway, absf(m.nodes.Hook.rotation.z))
	_t.check("the boom slews over 20 s", slews.max() - slews.min() > 1.0, str(slews.max() - slews.min()))
	_t.check("the bucket rises and falls", drops.max() - drops.min() > 4.0, str(drops.max() - drops.min()))
	_t.check("the hook sways on its rope, never against its stop (%.3f rad)" % sway, sway > 0.005 and sway < WorkMachines.SWAY_MAX * 0.8)
	# A derrick that starts mid-slew (a phase offset, a stage entry) takes no kick from the boom's rate.
	m.t = 9.5
	m.sway = 0.0
	m.sway_v = 0.0
	m.last_slew = NAN
	m.last_rate = NAN
	var start_sway := 0.0
	for i in 15:
		view._process(1.0 / 30.0)
		start_sway = maxf(start_sway, absf(m.nodes.Hook.rotation.z))
	_t.check("a derrick started mid-slew swings gently (%.3f rad in 0.5 s)" % start_sway, start_sway < 0.03)
	for sluice in view.machines.filter(func(x): return x.kind == "sluice"):
		var lifts := []
		var turns := []
		for i in 900:
			view._process(1.0 / 30.0)
			lifts.append(sluice.nodes.Gate.position.y)
			turns.append(sluice.nodes.Wheel.rotation.x)
		_t.check("%s: the leaf lifts and drops (%.1f m)" % [sluice.row.id, lifts.max() - lifts.min()], lifts.max() - lifts.min() > 3.5 and lifts.min() >= -1e-4)
		_t.check("%s: the handwheel turns with it" % sluice.row.id, turns.max() - turns.min() > 6.0)
	for conveyor in view.machines.filter(func(x): return x.kind == "conveyor"):
		var belt: Dictionary = WorkMachines.KINDS.conveyor.belt
		var count: int = conveyor.nodes.BeltFull.multimesh.instance_count
		_t.check("%s: %d buckets each way, one MultiMesh a run" % [conveyor.row.id, count], count >= 10 and conveyor.nodes.BeltEmpty.multimesh.instance_count == count)
		_t.check("%s: the template buckets are hidden" % conveyor.row.id, not conveyor.root.find_child("CupFull", true, false).visible)
	var belt: Dictionary = WorkMachines.KINDS.conveyor.belt
	var on_run := true
	var a := WorkMachines.buckets("conveyor", 0.0)
	var b := WorkMachines.buckets("conveyor", 0.5)
	var c := WorkMachines.buckets("conveyor", float(belt.spacing_m))
	for i in a.full.size():
		for t: Transform3D in [a.full[i], a.empty[i]]:
			on_run = on_run and t.origin.distance_to(Geometry3D.get_closest_point_to_segment(t.origin, belt.from, belt.to)) < 1.6
	_t.check("every bucket rides within 1.6 m of the belt", on_run)
	_t.check("half a metre of belt moves each bucket half a metre", is_equal_approx(a.full[0].origin.distance_to(b.full[0].origin), 0.5))
	var same := true
	for i in a.full.size():
		var found := false
		for j in c.full.size():
			found = found or a.full[i].origin.is_equal_approx(c.full[j].origin)
		same = same and found
	_t.check("a whole spacing of belt puts every bucket where another was", same)
	ctx.stages.stage.map = "park_flume"
	events.stage_entered.emit(2, false)
	_t.eq("a new park rebuilds its own machines", view.machines.size(), WorkMachines.rows_for("park_flume").size())
	events.stage_content_cleared.emit("clear")
	_t.eq("a cleared stage holds no machine", view.machines.size(), 0)
	await process_frame
	view.free()
	events.free()


func _source() -> void:
	var code := ""
	for line in FileAccess.get_file_as_string(SOURCE).split("\n"):
		code += line.split("#")[0] + "\n"
	for word in BANNED:
		_t.check("work_machines.gd has no %s" % word, not code.contains(word))


# A solid lower than a ball stops it dead: its top lies in the ground, or it stands higher than a ball does.
func _low_solids(view: Node3D, ground: Callable) -> void:
	for m: Dictionary in view.machines:
		if m.kind != "derrick":
			continue
		for box: Dictionary in WorkMachines.KINDS[m.kind].solid:
			var top: Vector3 = m.root.global_transform * (box.at + Vector3.UP * box.size.y * 0.5)
			var over: float = top.y - ground.call(top.x, top.z, 0.0).y
			_t.check("%s: a footing's top %.2f m over the ground lies flush or is a wall" % [m.row.id, over], over <= 0.1 or over >= 2.0)
