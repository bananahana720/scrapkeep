extends "res://tools/sign_census.gd"

# The census, and every few seconds of play one moment kept three ways: the picture as the
# player sees it, the same picture with no signs at all, and the numbers behind the signs.
#   --self-play-script=res://tools/sign_moments.gd --sign-moments=<folder> --sign-every=5

const Tuning := preload("res://src/movement/tuning.gd")
const RIM_POINTS := 48
const BAR_M := 0.55
const NEAR_M := 14.0

var _folder := ""
var _every := 5.0
var _next := 3.0
var _shot := 0
var _busy_shot := false


func _ready() -> void:
	super()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sign-moments="):
			_folder = arg.trim_prefix("--sign-moments=")
			DirAccess.make_dir_recursive_absolute(_folder)
		elif arg.begins_with("--sign-every="):
			_every = float(arg.trim_prefix("--sign-every="))


func _process(delta: float) -> void:
	if _busy_shot:
		return
	super(delta)
	if _folder != "" and game.flow != null and game.flow.in_play() and _played >= _next and not get_tree().paused:
		_next = _played + _every
		_keep()


func _keep() -> void:
	_busy_shot = true
	get_tree().paused = true
	await RenderingServer.frame_post_draw
	_save("full")
	var facts := _facts()
	var hidden: Array = []
	for node in game.find_children("*", "CanvasLayer", true, false):
		if node.visible:
			hidden.append(node)
	for node in get_tree().get_nodes_in_group(THREAT):
		if node is Node3D and node.visible:
			hidden.append(node)
	for node in game.find_children("*", "Label3D", true, false):
		if node.visible:
			hidden.append(node)
	# The bosses paint their own marks, and all marks share one pool under the root.
	for node in get_tree().root.find_children("*", "Node3D", true, false):
		if node.visible and (node.has_method("paint_crowd") or node.name == "ThreatBatchPool"):
			hidden.append(node)
	for node in hidden:
		node.visible = false
	for i in 3:
		await RenderingServer.frame_post_draw
	_save("clean")
	for node in hidden:
		if is_instance_valid(node):
			node.visible = true
	var file := FileAccess.open("%s/%03d.json" % [_folder, _shot], FileAccess.WRITE)
	file.store_string(JSON.stringify(facts, "\t"))
	file.close()
	_shot += 1
	get_tree().paused = false
	_busy_shot = false


func _save(kind: String) -> void:
	game.get_viewport().get_texture().get_image().save_jpg("%s/%03d-%s.jpg" % [_folder, _shot, kind], 0.93)


func _facts() -> Dictionary:
	var cam: Camera3D = game.get_viewport().get_camera_3d()
	var ball: Vector3 = game.player.shown_position()
	var run = game.run
	var out := {"played": _played, "stage": run.stage, "hp": run.hp, "max_hp": run.max_hp, "armour": run.mass if run.armor_mode else 0.0,
		"cogs": run.cogs, "speed": game.player.planar_velocity().length(), "tier": game.player.state.tier,
		"ball": _spot(cam, ball), "ball_px": _spot(cam, ball + cam.global_basis.x * Tuning.RADIUS), "fighting": game.ctx.screen_busy.fighting(),
		"goal": game.hud.objective_reading().get("words", ""), "goal_id": game.hud.objective_reading().get("id", ""),
		"targets": [], "threats": [], "enemies": [], "slots": [], "prompts": []}
	out["hooked"] = game.player.kit.hooked
	out["hooked_to"] = "" if not game.player.kit.hooked else "machine" if game.player.kit.on_body else "world"
	var soonest := INF
	for target in game.hud.edge_markers.targets():
		out.targets.append({"at": _spot(cam, target.at), "m": ball.distance_to(target.at), "kind": String(target.kind)})
	for node in get_tree().get_nodes_in_group(THREAT):
		if node.get("shape") == null or node.get("center") == null:
			continue
		var lands: float = node.remaining_warn() if node.has_method("remaining_warn") else node.warn_seconds * (1.0 - node.progress)
		if lands > 0.0 and node.color.is_equal_approx(node.Palette.HAZARD) and node.has_method("contains") and node.contains(ball):
			soonest = minf(soonest, lands)
		out.threats.append({"lands_in": lands, "shape": int(node.shape), "progress": float(node.progress), "radius": float(node.radius), "length": float(node.length),
			"width": float(node.width), "warn": float(node.warn_seconds), "m": ball.distance_to(node.center),
			"hostile": node.color.is_equal_approx(node.Palette.HAZARD), "rim": _on_floor(cam, node, _outline(node, 1.0)),
			"front": _on_floor(cam, node, _outline(node, node.progress)), "bars": _bars(cam, node)})
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(enemy) and enemy is Node3D and enemy.is_visible_in_tree():
			out.enemies.append({"kind": String(enemy.get("kind")), "at": _spot(cam, enemy.global_position), "m": ball.distance_to(enemy.global_position)})
	for prompt in get_tree().get_nodes_in_group("world_prompt"):
		if prompt.is_visible_in_tree() and not prompt.is_empty():
			out.prompts.append({"at": _spot(cam, prompt.anchor_point()), "m": ball.distance_to(prompt.anchor_point()),
				"lines": prompt.drawn_words() if prompt.has_method("drawn_words") else [], "key": String(prompt.get("keycap"))})
	for entry in game.hud.ability_bar.slots:
		out.slots.append({"id": String(entry.id), "state": String(entry.state), "key": String(entry.key), "charges": int(entry.charges),
			"most": int(entry.max_charges), "cool": float(entry.cooldown_frac), "picked": bool(entry.get("selected", false))})
	# Null while the ball stands in no warning.
	out["hit_in"] = soonest if is_finite(soonest) else null
	out["near"] = _near(ball)
	if game.hud.boss_plate != null and game.hud.boss_plate.active():
		var plate = game.hud.boss_plate
		out["boss"] = {"name": plate.plate_name(), "pips": plate.pips(), "health": plate.health(), "broken": plate.wear(), "plate_up": plate.in_mind(), "bar": plate.bar_fraction(), "phases": plate.phase_pips()}
	return out


# What is drawn round the ball besides the ball, so each ring and spark can be traced to its owner.
func _near(ball: Vector3) -> Array:
	var out: Array = []
	for node in game.find_children("*", "GeometryInstance3D", true, false):
		if not node.is_visible_in_tree() or node.global_position.distance_to(ball) > NEAR_M:
			continue
		var line := _script_of(node) + " | " + String(node.get_path()).right(70)
		if not out.has(line):
			out.append(line)
	return out


# Screen x, y and 1 when the point is in front of the eye.
func _spot(cam: Camera3D, at: Vector3) -> Array:
	var p := cam.unproject_position(at)
	return [p.x, p.y, 0 if cam.is_position_behind(at) else 1]


# The mark's edge as flat points round its own middle, x to its right and y the way it points.
# `grown` below 1 is how far the warning has run by now: along a lane, outward in a ring.
func _outline(node, grown: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	if node.shape == node.Shape.LANE:
		var side: float = node.width * 0.5
		var far: float = node.length * grown
		for i in RIM_POINTS / 2 + 1:
			points.append(Vector2(side, far * i / (RIM_POINTS / 2.0)))
		for i in range(RIM_POINTS / 2, -1, -1):
			points.append(Vector2(-side, far * i / (RIM_POINTS / 2.0)))
		return points
	var from := 0.0
	var to := TAU
	if node.shape == node.Shape.WEDGE:
		from = -node.half_angle
		to = node.half_angle
		points.append(Vector2.ZERO)
	for i in RIM_POINTS + (1 if node.shape == node.Shape.WEDGE else 0):
		var angle := lerpf(from, to, float(i) / RIM_POINTS)
		points.append(Vector2(sin(angle), cos(angle)) * node.radius * grown)
	return points


# Slanted bars laid over the part the warning has reached.
func _bars(cam: Camera3D, node) -> Array:
	var reach: float = maxf(node.length, maxf(node.radius, node.width)) + 2.0
	var area := _outline(node, maxf(node.progress, 0.02))
	var bars: Array = []
	var across := Vector2(1.0, 1.0).normalized()
	var along := Vector2(1.0, -1.0).normalized()
	var at := -reach * 1.5
	while at < reach * 1.5:
		var strip := PackedVector2Array()
		var steps := 24
		for i in steps + 1:
			strip.append(across * at + along * lerpf(-reach * 1.5, reach * 1.5, float(i) / steps))
		for i in range(steps, -1, -1):
			strip.append(across * (at + BAR_M) + along * lerpf(-reach * 1.5, reach * 1.5, float(i) / steps))
		for piece in Geometry2D.intersect_polygons(strip, area):
			bars.append(_on_floor(cam, node, piece))
		at += BAR_M * 2.2
	return bars


func _on_floor(cam: Camera3D, node, flat: PackedVector2Array) -> Array:
	var ahead: Vector3 = Vector3(node.dir.x, 0.0, node.dir.z).normalized() if node.shape != node.Shape.RING else Vector3.FORWARD
	var right := ahead.cross(Vector3.UP)
	var out: Array = []
	for p in flat:
		var at: Vector3 = node.center + right * p.x + ahead * p.y
		if node.terrain != null and not node.aerial:
			at.y = node.ground_under(node.terrain, at) + 0.1
		out.append(_spot(cam, at))
	return out
