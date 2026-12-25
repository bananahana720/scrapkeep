# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# While the lamps count, the gate that opens next is the mark of the whole yard: its own lamps, the river pressed through
# its gaps, a stream in the lane before it and the way's sign on it. The drum before it goes dim and the gun's sign on it is
# quiet until the fight is over. No picture card explains the ride. The slope behind the gates has its lamps out and no sign asks for a hook there until the
# Warden has fallen, the yard was left or the run is lost. A hook thrown at the drum keeps its sign, whatever stands behind.
# Plants, each must turn this red: --plant-dark-gate, --plant-no-leak, --plant-dry-lane, --plant-bright-drum, --plant-mark-at-foot,
# --plant-gun-sign, --plant-gun-blinks, --plant-gun-mute, --plant-card, --plant-lit-ramp, --plant-hook-sign, --plant-no-throw-sign,
# --plant-stays-dark, --plant-old-front, --plant-widens, --plant-one-pace,
# --plant-one-border, --plant-low-spray, --plant-no-edges.
const Game := preload("res://src/game.gd")
const Count := preload("res://src/combat/dam_count.gd")
const GateWater := preload("res://src/presentation/gate_water.gd")
const Winch := preload("res://src/presentation/dam_winch.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
# A leaf reaches this far to each side and this high.
const LEAF_HALF := 9.0
const LEAF_HIGH := 21.0

var t := T.new("dam_gate_signs_test")
var game
var w
var d
var view
var hz := 90
var home := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	for rate in [60, 90, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		await _fight()
		await _gun_sign()
		await _one_count(1, 0)
		# The yard has had its wave, and the next stream starts on ground that has run dry again.
		await _one_count(1, 0)
		await _one_count(2, 1)
		await _one_count(2, -1)
		await _all_gates()
		await _ramp()
		await _left()
	game.free()
	quit(t.verdict())


func _fight() -> void:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	w = game.flow.warden
	d = w.mount_driver
	home = w.home
	view = w.get_node_or_null("GateWinch")
	if view == null:
		view = Winch.new()
		w.add_child(view)
		d.bind_winch(view)
		view.build(w)
	_to_yard()
	game.ctx.spawner.strike(w, "bolt", 1.0)
	d.count.time = -1.5
	await physics_frame


func _to_yard() -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(w.home.x + 14.0, w.home.z - 78.0, 1.05), Vector3.ZERO)
	game.camera.snap(Vector3.BACK, 0.0)


# In line with the gate, where a run-up begins. The player has not fired yet, so the gun has its sign on the drum, but
# not from the first lamp of the fight until its end. No picture card comes.
func _gun_sign() -> void:
	var foot: Vector3 = d.foot(w)
	var stand: Vector3 = game.ctx.terrain.drop_point(foot.x, foot.z - 24.0, 1.05)
	game.player.reset_to(stand, Vector3.ZERO)
	game.camera.snap(Vector3.BACK, 0.0)
	var card := false
	var stays := func() -> void:
		game.player.reset_to(stand, Vector3.ZERO)
		await physics_frame
		await process_frame
	var hp: float = w.hp
	d.count.time = -1.0
	for i in hz / 2:
		await stays.call()
	t.check("%d Hz: before the first count the gun has its sign" % hz, _signs_gun())
	# The fight's clock whenever the sign comes or goes: a count, its wave, the dark after it and the next count.
	var turns := []
	var stood := true
	var turned: int = d.count.turns
	while d.count.turns == turned or d.count.time < 1.0:
		await stays.call()
		card = card or game.hud.way_picture.shown()
		if _signs_gun() != stood:
			stood = not stood
			turns.append(d.count.time)
	t.check("%d Hz: it goes with the first lamp and stays away in the fight" % hz, turns.size() == 1 and absf(turns[0]) < 0.1, str(turns))
	await _over_the_border()
	w.hp = 0.0
	for i in hz:
		await stays.call()
	t.check("%d Hz: after the fight it is there again for who has not fired" % hz, _signs_gun() and not T.plant_active("--plant-gun-mute"))
	w.hp = hp
	t.check("%d Hz: no picture card comes" % hz, not card and not T.plant_active("--plant-card"))


# The player rolls out of the fight and back in, and dawdles at each border on the way. The distance is the one to the
# Warden's home, which hangs high over the yard.
func _over_the_border() -> void:
	var quiet := []
	var off := 0.0
	for far: float in [100.0, 108.0, 112.0, 108.0, 112.0, 118.0, 124.0, 118.0, 124.0, 112.0, 108.0, 112.0, 100.0]:
		var at: Vector3 = game.ctx.terrain.drop_point(home.x, home.z - far, 1.05)
		at = game.ctx.terrain.drop_point(home.x, home.z - sqrt(far * far - (home.y - at.y) * (home.y - at.y)), 1.05)
		for i in hz / 2:
			game.player.reset_to(at, Vector3.ZERO)
			await physics_frame
		off = maxf(off, absf(game.player.shown_position().distance_to(home) - far))
		var is_quiet: bool = game.player.shown_position().distance_to(home) < 110.0 if T.plant_active("--plant-one-border") else w.hushes_shoot_sign()
		if quiet.is_empty() or quiet.back() != is_quiet:
			quiet.append(is_quiet)
	t.check("%d Hz: the ball stood on the right side of each border" % hz, off < 1.0, "%.2f m off" % off)
	t.eq("%d Hz: out of the fight and back the gun's sign is let in once and hushed once" % hz, quiet, [true, false, true])


func _signs_gun() -> bool:
	if T.plant_active("--plant-gun-sign"):
		return true
	if T.plant_active("--plant-gun-blinks"):
		return w.hp <= 0.0 or not d.count.counting()
	return game.hud.key_glyphs.shown.any(func(sign: Dictionary) -> bool: return sign["verb"] == "fire")


func _energy(paint: ShaderMaterial) -> float:
	var out = paint.get_shader_parameter("energy")
	return out if out != null else 0.0


func _lit_gates() -> Array:
	if T.plant_active("--plant-dark-gate"):
		return []
	return range(3).filter(func(i: int) -> bool:
		var posts: MultiMeshInstance3D = view.find_child("PostLamps_%d" % (i + 1), true, false)
		return _energy(posts.multimesh.mesh.surface_get_material(1)) > 0.0)


# The gates the river comes through, by how hard it does.
func _pressed() -> Dictionary:
	var out := {}
	if T.plant_active("--plant-no-leak"):
		return out
	var leaks: Array = view.find_children("Leaks*", "MeshInstance3D", true, false)
	for i in leaks.size():
		if leaks[i].visible:
			out[i] = float(leaks[i].material_override.get_shader_parameter("flow"))
	return out


func _drum_light() -> float:
	return 1.0 if T.plant_active("--plant-bright-drum") else _energy(view.find_child("Headlamp_1", true, false).material_override)


# How far before the foot of the wave the stream has come, the middle of its lane and half its width.
func _lane() -> Vector3:
	var pool: MeshInstance3D = view.find_child("YardWater", true, false)
	var water: ShaderMaterial = pool.material_override
	if not pool.visible or T.plant_active("--plant-dry-lane"):
		return Vector3(-INF, INF, 0.0)
	var foot: Vector3 = d.foot(w) - w.home
	var out: float = 26.0 - foot.z
	if d.count.phase == 1:
		var lane: Vector4 = water.get_shader_parameter("lane")
		var come: float = water.get_shader_parameter("front")
		if T.plant_active("--plant-old-front"):
			come = maxf(come, out + GateWater.YARD_M)
		return Vector3(come - out if float(water.get_shader_parameter("tail")) <= 0.0 else -INF, lane.x, lane.y)
	var stream: Vector4 = water.get_shader_parameter("stream")
	return Vector3(stream.z - out if stream.w > 0.1 else -INF, stream.x, stream.y)


# Half the width of the stream, and how much that grows with every metre.
func _width(phase: int) -> Array:
	var half := snappedf(_lane().z, 0.001)
	if T.plant_active("--plant-widens"):
		half += 2.5 * floorf(d.count.time)
	var lane: Vector4 = view.find_child("YardWater", true, false).material_override.get_shader_parameter("lane")
	return [half, snappedf(lane.z, 0.001) if phase == 1 else 0.0]


# Metres the stream has run beyond the river's own pace.
func _hurried() -> float:
	var far = view.find_child("YardWater", true, false).material_override.get_shader_parameter("hurried_m")
	return 0.0 if far == null or T.plant_active("--plant-one-pace") else float(far)


# How high the spray beside this gate is drawn, and how many other gates have any.
func _thrown(gate: int) -> Array:
	var high := 0.0
	var others := 0
	var all: Array = view.find_children("Spray*", "MeshInstance3D", true, false)
	for i in all.size():
		if all[i].is_visible_in_tree() and i == gate:
			high = (all[i].global_transform * all[i].get_aabb()).size.y * (0.5 if T.plant_active("--plant-low-spray") else 1.0)
		elif all[i].is_visible_in_tree():
			others += 1
	return [snappedf(high, 0.1), others]


func _white() -> float:
	return (view.find_child("YardWater", true, false).material_override.get_shader_parameter("stream") as Vector4).w


func _one_count(phase: int, lane: int) -> void:
	_to_yard()
	d.count = Count.new()
	d.count.phase = phase
	d.count.lane = lane
	d.count.from_x = lane * Count.PITCH
	d.count.time = -2.0
	var at := "%d Hz, part %d, gate %d" % [hz, phase, lane + 2]
	for i in hz * 7 / 4:
		await physics_frame
	if phase == 1:
		t.check(at + ": before the count no stream runs", _lane().x < -GateWater.STREAM_M, str(_lane()))
	t.eq(at + ": before the count no gate is lit", _lit_gates(), [])
	t.eq(at + ": and none leaks", _pressed(), {})
	var bright := _drum_light()
	while d.count.time < 0.8:
		await physics_frame
	var early := _pressed()
	t.eq(at + ": the count lights the gate that opens next and no other", _lit_gates(), [lane + 1])
	t.eq(at + ": the river comes through that one only", early.keys(), [lane + 1])
	t.check(at + ": the drum's lamps are down, and still a landmark", _drum_light() > bright * 0.25 and _drum_light() < bright * 0.4, "%.2f of %.2f" % [_drum_light(), bright])
	_check_mark(at)
	var beats := []
	var widths := {}
	var thrown := []
	for beat: float in [0.85, 1.6, Count.COUNT - 0.2]:
		while d.count.time < beat:
			await physics_frame
			widths[_width(phase)] = true
		var ran := _hurried()
		var clock: float = d.count.time
		for i in 6:
			await physics_frame
		beats.append([_lane().x, _white(), (_hurried() - ran) / (d.count.time - clock)])
		thrown.append(_thrown(lane + 1))
	t.check(at + ": from the first lamp on it reaches all the way, and no further", beats.all(func(beat: Array) -> bool: return absf(beat[0] - GateWater.STREAM_M) < 0.01), str(beats))
	t.check(at + ": beside the gate that opens next, and no other, spray stands higher with every lamp", thrown.all(func(high: Array) -> bool:
		return high[1] == 0) and thrown[0][0] > 2.0 and thrown[1][0] > thrown[0][0] + 2.0 and thrown[2][0] > thrown[1][0] + 2.0, str(thrown))
	t.check(at + ": with every lamp it is whiter", beats[0][1] < beats[1][1] - 0.1 and beats[1][1] < beats[2][1] - 0.1, str(beats))
	if phase == 1:
		t.check(at + ": and faster", beats[0][2] < beats[1][2] - 4.0 and beats[1][2] < beats[2][2] - 4.0, str(beats))
	t.check(at + ": and louder", Winch.beat_db(1) < Winch.beat_db(2) - 1.0 and Winch.beat_db(2) < Winch.beat_db(3) - 1.0)
	t.eq(at + ": and never wider, along its way or with time", widths.keys(), [[GateWater.STREAM_HALF_M if phase == 1 else Count.SPAN, 0.0]])
	t.eq(at + ": low splashes stand along that lane alone, and none on water that lies there already", view.find_children("Edges_*", "MeshInstance3D", true, false).filter(func(edge): return edge.is_visible_in_tree()).map(func(edge): return String(edge.name)), ["Edges_%d" % (lane + 2)] if phase == 1 and not T.plant_active("--plant-no-edges") else [])
	t.check(at + ": and harder the nearer the opening", _pressed().get(lane + 1, 0.0) > early.get(lane + 1, INF) + 0.4, str([early, _pressed()]))
	var ground := _lane()
	t.check(at + ": the stream reaches from the gate past the ball that waits at the run-up", ground.x >= 32.0 - 0.01, str(ground))
	t.near(at + ": in the middle of the gate", ground.y, lane * Count.PITCH, 0.01)
	t.near(at + ": no wider than what carries", ground.z, GateWater.STREAM_HALF_M if phase == 1 else Count.SPAN, 0.01)
	while d.count.time < Count.COUNT + 0.6:
		await physics_frame
	t.check(at + ": with the water the drum's lamps are back", _drum_light() > bright * 0.9, "%.2f of %.2f" % [_drum_light(), bright])


# The sign lies on the leaf itself.
func _check_mark(at: String) -> void:
	var go: Array = game.hud.edge_markers.targets().filter(func(mark): return mark.has("go"))
	var on: Vector3 = go[0].at - w.home if go.size() == 1 else Vector3.INF
	if T.plant_active("--plant-mark-at-foot"):
		on = d.foot(w) - w.home
	var leaf: Node3D = view.find_child("GateIron", true, false)
	var gate_z: float = leaf.global_position.z - w.home.z
	t.check(at + ": the way's sign lies on that gate", absf(on.x - d.count.lane * Count.PITCH) < LEAF_HALF and absf(on.z - gate_z) < 2.0 and on.y + w.home.y > 0.0 and on.y + w.home.y < LEAF_HIGH, str(on))


func _all_gates() -> void:
	_to_yard()
	d.count = Count.new()
	d.count.phase = 3
	d.count.jammed = true
	d.count.duration = Count.JAM
	d.count.time = 0.5
	for i in 3:
		await physics_frame
	t.eq("%d Hz: with all gates about to open all are lit" % hz, _lit_gates(), [0, 1, 2])
	t.eq("%d Hz: and all leak" % hz, _pressed().keys(), [0, 1, 2])


# How bright the lamps on the slope are, by the slope's own model. One that was never told burns.
func _ramp_lit() -> float:
	var told = get_nodes_in_group(Winch.RAMP_LAMPS)[0].get_instance_shader_parameter("lit")
	return 1.0 if told == null or T.plant_active("--plant-lit-ramp") else float(told)


# Whether the hook's sign may stand at a place in the yard, as the key signs ask it.
func _signs_hook(at: Vector3) -> bool:
	return T.plant_active("--plant-hook-sign") or not game.hud.key_glyphs.hook_leads_away(home + at)


func _ramp_goes_dark() -> void:
	for i in hz:
		await physics_frame
	t.near("%d Hz: in the fight they are out" % hz, _ramp_lit(), 0.0, 0.01)


func _burns_again(when: String) -> void:
	var after := T.plant_active("--plant-stays-dark")
	t.check("%d Hz: %s the hook has its sign there again" % [hz, when], not after and _signs_hook(Vector3(20.0, 12.0, 24.0)) and _signs_hook(Vector3(-20.0, 12.0, 24.0)))
	var lit := 0.0 if after else _ramp_lit()
	t.near("%d Hz: %s they burn again" % [hz, when], lit, 1.0, 0.01)


# The sign on a pier right behind the drum, seen from the ball.
func _signs_throw() -> bool:
	var ball: Vector3 = game.player.shown_position()
	var drum: Vector3 = view.wreck_at()
	var pier: Vector3 = ball + (drum - ball) * ((w.home.z + 15.0 - ball.z) / (drum.z - ball.z))
	return not T.plant_active("--plant-no-throw-sign") and not game.hud.key_glyphs.hook_leads_away(pier)


func _ramp() -> void:
	if get_nodes_in_group(Winch.RAMP_LAMPS).is_empty():
		t.check("%d Hz: the slope behind the gates has lamps" % hz, false)
		return
	_to_yard()
	await _ramp_goes_dark()
	var beside := Vector3(-20.0 if view.wreck_at().x > w.home.x + 5.0 else 20.0, 12.0, 24.0)
	t.check("%d Hz: and no sign asks for a hook beside the drum" % hz, not _signs_hook(beside))
	d.count.time = -1.0
	t.check("%d Hz: a hook thrown at the drum keeps its sign" % hz, _signs_throw())
	d.count.time = Count.COUNT + 0.5
	t.check("%d Hz: and while the gate is open" % hz, _signs_throw())
	d.count.time = 1.0
	t.check("%d Hz: the lamps that count silence it, for the picture" % hz, not _signs_throw())
	d.count.time = -1.0
	t.check("%d Hz: in the yard it still may" % hz, _signs_hook(Vector3(10.0, 8.0, -60.0)))
	w.hp = 0.0
	view.release(w.world_root, game.player, game.events)
	await physics_frame
	_burns_again("once the Warden falls")


# The Warden still lives, and the player is gone: into the park anew, or dead and into a new run.
func _left() -> void:
	await _fight()
	await _ramp_goes_dark()
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	_burns_again("once the yard is left")
	await _fight()
	await _ramp_goes_dark()
	game.run.damage(9999999.0, "warden")
	for i in 3:
		await physics_frame
	t.check("%d Hz: the run is lost" % hz, game.flow.state_name() in ["dead", "summary"], game.flow.state_name())
	t.check("%d Hz: and the hook has its sign there again at once" % hz, _signs_hook(Vector3(20.0, 12.0, 24.0)))
	game.flow.new_run()
	await physics_frame
	await physics_frame
	_burns_again("in the next run")
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
