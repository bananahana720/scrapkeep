# smoke: fixed-fps=60 (every wait is counted in frames; a busy machine would stretch them)
extends SceneTree

# What a turn bolts on, on the hand-built balls in the real game: every part is drawn, its counts follow the game,
# it hangs on the ring by a bar of its own, no arm touches it however the gun turns, and nothing on it is painted or glows
# red or orange or wears a paint that opens toward the camera. The dearest turns a pilot can have together stay inside
# what was measured for that pilot. The ring of the light shell lives its whole time, although the ball keeps hiding what it does not know.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const TurnRig := preload("res://src/presentation/turn_rig.gd")
const T := preload("res://tests/support/t.gd")

const START := Vector3(0.0, 401.5, 0.0)
const RING_AT := Vector2(1.018, -0.165)
const SLICE := 0.05
const ARM_ROOM := 0.02
# Below this the feet of the arms run on the ring itself, and there every bar has to pass under them.
const FEET_TO := 0.02
const CUES := 3
# Draw calls and triangles of all that hangs on the ball at once.
const MOST := {
	"pylon_engineer": Vector2i(32, 7284),
	"runner_gunner": Vector2i(4, 4220),
	"remembered_cannon": Vector2i(6, 2952),
}

var _t := T.new("craft_ball_turns_test")
var _game
var _player
var _source := Intent.Scripted.new()
# How near to the axle and how far from it the arms come, for each slice of height.
var _swept := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.tuning.set_option(Tuning.BALL_LOOK_KEY, CraftBall.LOOK)
	_player = _game.player
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2000.0, 1.0, 2000.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	# The ball Sable starts in was dressed before the look was chosen.
	_wear("runner_gunner")
	await _wait(0.6)
	for pilot: String in CraftBall.KITS:
		_wear(pilot)
		await _wait(1.0)
		_t.check("%s sits in the hand-built ball" % pilot, _pod().has_node(CraftBall.NODE_NAME))
		_measure_arms()
		for side in 2:
			await _take(CraftTurns.rows(pilot).map(func(row): return row["pair"][side]["id"]))
			_parts("%s, side %d" % [pilot, side + 1])
		await _dearest_turns(pilot)
	await _poles_go()
	await _drum_fills()
	await _shells_load()
	await _horns_swing()
	await _light_shell_ring()
	_game.free()
	quit(_t.verdict())


func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= root.get_process_delta_time()


func _pod() -> Node3D:
	return _game.presentation.hero_assets.shell_of(_player).pod


func _rig() -> TurnRig:
	return _pod().get_node(TurnRig.NODE)


func _take(turns: Array) -> void:
	_player.tree.restore_turns(turns)
	_t.eq("the turns are taken", _player.tree.turns, Array(turns, TYPE_STRING, "", null))
	_source.hold = {}
	_player.reset_to(START)
	await _wait(CraftBall.SWEEP_S * 2.5)


func _wear(pilot: String) -> void:
	var def: Resource = ClassDef.by_id(pilot)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.tree.reset(pilot)


func _fit(pilot: String, turn: String) -> void:
	_wear(pilot)
	await _wait(0.6)
	await _take(CraftTurns.rows(pilot).map(func(row): return row["pair"][1 if row["pair"][1]["id"] == turn else 0]["id"]).slice(0, 2))


func _drawn(node: Node3D) -> bool:
	var views := node.find_children("*", "MeshInstance3D", true, false) + ([node] if node is MeshInstance3D else [])
	return node.is_visible_in_tree() and not views.is_empty() and views.all(func(view): return view.layers != 0)


func _parts(who: String) -> void:
	var rig := _rig()
	for part: String in rig.bays():
		var views: Array = rig.bays()[part].find_children("*", "MeshInstance3D", true, false)
		_t.check("%s: the %s is on the ball" % [who, part], not views.is_empty() and views.all(func(view): return view.layers != 0),
			"%d parts, %d hidden" % [views.size(), views.filter(func(view): return view.layers == 0).size()])
		var opens := []
		var hot := []
		for view: MeshInstance3D in views:
			var mat: Material = view.material_override
			if mat is ShaderMaterial and mat.shader.code.contains("chase_clearance"):
				opens.append(view.name)
			var glow: Color = mat.emission if mat is BaseMaterial3D and mat.emission_enabled else Color.BLACK
			if mat is ShaderMaterial and mat.get_shader_parameter("emit_color") is Color:
				glow = mat.get_shader_parameter("emit_color")
			if glow.r > 0.2 and glow.r > glow.g * 1.2 and glow.r > glow.b:
				hot.append("%s %s" % [view.name, glow])
			hot.append_array(_danger_paint(view))
		_t.check("%s: the %s stays whole in front of the camera" % [who, part], opens.is_empty(), str(opens))
		_t.check("%s: the %s is neither red nor orange" % [who, part], hot.is_empty(), str(hot))
		_t.eq("%s: no arm meets the %s" % [who, part], _in_the_arms_way(rig.bays()[part]), [])
		_bar_of(who, part, rig)


# Everything the game counts is full; with the whole yard for poles none stand in the rack.
func _load_on_ball(rig: TurnRig) -> Vector2i:
	var sum := Vector2i.ZERO
	var carried: bool = _game.combat.poles.cap() <= rig.poles().size()
	for view: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		if carried or not rig.poles().any(func(pole): return pole == view or pole.is_ancestor_of(view)):
			sum += _weight(view)
	return sum


func _weight(view: MeshInstance3D) -> Vector2i:
	return Vector2i(view.mesh.get_surface_count(), view.mesh.get_faces().size() / 3)


func _fits(load_on: Vector2i, pilot: String) -> bool:
	return load_on.x <= MOST[pilot].x and load_on.y <= MOST[pilot].y


func _dearest_turns(pilot: String) -> void:
	var rows: Array = CraftTurns.rows(pilot)
	var worst := Vector2i.ZERO
	var with := []
	var lightest := Vector2i(1 << 30, 1 << 30)
	for choice in 1 << rows.size():
		var turns := range(rows.size()).map(func(i): return rows[i]["pair"][choice >> i & 1]["id"])
		_player.tree.restore_turns(turns)
		await process_frame
		await process_frame
		var rig := _rig()
		var now := _load_on_ball(rig)
		if now.y > worst.y:
			worst = now
			with = turns
		for part: String in rig.bays():
			var alone := Vector2i.ZERO
			for view: MeshInstance3D in rig.bays()[part].find_children("*", "MeshInstance3D", true, false):
				alone += _weight(view)
			if alone.y < lightest.y:
				lightest = alone
	_t.check("%s: the dearest turns together stay inside what was measured" % pilot, worst.y > 0 and _fits(worst, pilot),
		"%d draws, %d triangles with %s, at most %s" % [worst.x, worst.y, with, MOST[pilot]])
	_t.check("%s: one more part, even the lightest, would be too much" % pilot, not _fits(worst + lightest, pilot), str(worst + lightest))


func _bar_of(who: String, part: String, rig: TurnRig) -> void:
	var bar := rig.get_node_or_null(part + "_brace") as MeshInstance3D
	_t.check("%s: a bar holds the %s" % [who, part], bar != null and _drawn(bar))
	if bar == null:
		return
	var held: MeshInstance3D = rig.bays()[part].get_child(0)
	var room: AABB = (held.transform * held.get_aabb()).grow(0.01)
	var to_ring := INF
	var meets := false
	for point in bar.mesh.get_faces():
		var at := bar.transform * point
		to_ring = minf(to_ring, Vector2(Vector2(at.x, at.z).length(), at.y).distance_to(RING_AT))
		meets = meets or room.has_point(at)
	_t.check("%s: the bar of the %s sits on the ring" % [who, part], to_ring < 0.03, "%.3f m away" % to_ring)
	_t.check("%s: the bar of the %s reaches it" % [who, part], meets)
	_t.eq("%s: no arm meets the bar of the %s" % [who, part], _in_the_arms_way(bar, FEET_TO), [])


# The signal colours of danger, as paint.
func _danger_paint(view: MeshInstance3D) -> Array:
	var out := []
	for surface in view.mesh.get_surface_count():
		for coat: Color in view.mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]:
			var seen := coat.linear_to_srgb()
			if (seen.h < 0.09 or seen.h > 0.94) and seen.s > 0.62 and seen.v > 0.55 and out.is_empty():
				out.append("%s %s" % [view.name, seen.to_html(false)])
	return out


func _slice(height: float) -> int:
	return floori(height / SLICE)


func _measure_arms() -> void:
	_swept.clear()
	var ball: Node3D = _pod().get_node(CraftBall.NODE_NAME)
	var gun: MeshInstance3D = ball.find_child("Gun", true, false)
	var to := ball.global_transform.affine_inverse() * gun.global_transform
	var faces := gun.mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var corners := [to * faces[i], to * faces[i + 1], to * faces[i + 2]]
		var wide := corners.map(func(at): return Vector2(at.x, at.z).length())
		var high := corners.map(func(at): return at.y)
		for slice in range(_slice(high.min()), _slice(high.max()) + 1):
			var was: Vector2 = _swept.get(slice, Vector2(INF, 0.0))
			_swept[slice] = Vector2(minf(was.x, wide.min()), maxf(was.y, wide.max()))
	_t.check("the arms are measured", _swept.size() > 20, "%d slices" % _swept.size())


# The names and places of what stands in the room the arms sweep.
func _in_the_arms_way(bay: Node3D, above := -INF) -> Array:
	var out := []
	var level := _rig().global_transform.affine_inverse()
	for view: MeshInstance3D in bay.find_children("*", "MeshInstance3D", true, false) + ([bay] if bay is MeshInstance3D else []):
		var to := level * view.global_transform
		for point in view.mesh.get_faces():
			var at := to * point
			var swept: Vector2 = _swept.get(_slice(at.y), Vector2(INF, 0.0))
			var wide := Vector2(at.x, at.z).length()
			if at.y > above and wide > swept.x - ARM_ROOM and wide < swept.y + ARM_ROOM:
				out.append("%s at %.2v" % [view.name, at])
				break
	return out


func _count(things: Array[Node3D]) -> int:
	return things.filter(func(thing): return _drawn(thing)).size()


func _poles_go() -> void:
	await _fit("pylon_engineer", "turn_s_standing")
	var poles = _game.combat.poles
	poles.fold()
	var seen := []
	for thrown in 4:
		await _wait(CraftBall.SWEEP_S * 1.5)
		seen.append(_count(_rig().poles()))
		poles.stand(START + Vector3(12.0 * thrown, 0.0, 60.0), Vector3.UP)
	poles.fold()
	_t.eq("the rack shows the poles that are left", seen, [3, 2, 1, 0])


func _roll_and_count(things: Callable) -> Array:
	var seen := []
	_player.reset_to(START)
	for i in 240:
		_player.set_velocity_now(Vector3.FORWARD * 32.0)
		await process_frame
		var now := _count(things.call())
		if seen.is_empty() or seen[-1] != now:
			seen.append(now)
	return seen


func _drum_fills() -> void:
	await _fit("pylon_engineer", "turn_s_drum")
	_game.combat.sable.reset()
	await _wait(0.1)
	_t.eq("rolling puts one ring after the other on the drum", await _roll_and_count(func(): return _rig().drum_rings()), [0, 1, 2, 3, 4])


func _shells_load() -> void:
	await _fit("remembered_cannon", "turn_c_load")
	var before: int = _game.combat.volleys
	_source.press = {"fire_pressed": true, "fire_held": true}
	for i in 120:
		await physics_frame
		if _game.combat.volleys > before:
			break
	_t.eq("rolling loads one shell after the other", await _roll_and_count(func(): return _rig().shells()), [0, 1, 2, 3, 4])


func _reach(horn: Node3D) -> float:
	var box := AABB()
	var level := _pod().global_transform.affine_inverse()
	for view: MeshInstance3D in horn.find_children("*", "MeshInstance3D", true, false) + ([horn] if horn is MeshInstance3D else []):
		var here: AABB = level * view.global_transform * view.get_aabb()
		box = box.merge(here) if box.has_volume() else here
	return maxf(absf(box.position.x), absf(box.end.x))


func _horns_swing() -> void:
	await _fit("runner_gunner", "turn_r_through")
	var rest := _rig().horns().map(_reach)
	_source.hold = {"movement_held": true}
	_source.press = {"movement_pressed": true}
	var out := rest
	for i in 40:
		_player.set_velocity_now(Vector3.FORWARD * 20.0)
		await process_frame
		out = _rig().horns().map(_reach)
	_t.check("the ram runs", _player.gun_silent())
	_t.check("both horns swing out while it runs", out.size() == 2 and range(2).all(func(i): return out[i] > rest[i] + 0.2), "from %s to %s" % [rest, out])
	for side in ["_l", "_r"]:
		_t.eq("no arm meets the horn that swings out, %s" % side, _in_the_arms_way(_rig().bays()["ram_horn" + side]), [])
	_source.hold = {}


# The ball hides what it does not know twice a second, so three rings in a row meet at least two such moments.
func _light_shell_ring() -> void:
	for cue in CUES:
		var ring: Node3D = _game.presentation.hero_assets.air_cue(1.0, cue % 2 == 0)
		var lived := 0.0
		var hidden := 0
		while is_instance_valid(ring) and not ring.is_queued_for_deletion() and lived < 2.0:
			hidden += int(not _drawn(ring))
			await process_frame
			lived += root.get_process_delta_time()
		_t.check("ring %d of the light shell is drawn to its end" % (cue + 1), hidden == 0, "hidden in %d frames" % hidden)
		_t.check("ring %d lives its whole time" % (cue + 1), lived > HeroAssets.AIR_CUE_SECONDS - 0.03 and lived < HeroAssets.AIR_CUE_SECONDS + 0.1, "%.3f s" % lived)
