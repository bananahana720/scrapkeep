extends SceneTree

# One rogue fight, met the way the world's own director wakes it, ridden by a simple
# scripted player. Drawn it saves frames, headless it only writes the log.
#   -- --stage=1 --site=1 --style=ram|hook|pass|watch|take|stand|stroll|cruise --seconds=75 --dir=<frames> --log=<file>
#   pass rolls on along the road, watch does the same but steers out of every mark that hurts;
#   stand stops once it fights and does nothing, stroll rolls on at walking pace, cruise at 15 m/s;
#   take rolls into the first attack's mark, then drags what caught it into its own crew;
#   --meeting=2 asks for the second meeting;
#   --site=own takes the park's own rogue place, --way=x,z the direction to come from;
#   --via=x,z;x,z;… starts on that road and rolls along it until the fight begins (pass: to its end);
#   --pace=30 holds the ball at that speed while it is on the ground (the log then tells how long the machine was in the picture);
#   --at=x,z puts the site somewhere else; --ahead=x,z;x,z gives its place these stands down the way to try them out; --alone=1 keeps the rest of the park's crew home.

const Game := preload("res://src/game.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const Intent := preload("res://src/movement/intent.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")

const SIZE := Vector2i(1280, 720)
const SNAP_EVERY := 2
const TURN_RATE := 3.4
const RUN_UP := 95.0
const PASS_SIDE := 9.0
const HOOK_FROM := 38.0
const HOOK_HELD_S := 0.2
const AFTER_S := 4.0
const JUMP := 40.0
const PLACE_EVERY_S := 4.0
const PACES := {"stand": 0.0, "stroll": 4.0, "cruise": 15.0}
const AFTER_THROW_S := 1.0
const JOLT := 4.0
const LETS_GO := 3.5

var _before := Vector3.ZERO
var _args := {"stage": "1", "site": "0", "style": "ram", "seconds": "75", "dir": "", "log": "", "at": "", "alone": "0", "seed": "7", "meeting": "1", "radius": "", "way": "", "via": "", "pace": "0", "ahead": ""}
var _game
var _src := Intent.Scripted.new()
var _frame := 0
var _shot := 0
var _rec := false
var _clock := 0.0
var _lines: Array[String] = []
var _taken := {}
var _hooks := 0
var _hook_age := -1.0
var _away_left := 0.0
var _boost_left := 0.0
var _via: Array[Vector2] = []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		_args[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1)
	root.size = SIZE
	root.content_scale_size = SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_main.call_deferred()


func _note(text: String) -> void:
	_lines.append("%6.2f  %s" % [_clock, text])
	print("NOTE ", _lines[-1])


func _snap() -> void:
	_frame += 1
	if not _rec or String(_args.dir) == "" or _frame % SNAP_EVERY != 0:
		return
	root.get_texture().get_image().save_jpg("%s/%05d.jpg" % [_args.dir, _shot], 0.9)
	_shot += 1


func _main() -> void:
	RenderingServer.frame_post_draw.connect(_snap)
	seed(int(_args.seed))
	if DisplayServer.get_name() != "headless":
		GraphicsPreset.apply("high")
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	var stage := int(_args.stage)
	_game.run.run_seed_override = int(_args.seed)
	_game.player.source = _src
	_game.flow.press_start()
	_game.flow.choose_class(0)
	if stage != 1:
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
	var terrain = _game.ctx.terrain
	for i in 3000:
		await process_frame
		if i > 120 and terrain.rows_ready(stage) and terrain.is_ready(stage) and _game.flow.in_play():
			break
	_game.ctx.calm = String(_args.alone) == "1"
	var doc := RogueDirector.read_sites(String(terrain.map().park.map))
	var sites: Array = doc.miniboss_sites if String(_args.site) != "own" else doc.rogue_places
	var site: Dictionary = sites[int(_args.site) % sites.size()]
	var plan := RogueDirector.plan(1, _game.ctx.stages.world_of(stage), {"schema": RogueDirector.SCHEMA, "miniboss_sites": [site]}, int(_args.meeting))
	if String(_args.at) != "":
		plan.at = Vector2(float(String(_args.at).get_slice(",", 0)), float(String(_args.at).get_slice(",", 1)))
	if String(_args.ahead) != "":
		plan.place = plan.place.duplicate(true)
		plan.place.goes_ahead = Array(String(_args.ahead).split(";", false)).map(func(spot): return [float(spot.get_slice(",", 0)), float(spot.get_slice(",", 1))])
		for spot in plan.place.goes_ahead:
			_note("a stand at %s, ground %.1f" % [spot, terrain.height(spot[0], spot[1])])
	if String(_args.radius) != "":
		plan.radius_m = float(_args.radius)
		plan.trigger_m = plan.radius_m + RogueDirector.TRIGGER_PAD_M
	var way := _way_in(plan.at)
	if String(_args.way) != "":
		way = Vector2(float(String(_args.way).get_slice(",", 0)), float(String(_args.way).get_slice(",", 1))).normalized()
	var from: Vector2 = plan.at - way * RUN_UP
	if String(_args.style) in ["pass", "watch"]:
		from += way.orthogonal() * PASS_SIDE
	for spot in String(_args.via).split(";", false):
		_via.append(Vector2(float(spot.get_slice(",", 0)), float(spot.get_slice(",", 1))))
	if _via.size() > 1:
		from = _via.pop_front()
		way = (_via[0] - from).normalized()
	_game.events.player_hit.connect(_on_hit)
	_game.events.enemy_struck.connect(_on_struck)
	_game.world.rogue_plan = {}
	_game.player.reset_to(_ground(from) + Vector3.UP * 1.05, Vector3(way.x, 0.0, way.y) * 22.0)
	_game.camera.snap(Vector3(way.x, 0.0, way.y))
	_note("site %s at %s, way in %s, style %s" % [site.id, plan.at, way, _args.style])
	for _i in 20:
		await physics_frame
	_game.ctx.calm = false
	_game.world.rogue_plan = plan
	_rec = true
	await _ride(way, float(_args.seconds))
	_rec = false
	_note("taken %s, hooks %d" % [_taken, _hooks])
	if String(_args.log) != "":
		var f := FileAccess.open(_args.log, FileAccess.WRITE)
		f.store_string("\n".join(_lines) + "\n")
	_game.free()
	quit(0)


func _ride(way: Vector2, seconds: float) -> void:
	var rogue: Node3D = null
	var was := ""
	var near_s := 0.0
	var slowest := INF
	var fastest_body := 0.0
	var last_body := Vector3.INF
	var ended := -1.0
	var met := false
	var jumping := false
	var next_place := PLACE_EVERY_S
	var seen_s := 0.0
	var unseen := {}
	var seen_ahead := 0.0
	var longest_ahead := 0.0
	var casting := false
	var throws := 0
	var hits := 0
	var warned := 0.0
	var mark_off := 0.0
	var rolled := 0.0
	var lowest := 0.0
	var since_throw := INF
	var highest := 0.0
	var thrown: Node3D = null
	var inside := 0
	var was_lifting := false
	var was_throwing := false
	var caught := 0
	var ground := {}
	var rest := {}
	while _clock < seconds:
		await physics_frame
		var dt := 1.0 / Engine.physics_ticks_per_second
		_clock += dt
		_game.run.hp = _game.run.max_hp
		if String(_args.alone) == "1" and rogue != null:
			_game.ctx.calm = true
		var ball: Vector3 = _game.player.ball_position()
		if not met and is_instance_valid(_game.world.rogue):
			rogue = _game.world.rogue
			met = true
			_note("woke %.0f m away at ball speed %.0f, hp %.0f plating %.0f" % [ball.distance_to(rogue.global_position), _speed(), rogue.hp, rogue.plating])
		if ended >= 0.0:
			ended += dt
			_drive(Vector3(way.x, 0.0, way.y), dt)
			if ended > AFTER_S:
				break
			continue
		if met and not is_instance_valid(rogue):
			_note("over: gone after %.1f s, %.1f s of it within 30 m, its fastest step %.0f m/s" % [_clock, near_s, fastest_body])
			ended = 0.0
			continue
		if rogue == null or String(_args.style) in ["pass", "watch"] or rogue.get("started") == false:
			_drive(_clear_of(rogue, _along(way, ball), ball), dt)
		elif PACES.has(String(_args.style)):
			_idle(_along(way, ball), dt)
		else:
			_fight(rogue, ball, dt)
		if rogue == null:
			continue
		if String(_args.style) in ["pass", "watch", "cruise"] and _via.is_empty() and String(_args.via) != "":
			_note("the road is over")
			break
		var gap := ball.distance_to(rogue.global_position)
		near_s += dt if gap < 30.0 else 0.0
		slowest = minf(slowest, _speed())
		_note_jolt(ball)
		var why := _hides(rogue)
		if why != "":
			var ahead: String = "ahead" if (rogue.global_position - ball).dot(_game.player.planar_velocity()) > 0.0 else "behind"
			unseen[ahead + ", " + why] = snappedf(unseen.get(ahead + ", " + why, 0.0) + dt, 0.001)
		if why == "":
			seen_s += dt
			# Down on the ground, further on than the ball.
			var lies_ahead: bool = (rogue.global_position - ball).dot(_game.player.planar_velocity()) > 0.0 and not (rogue.has_method("in_flight") and rogue.in_flight())
			seen_ahead = seen_ahead + dt if lies_ahead else 0.0
			longest_ahead = maxf(longest_ahead, seen_ahead)
		else:
			seen_ahead = 0.0
		if rogue.has_method("in_the_fight") and rogue.in_the_fight():
			_cover(ground, "it", rogue.global_position)
			for thing in rogue.things() if rogue.has_method("things") else []:
				_cover(ground, "its things", thing.global_position)
				if thing.lies():
					rest[thing.get_instance_id()] = Vector2(thing.global_position.x, thing.global_position.z).round()
		if last_body.is_finite():
			var step := rogue.global_position - last_body
			fastest_body = maxf(fastest_body, step.length() / dt)
			var jumps: bool = step.length() / dt > JUMP and not (rogue.has_method("in_flight") and rogue.in_flight())
			if jumps and not jumping:
				_note("JUMP %.0f m/s at %s: step %s, velocity %s, state %s, lod %d, gap %.0f" % [step.length() / dt, last_body, step, rogue.velocity,
					rogue.state_name(), rogue.lod_tier, gap])
			jumping = jumps
		if _clock >= next_place:
			next_place += PLACE_EVERY_S
			_note("at %s, ball at %s" % [rogue.global_position.round(), ball.round()])
		last_body = rogue.global_position
		var now: String = rogue.state_name() + ("" if rogue.attack == "" else ":" + rogue.attack)
		if rogue.get("act") != null:
			now = String(rogue.Act.keys()[rogue.act]).to_lower()
			now += " c%d w%d f%d" % [rogue.catches, rogue.walls_hit, rogue.friends_hit] if rogue.get("catches") != null else " has %d lying %d fetched %d" % [rogue.carries(), rogue.lying(), rogue.fetched]
			now += " r%d" % rogue.good_rams
		if rogue.get("act") != null:
			var throwing := _does(rogue, ["THROW", "FALL", "RUSH"])
			if was_throwing and not throwing:
				throws += 1
				_note("throw %d %s, warned %.2f s, ball %.1f m from the middle, at %s" % [throws, "hit" if rogue.hits_landed > hits else "missed", warned, mark_off, ball.round()])
				hits = rogue.hits_landed
				since_throw = 0.0
				lowest = INF
				highest = 0.0
			since_throw += dt
			lowest = minf(lowest, _speed())
			highest = maxf(highest, _speed())
			if throwing:
				if not was_throwing:
					inside = 0
				thrown = rogue.carries() if rogue.get("catches") != null else null
			if is_instance_valid(thrown) and not thrown.is_dead() and thrown.global_position.distance_to(ball) < 1.0 + float(thrown.radius):
				inside += 1
			if since_throw >= AFTER_THROW_S and is_finite(since_throw):
				_note("ball %.1f m/s before it came down, %.1f at the slowest, %.1f at the fastest, %.1f a second later; inside what was thrown for %d ticks" % [rolled, lowest, highest, _speed(), inside])
				thrown = null
				since_throw = INF
			rolled = _speed() if throwing else rolled
			if _does(rogue, ["LIFT", "TIP", "SEES"]) or throwing:
				var mark: Node3D = rogue.telegraph()
				warned = (warned if was_lifting else 0.0) + (dt if mark != null and mark.is_visible_in_tree() else 0.0)
				mark_off = Vector2(mark.center.x - ball.x, mark.center.z - ball.z).length() if mark != null and mark.get("center") != null else mark_off
			was_lifting = _does(rogue, ["LIFT", "TIP", "SEES"]) or throwing
			was_throwing = throwing
		if rogue.get("off_by") != null:
			var roped: bool = rogue.act in [rogue.Act.FLY, rogue.Act.STUCK]
			if casting and not roped:
				_note("cast %s, ball %.1f m from the rope at the nearest" % ["took" if rogue.catches > caught else "missed", rogue.off_by])
				caught = rogue.catches
			casting = roped
		if now != was:
			was = now
			if rogue.get("act") != null and was.begins_with("leap") == false and now.begins_with("leap") == false and rogue.is_crowded(rogue.global_position):
				_note("somebody stands within 12 m of it")
			if rogue.get("act") != null and _does(rogue, ["OPEN", "LOAD"]):
				_note("opens %.1f m above the ball, %s" % [rogue.global_position.y - rogue.half_height - ball.y + 1.0,
					"a ball gets there" if rogue.ball_can_come(rogue.global_position, ball) else "NO BALL GETS THERE"])
			_note("%-14s hp %4.0f  gap %3.0f m  ball %2.0f m/s" % [now, rogue.hp, gap, _speed()])
	for who in ground:
		_note("while it fought %s kept to x %.0f to %.0f, z %.0f to %.0f" % [who, ground[who].position.x, ground[who].end.x, ground[who].position.y, ground[who].end.y])
	if not rest.is_empty():
		_note("its things came to rest at %s" % [rest.values()])
	_note("not in the picture (seconds): %s" % [unseen])
	_note("throws %d, hits %d; in the picture for %.1f s, at the longest %.1f s on end standing ahead" % [throws, hits, seen_s, longest_ahead])
	if ended < 0.0:
		_note("end: hp %.0f, %.1f s within 30 m, its fastest step %.0f m/s, ball's slowest %.0f" % [
			rogue.hp if is_instance_valid(rogue) else -1.0, near_s, fastest_body, slowest])


func _cover(ground: Dictionary, who: String, at: Vector3) -> void:
	var spot := Vector2(at.x, at.z)
	ground[who] = ground[who].expand(spot) if ground.has(who) else Rect2(spot, Vector2.ZERO)


func _fight(rogue: Node3D, ball: Vector3, dt: float) -> void:
	var to: Vector3 = _goal(rogue, ball) - ball
	to.y = 0.0
	_away_left = maxf(0.0, _away_left - dt)
	var heading: Vector3 = _game.player.planar_velocity()
	if to.length() < 9.0 and heading.dot(to) < 0.0:
		_away_left = 1.1
	_drive(heading if _away_left > 0.0 and heading.length() > 3.0 else to, dt)
	var kit = _game.player.kit
	if _hook_age >= 0.0:
		_hook_age += dt
		if not kit.hooked or _hook_age > 2.0:
			_src.hold.erase("harpoon_held")
			_src.press["harpoon_released"] = true
			_hook_age = -1.0
		elif _hook_age > HOOK_HELD_S:
			_src.press["winch_held"] = true
	elif String(_args.style) == "hook" and _away_left <= 0.0 and to.length() < HOOK_FROM \
			and kit.aim.get("body") == rogue and _clock - floorf(_clock) < dt * 1.5:
		_src.press["harpoon_pressed"] = true
		_src.hold["harpoon_held"] = true
		_hook_age = 0.0
		_hooks += 1


# The ball's own speed changed at one blow: by how much, and who stood by.
func _note_jolt(ball: Vector3) -> void:
	var v: Vector3 = _game.player.planar_velocity()
	var by := v - _before
	_before = v
	if by.length() < JOLT:
		return
	var near := ""
	for other in get_nodes_in_group("enemy"):
		var gap: float = other.global_position.distance_to(ball)
		if gap < 9.0:
			near += " %s %.1f m %s v %s" % [other.kind, gap, other.state_name() if other.has_method("state_name") else "", other.velocity.round()]
	_note("JOLT %s to %.1f m/s, ball at %s, grounded %s:%s" % [by.round(), v.length(), ball.round(), _game.player.state.grounded, near if near != "" else " nobody near"])


func _does(rogue: Node3D, acts: Array) -> bool:
	return String(rogue.Act.keys()[rogue.act]) in acts


func _idle(heading: Vector3, dt: float) -> void:
	var pace: float = PACES[String(_args.style)]
	if pace > 0.0:
		_game.camera.yaw = rotate_toward(_game.camera.yaw, atan2(-heading.x, -heading.z), TURN_RATE * dt)
	var off: Vector3 = heading.normalized() * pace - _game.player.planar_velocity()
	off = off.rotated(Vector3.UP, -_game.camera.yaw)
	# A direction pressed from rest is the player's own standing start. Whoever stands presses nothing.
	var lets_go: bool = pace == 0.0 and _speed() < LETS_GO
	_src.hold["move"] = Vector2.ZERO if lets_go else Vector2(off.x, -off.z).limit_length(1.0)


func _along(way: Vector2, ball: Vector3) -> Vector3:
	# A point it has passed, near or wide, is behind it: no turning back for it.
	var here := Vector2(ball.x, ball.z)
	while not _via.is_empty() and (here.distance_to(_via[0]) < 12.0 \
			or (_via.size() > 1 and here.distance_to(_via[1]) < _via[0].distance_to(_via[1]))):
		_via.pop_front()
	var to := _via[0] - Vector2(ball.x, ball.z) if not _via.is_empty() else way
	return Vector3(to.x, 0.0, to.y)


# The watcher turns off the straight way when it leads through a mark that hurts.
func _clear_of(rogue: Node3D, way: Vector3, ball: Vector3) -> Vector3:
	var mark: Node3D = rogue.telegraph() if rogue != null and String(_args.style) == "watch" else null
	if mark == null or rogue.attack == String(rogue.row.attacks[0]):
		return way
	var to := mark.global_position - ball
	to.y = 0.0
	var v: Vector3 = _game.player.planar_velocity()
	var side := v.normalized().cross(Vector3.UP)
	var past := to.dot(side)
	if to.dot(v) < 0.0 or absf(past) > float(mark.radius) + 3.0:
		return way
	return v.normalized() - side * (1.0 if past >= 0.0 else -1.0)


func _goal(rogue: Node3D, ball: Vector3) -> Vector3:
	if String(_args.style) != "take":
		return rogue.global_position
	var mark: Node3D = rogue.telegraph()
	if mark != null and rogue.attack == String(rogue.row.attacks[0]):
		return mark.global_position
	var held: bool = rogue.get("act") != null and rogue.act == rogue.Act.TOW
	var best: Vector3 = rogue.global_position
	var near := 90.0
	for other in get_nodes_in_group("enemy"):
		var gap := ball.distance_to(other.global_position)
		if held and other != rogue and gap > 6.0 and gap < near:
			near = gap
			best = other.global_position
	return ball + _game.player.planar_velocity() if held and near == 90.0 else best


# Empty while its middle or its top is inside the picture with no wall before it, else what keeps it out.
func _hides(rogue: Node3D) -> String:
	var cam := root.get_viewport().get_camera_3d()
	var why := "outside the picture"
	for up in [0.0, rogue.half_height * 0.8]:
		var at: Vector3 = rogue.global_position + Vector3.UP * up
		if cam == null or not cam.is_position_in_frustum(at):
			continue
		var hit := cam.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(cam.global_position, at, Hitscan.WORLD))
		if hit.is_empty():
			return ""
		why = "%s at z %d" % [hit.collider.name, roundi(hit.position.z / 10.0) * 10]
	return why


func _hold_pace() -> void:
	var v: Vector3 = _game.player.planar_velocity()
	var pace := float(_args.pace)
	if pace > 0.0 and v.length() > 3.0 and _game.player.state.grounded and absf(v.length() - pace) > 0.5:
		_game.player.set_velocity_now(v.normalized() * pace + Vector3.UP * _game.player.state.velocity.y)


func _drive(heading: Vector3, dt: float) -> void:
	_hold_pace()
	_game.camera.yaw = rotate_toward(_game.camera.yaw, atan2(-heading.x, -heading.z), TURN_RATE * dt)
	_src.hold["move"] = Vector2(0.0, 1.0)
	_boost_left -= dt
	if _boost_left <= 0.0:
		_boost_left = 2.5
		_src.press["shift_pressed"] = true


func _on_hit(amount: float, source: String) -> void:
	_taken[source] = float(_taken.get(source, 0.0)) + amount
	_note("BALL HIT by %s for %.0f, ball %.0f m/s" % [source, amount, _speed()])


func _on_struck(enemy: Node3D, kind: String, force: float) -> void:
	if enemy == _game.world.rogue:
		_note("struck it: %s %.0f, hp %.0f" % [kind, force, enemy.hp])


func _speed() -> float:
	return _game.player.planar_velocity().length()


func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, _game.ctx.terrain.height(p.x, p.y), p.y)


# The flattest straight run-up of the sixteen, clear of walls.
func _way_in(at: Vector2) -> Vector2:
	var terrain = _game.ctx.terrain
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	var best := Vector2(0.0, 1.0)
	var least := INF
	for k in 16:
		var d := Vector2.from_angle(TAU * k / 16.0)
		var cost := 0.0
		var last := INF
		for m in range(0, int(RUN_UP) + 6, 5):
			var p := at - d * m
			if not terrain.map().play_rect.has_point(p):
				cost += 40.0
				continue
			var h: float = terrain.height(p.x, p.y)
			cost += 0.0 if last == INF else absf(h - last)
			last = h
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, h + 12.0, p.y), Vector3(p.x, h + 1.2, p.y), 1)).is_empty():
				cost += 6.0
		if cost < least:
			least = cost
			best = d
	return best
