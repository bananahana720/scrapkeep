extends SceneTree
# smoke: timeout=1500s fixed-fps=90 --table=park (the real parks, every pilot, 60, 90 and 120 Hz)

# A cache for a boost (its park row says `bar: "blazing"`). On the live Dam, where the slope brings a plain roll as fast
# as a boosted one:
# - Every pilot opens it with the pilot's own boost key, pressed once as soon as the sign asks, and one part comes out.
# - Every pilot opens the Sinkhole's with a press close to the wall too, from a slow roll and from a stand against it.
# - A boost pressed where the arrows can be read, a little before the sign asks, opens it too. One from far off does not
#   count, nor does one from longer ago, nor a kick off a wall.
# - A fast ball boosted on the Dam's slope, where the sign asks, opens it too, also when the boost lifts it over the cache.
# - Without a boost a slow and a fast roll both go straight through and leave with at least 95 % of the speed the same
#   roll has through the open cache. The part stays sealed in, and the cage above swings.
# - The lock rattles while the cage is still in the picture for RATTLE_SEEN_S, and never before a boost that opens it.
# - The boost's plates stand clear of the doorway and higher than the ball, and so does the cache's own sign.
# - The boost is ready again before a second try could reach the wall: nobody waits long.
# - The sign names the key only while a press counts, and shows when a boost would open the cache.
# - A slam does not open it, and a plain cache still opens for an ordinary ram.
# - The Sinkhole's cache has rock behind it, so it is not open at both ends: its front gives way to a plain roll at
#   every speed, and the part stays sealed in.
# PLANT --plant-any-speed -> [a plain roll goes through and leaves the part]: the row's rule is gone, and a plain roll takes the part.
# PLANT --plant-kick-counts -> [a kick off a wall does not count while the sign asks]: a kick off a wall counts like a boost.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Activities := preload("res://src/world/activities.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const T := preload("res://tests/support/t.gd")

# W1-76, the dam's blazing cache: the park row's `bar: "blazing"` raises the cracked cache's wall to
# a ram at the blazing tier of the unmodded cruise or, on a slope, at the row's own CACHE_BAR_X above it (ram_bar and
# the rows are read here, not copied). On the live dam: the bar is that row's and every other cache keeps the ordinary bar; a slam well
# over cruise's strength leaves the wall; a ram just under the bar leaves it and plays the roll's
# refused cue. On the line itself, a roll from the incline's top at cruise is refused and the same roll
# after a surge breaks it, and one part waits on the pedestal. A plain roll that meets the face at 24 m/s leaves it too.
# PLANT --plant-fast-roll -> [a plain roll at cruising speed does not open it]

const RAM_FRAMES := 150
const UNDER := 0.9
# A plain roll's speed at the face, and how far below the bar it has to lie to be a clear question.
const CRUISING := 24.0
const CLEAR := 2.0
# The refused cue rests three seconds after each time (activities.gd, gap_s).
const CUE_REST := 90 * 4
const ROLL_M := 50.0
# How a slow ball comes to the wall, in m/s, and how far from it the key is pressed.
const SLOW := [[0.0, 1.3], [3.0, 2.5], [3.0, 4.0], [7.0, 2.5], [10.0, 2.5]]
# Speed, how far before the wall the boost is pressed, and in which park: each a few metres before the sign asks for it.
# The fast one is on the level, because a fast ball leaves the Dam's slope and can fly over the whole cache.
const EARLY := [[14.0, 30.0, 1], [22.0, 32.0, 1], [30.0, 38.0, 3]]
const TOO_EARLY := [22.0, 88.0, 1]
# A fast ball boosted on the Dam's slope, where the sign asks. It can fly over the whole cache.
const FLIES_MS := 30.0
const FLIES_M := [30.0, 25.0, 20.0]
const PLAIN_MS := [6.0, 14.0, 28.0, 55.0]
const SHORT_M := 25.0
const FAST_MS := 40.0
const KEEPS := 0.95
const PAST_M := -12.0
const ROLL_S := 6.0
const READY_S := 5.0
const RATTLE_SEEN_S := 0.3

var _t := T.new("blazing_cache_test")
var _game
var _src := Intent.Scripted.new()
var _asked_at_press := false
var _press_s := 0.0
var _front_y := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var before := Engine.physics_ticks_per_second
	var pilots: Array = ClassDef.all()
	# One pilot alone, for a quick look: --pilot=<id>. Without the ways that are asked of the first one: --pilot-only.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pilot="):
			pilots = pilots.filter(func(def): return def.id == arg.trim_prefix("--pilot="))
	for i in pilots.size():
		await _start(pilots[i].id)
		for hz: int in RATES:
			Engine.physics_ticks_per_second = hz
			await _stage(1)
			await _pilot("%s, %d Hz" % [pilots[i].id, hz])
			await _slow_presses("%s, %d Hz" % [pilots[i].id, hz])
			await _early_presses("%s, %d Hz" % [pilots[i].id, hz])
			await _flying_presses("%s, %d Hz" % [pilots[i].id, hz])
			if _game.player.kit.on("vault") and hz == 90:
				await _real_kick()
		Engine.physics_ticks_per_second = before
		if i == 0 and not "--pilot-only" in OS.get_cmdline_user_args():
			await _stage(1)
			await _other_ways()
			for hz: int in RATES:
				Engine.physics_ticks_per_second = hz
				await _what_counts()
				await _stage(4)
				await _balcony()
				for stage: int in [3, 5]:
					await _stage(stage)
					await _level_lane()
			Engine.physics_ticks_per_second = before
		_game.free()
		await process_frame
		waited += 1
	await _frames(30)
	var barred: Array = acts.sites.filter(func(x): return x.rule.has("bar_tier"))
	var plain: Array = acts.sites.filter(func(x): return x.id == "cracked_cache" and not x.rule.has("bar_tier"))
	_t.check("the dam stands one blazing cache beside its plain ones", barred.size() == 1 and plain.size() >= 1,
		"%d barred, %d plain" % [barred.size(), plain.size()])
	if barred.size() != 1 or plain.is_empty():
		quit(_t.verdict())
		return
	var s = barred[0]
	var bar: float = acts.ram_bar(s)
	var blazing: float = _game.ctx.tuning.tier_cruise() * SpeedTier.MULTIPLES[Activities.BARS["blazing"]]
	var row_bar: float = _game.ctx.tuning.tier_cruise() * Activities.CACHE_BAR_X[s.row_id]
	_t.check("the bar is the cache's own row and never under the blazing tier", is_equal_approx(bar, row_bar) and bar >= blazing
		and Activities.BARS["blazing"] == SpeedTier.BLAZING, "bar %.2f m/s, row %.2f m/s, blazing %.2f m/s" % [bar, row_bar, blazing])
	var ordinary: float = _game.ctx.tuning.f("cruise") * Activities.RAM_MIN_PER_CRUISE
	_t.check("every plain cache keeps the ordinary bar", plain.all(func(x): return is_equal_approx(acts.ram_bar(x), ordinary)), "%.2f m/s" % ordinary)
	var back: Vector3 = s.global_basis.z
	var heading := -back
	# A slam half again over the strength that breaks an ordinary wall.
	var slam_at: Vector3 = s.global_position + back * 3.0
	_put(_ground(s.global_position + back * 40.0))
	await _frames(3)
	var cruise: float = _game.ctx.tuning.f("cruise")
	acts._slammed(slam_at, _game.player.slam_strength(cruise) * Activities.SLAM_MIN_PER_CRUISE * 1.5)
	await _frames(2)
	_t.check("a slam does not break it", not s.done and s.wall.visible, "done %s" % s.done)
	await _ram(s, _ground(s.global_position + back * 16.0), heading * bar * UNDER)
	_t.check("a ram just under the bar leaves it", not s.done and s.wall.visible, "ram %.1f m/s against %.1f" % [bar * UNDER, bar])
	# A plain roll that meets the face at CRUISING, clear of the bar on the low side.
	_t.check("the plain roll is asked clear of the bar", CRUISING <= bar - CLEAR, "%.1f m/s against %.1f" % [CRUISING, bar])
	await _frames(CUE_REST)
	var told_before := _refused
	await _ram(s, _ground(s.global_position + back * 16.0), heading * (bar + 1.0 if T.plant_active("--plant-fast-roll") else CRUISING))
	_t.check("a plain roll at cruising speed does not open it", not s.done and s.wall.visible, "%.1f m/s against %.1f" % [CRUISING, bar])
	_t.check("and is told so", _refused > told_before, "%d cues" % (_refused - told_before))
	if s.done:
		quit(_t.verdict())
		return
	# The line itself (W1-76): the cache stands ROLL_M down the construction incline. A ball that tops the
	# incline at cruise and rolls with no input meets the face under the bar and hears the refused cue; the
	# same roll after a Shift's surge breaks it.
	var tier: float = _game.ctx.tuning.tier_cruise()
	# The refused cue rests for 3 s after the ram above.
	await _frames(300)
	var refused_before := _refused
	await _roll(s, back, tier)
	_t.check("a roll down the incline at cruise is refused", not s.done and s.wall.visible and _refused > refused_before,
		"done %s, %d cues" % [s.done, _refused - refused_before])
	# A Shift's surge leaves the ball at the dash floor times SURGE_SCALE (augments.gd), 20.8 m/s at base.
	var surge: float = _game.ctx.tuning.f("dash_impulse") * Augments.SURGE_SCALE
	await _roll(s, back, surge)
	_t.check("the same roll after a surge breaks it", s.done and not s.wall.visible and _done.count("cracked_cache") == 1,
		"start %.1f m/s: done %s" % [surge, s.done])
	_t.check("one part waits on the pedestal", s.pickup != null, "pickup %s" % [s.pickup])
	_game.free()
	await process_frame
	for def in ClassDef.all():
		await _pilot(def.id)
	quit(_t.verdict())


func _start(pilot: String) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _src
	_game.flow.press_start()
	_game.flow.choose_class(_game.flow.classes.find_custom(func(def): return def.id == pilot))
	_game.run.set_max_hp(99999.0)


func _stage(stage: int) -> void:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	var waited := 0
	while waited < 900 and not (waited > 2 and _game.world.activities.is_built()):
		await physics_frame
		waited += 1
	for s in _barred():
		s.set_meta("boost_cache", true)
		if T.plant_active("--plant-any-speed"):
			s.rule.erase("boost_only")


func _barred() -> Array:
	return _game.world.activities.sites.filter(func(s): return is_instance_valid(s) and (s.rule.has("boost_only") or s.has_meta("boost_cache")))


func _pilot(who: String) -> void:
	var barred := _barred()
	if not _t.check(who + ": the Dam has one cache for a boost", barred.size() == 1, str(barred.size())):
		return
	var s = barred[0]
	var slow := await _roll(s, _game.ctx.tuning.f("cruise"), false)
	_t.check(who + ": a plain roll goes through and leaves the part", slow.past and not s.done and s.pickup == null and s.wall.visible, str(slow))
	_t.check(who + ": the cage swings, and the sign stays dull", slow.swung and not slow.lit, str(slow))
	_t.eq(who + ": no strokes say that a harder hit would open it", slow.strokes, 0)
	var fast := await _roll(s, FAST_MS, false)
	_t.check(who + ": the player sees the cage swing", slow.rattle_seen >= RATTLE_SEEN_S and fast.rattle_seen >= RATTLE_SEEN_S, "%.2f s, fast %.2f s" % [slow.rattle_seen, fast.rattle_seen])
	_t.check(who + ": a fast roll goes through and leaves the part", fast.past and not s.done and s.pickup == null, str(fast))
	await _until_ready()
	var parts: int = _game.run.parts.size()
	var hit := await _roll(s, _game.ctx.tuning.f("cruise"), true)
	_t.check(who + ": one press of the boost key opens it", s.done and not s.wall.visible and hit.past, str(hit))
	_t.check(who + ": the sign glows on the way to the wall", hit.lit, str(hit))
	_t.check(who + ": the part comes out", _game.run.parts.size() > parts or s.pickup != null, "%d parts, %d before" % [_game.run.parts.size(), parts])
	_src.hold = {}
	var wait := await _until_ready()
	_t.check(who + ": the boost is soon ready again", wait <= READY_S, "%.1f s" % wait)
	var slow_open := await _roll(s, _game.ctx.tuning.f("cruise"), false)
	var fast_open := await _roll(s, FAST_MS, false)
	_t.check(who + ": a plain roll keeps its speed", slow.out >= slow_open.out * KEEPS, "%.1f m/s, %.1f through the open cache" % [slow.out, slow_open.out])
	_t.check(who + ": a fast roll keeps its speed", fast.out >= fast_open.out * KEEPS, "%.1f m/s, %.1f through the open cache" % [fast.out, fast_open.out])


# From ROLL_M up the lane at `speed`, held down the lane, to well behind the cache. With `boosted` the pilot's boost key is
# pressed once, as soon as the sign asks for it, and held as a player holds it.
func _roll(s, speed: float, boosted: bool, from_m := ROLL_M) -> Dictionary:
	var into: Vector3 = -s.global_basis.z.normalized()
	var from: Vector3 = s.global_position - into * from_m
	_src.hold = {}
	_game.player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, Tuning.RADIUS + 0.05), into * speed)
	_game.player.set_velocity_now(into * speed)
	_game.camera.snap(into)
	var seen := {"past": false, "out": 0.0, "lit": false, "swung": false, "at": 0.0, "rattle_seen": 0.0, "strokes": 0}
	var pressed := false
	for i in int(ROLL_S * Engine.physics_ticks_per_second):
		var z: float = s.to_local(_game.player.shown_position()).z
		var hold := {"move": _stick(into)}
		if boosted and (pressed or s.lock.asks(_game.player.shown_position(), _game.player.planar_velocity())):
			hold["shift_held"] = true
			hold["shift_pressed"] = not pressed
			pressed = true
		_src.hold = hold
		await physics_frame
		z = s.to_local(_game.player.shown_position()).z
		seen.at = z
		seen.strokes = maxi(seen.strokes, s.find_children("RamMark*", "", false, false).size())
		if s.lock != null:
			seen.lit = seen.lit or (z > 0.0 and s.lock.armed())
			seen.swung = seen.swung or s.lock.swinging()
			if s.lock.swinging() and _game.get_viewport().get_camera_3d().is_position_in_frustum(s.lock.cage_place()):
				seen.rattle_seen += 1.0 / Engine.physics_ticks_per_second
		if z < PAST_M:
			seen.past = true
			seen.out = _game.player.state.velocity.dot(into)
			break
	_src.hold = {}
	return seen


# How long until the pilot's boost can be used again, in seconds.
func _until_ready() -> float:
	var waited := 0
	while not _game.player.verb_ready("boost") and waited < 20 * Engine.physics_ticks_per_second:
		await physics_frame
		waited += 1
	return float(waited) / Engine.physics_ticks_per_second


func _other_ways() -> void:
	var acts = _game.world.activities
	var s = _barred()[0]
	_game.player.reset_to(_game.ctx.terrain.drop_point(s.global_position.x, s.global_position.z + 40.0, 2.0))
	await _until_ready()
	acts._slammed(s.to_global(Vector3(0.0, 0.0, 3.0)), _game.player.slam_strength(_game.ctx.tuning.f("cruise")) * Activities.SLAM_MIN_PER_CRUISE * 1.5)
	await physics_frame
	_t.check("a slam does not open it", not s.done and s.wall.visible)
	var plain = acts.sites.filter(func(x): return is_instance_valid(x) and x.row_id == "rim_cache")[0]
	_t.check("a plain cache carries no cage and no sign", plain.lock == null and s.lock != null)
	var post: Vector3 = s.to_local(s.view.sign_post.global_position)
	_t.check("the cache's own sign stands beside the doorway", absf(post.x) > Activities.WALL_HALF_W + 1.0 + Tuning.RADIUS, str(post))
	var plates: Array = s.lock.find_children("BoostPlate*", "Node3D", false, false).map(func(p): return s.to_local(p.global_position))
	_t.check("the boost's plates stand on both doorposts, higher than the ball", plates.size() == 2 and plates[0].x * plates[1].x < 0.0
		and plates.all(func(p): return absf(p.x) > Activities.WALL_HALF_W and p.y > Tuning.RADIUS * 4.0), str(plates))
	var glyphs = _game.hud.key_glyphs
	var key: String = Glyphs.of("boost")
	var into: Vector3 = -s.global_basis.z.normalized()
	for row: Array in [[90.0, false], [24.0, true], [-4.0, false]]:
		var at: Vector3 = s.global_position - into * float(row[0])
		for i in 20:
			_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, 1.05), into * 24.0)
			_game.camera.snap(into)
			await physics_frame
		_t.check("%.0f m before the wall the boost's key %s" % [row[0], "stands at the sign" if row[1] else "is not asked for"],
			(key in glyphs.shown_glyphs() and glyphs.prompt_point("boost").is_equal_approx(s.lock.sign_place())) == row[1],
			"%s, key %s" % [glyphs.shown_glyphs(), key])
	_game.player.reset_to(_game.ctx.terrain.drop_point(plain.global_position.x, plain.global_position.z + 40.0, 2.0))
	await _until_ready()
	var way: Vector3 = -plain.global_basis.z.normalized()
	var ram: float = acts.ram_bar() + 2.0
	_game.player.reset_to(_game.ctx.terrain.drop_point(plain.global_position.x - way.x * 7.0, plain.global_position.z - way.z * 7.0, 1.05), way * ram)
	for i in 60:
		_game.player.set_velocity_now(way * ram)
		await physics_frame
		if plain.done:
			break
	_t.check("a plain cache opens for an ordinary ram", plain.done, "%.1f m/s" % ram)


# The caches of the Pit and the Islands stand on level ground with a short way up to them.
func _level_lane() -> void:
	for s in _barred():
		var fast: float = _game.world.activities.ram_bar() * 2.0
		var plain := await _roll(s, fast, false, SHORT_M)
		_t.check("%s: a plain roll goes through and leaves the part" % s.row_id, plain.past and plain.swung and not s.done, str(plain))
		await _until_ready()
		var hit := await _roll(s, _game.ctx.tuning.f("cruise"), true, SHORT_M)
		_t.check("%s: a boost opens it" % s.row_id, s.done and hit.past, str(hit))
		await _until_ready()
		var open := await _roll(s, fast, false, SHORT_M)
		_t.check("%s: a plain roll keeps its speed" % s.row_id, plain.out >= open.out * KEEPS, "%.1f m/s, %.1f through the open cache" % [plain.out, open.out])


func _balcony() -> void:
	var s = _barred()[0]
	_t.check("the Sinkhole's cache is closed at the back", not bool(s.rule.get("through", false)), s.row_id)
	var plain := {}
	for speed: float in PLAIN_MS:
		plain[speed] = await _into(s, speed)
		_t.check("%.0f m/s: a plain roll goes into the Sinkhole's cache, and the part stays" % speed,
			plain[speed].inside > 0.0 and not s.done and s.pickup == null and s.lock.swinging(), str(plain[speed]))
	await _until_ready()
	await _press(s, 14.0, 6.0)
	_t.check("a boost opens it, and its back wall stands", s.done and not s.wall.visible and s.back_wall.visible and s.back_wall.collision_layer != 0,
		"done %s" % s.done)
	await _until_ready()
	for speed: float in PLAIN_MS:
		var open := await _into(s, speed)
		_t.check("%.0f m/s: and keeps its speed at the front" % speed, plain[speed].inside >= open.inside * KEEPS,
			"%.1f m/s, %.1f into the open cache" % [plain[speed].inside, open.inside])


# A plain roll from 11 m before the front: how fast it is when the whole ball is past it, or 0.
func _into(s, speed: float) -> Dictionary:
	var into: Vector3 = -s.global_basis.z.normalized()
	for i in 6 * Engine.physics_ticks_per_second:
		if s.gate_layers.is_empty() and not s.lock.swinging():
			break
		_place(s.global_position - into * 11.0, Vector3.ZERO)
		await physics_frame
	_place(s.global_position - into * 11.0, into * speed)
	_game.camera.snap(into)
	var seen := {"inside": 0.0, "at": 0.0}
	for i in 4 * Engine.physics_ticks_per_second:
		_src.hold = {"move": _stick(into)}
		await physics_frame
		seen.at = s.to_local(_game.player.shown_position()).z
		if seen.at < -2.0:
			seen.inside = _game.player.state.velocity.dot(into)
			break
	_src.hold = {}
	return seen


func _place(at: Vector3, way: Vector3) -> void:
	_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, Tuning.RADIUS + 0.05), way)
	_game.player.set_velocity_now(way)


# Rolls to the wall at a steady `speed` and presses the boost `from_m` before it, once, and holds it.
func _press(s, speed: float, from_m: float, lasts := 1.5, lead_s := 0.3) -> bool:
	var into: Vector3 = -s.global_basis.z.normalized()
	_place(s.global_position - into * (from_m + speed * lead_s), into * speed)
	_game.camera.snap(into)
	for i in Engine.physics_ticks_per_second:
		if s.to_local(_game.player.shown_position()).z <= from_m + 0.05:
			break
		_src.hold = {"move": _stick(into)}
		_game.player.set_velocity_now(into * speed + Vector3.UP * _game.player.state.velocity.y)
		await physics_frame
	_asked_at_press = s.lock.asks(_game.player.shown_position(), _game.player.planar_velocity())
	for i in int(lasts * Engine.physics_ticks_per_second):
		if s.to_local(_game.player.shown_position()).z > 0.0:
			_front_y = s.to_local(_game.player.shown_position()).y
		_press_s = float(i) / Engine.physics_ticks_per_second
		_src.hold = {"move": _stick(into), "shift_held": true, "shift_pressed": i == 0}
		await physics_frame
		if s.done or s.to_local(_game.player.shown_position()).z < PAST_M:
			break
	_src.hold = {}
	return s.done


func _slow_presses(who: String) -> void:
	# All of them at 90 Hz, and the two reported ones at the other rates too.
	for row: Array in SLOW if Engine.physics_ticks_per_second == 90 else [SLOW[2], SLOW[4]]:
		await _stage(4)
		var s = _barred()[0]
		await _until_ready()
		_t.check("%s: a boost from %.0f m/s, %.1f m before the wall, opens it" % [who, row[0], row[1]], await _press(s, row[0], row[1]),
			"%.1f m before it, lit %s" % [s.to_local(_game.player.shown_position()).z, s.lock.armed()])


func _early_presses(who: String) -> void:
	for row: Array in EARLY + [TOO_EARLY]:
		await _stage(row[2])
		var s = _barred()[0]
		await _until_ready()
		var opened := await _press(s, row[0], row[1], 6.0, 0.1)
		_t.check("%s: a boost from %.0f m/s, %.0f m before the wall, comes before the sign asks" % [who, row[0], row[1]], not _asked_at_press)
		_t.check("%s: and it %s" % [who, "does not count" if row == TOO_EARLY else "opens the cache"], opened == (row != TOO_EARLY),
			"%.1f m high at the front, after %.2f s" % [_front_y, _press_s])


func _flying_presses(who: String) -> void:
	for from_m: float in FLIES_M:
		await _stage(1)
		var s = _barred()[0]
		await _until_ready()
		var opened := await _press(s, FLIES_MS, from_m)
		_t.check("%s: a boost from %.0f m/s, %.0f m before the wall on the Dam's slope, opens it at any height" % [who, FLIES_MS, from_m], _asked_at_press and opened,
			"asked %s, %.1f m high at the front" % [_asked_at_press, _front_y])


# Which boosts count: one made where the sign asks, for a while, and no kick off a wall.
func _what_counts() -> void:
	await _stage(1)
	var s = _barred()[0]
	var into: Vector3 = -s.global_basis.z.normalized()
	var hz := Engine.physics_ticks_per_second
	for row: Array in [["2.5 s before the wall", 15.0, 2.2, false], ["1.2 s before the wall", 15.0, 0.9, true]]:
		await _until_ready()
		_place(s.global_position - into * float(row[1]), into * 5.0)
		_game.camera.snap(into)
		await physics_frame
		await physics_frame
		_src.hold = {"shift_held": true, "shift_pressed": true}
		await physics_frame
		_src.hold = {}
		await physics_frame
		await physics_frame
		for i in int(float(row[2]) * hz):
			_place(s.global_position - into * 7.0, Vector3.ZERO)
			await physics_frame
		_place(s.global_position - into * 7.0, into * 24.0)
		for i in hz:
			await physics_frame
			if s.done or s.to_local(_game.player.shown_position()).z < PAST_M:
				break
		_t.check("a boost %s %s" % [row[0], "opens it" if row[3] else "does not count"], s.done == row[3], "done %s" % s.done)
	await _stage(1)
	s = _barred()[0]
	_place(s.global_position - into * 12.0, into * 5.0)
	for i in 3:
		await physics_frame
	var asks: bool = s.lock.asks(_game.player.shown_position(), _game.player.planar_velocity())
	if not T.plant_active("--plant-kick-counts"):
		_game.ctx.events.vault_kicked.emit(_game.player.shown_position(), 20.0)
	_game.ctx.events.dashed.emit(into)
	_t.check("a kick off a wall does not count while the sign asks", asks and not s.lock.counts(), "asks %s" % asks)
	await physics_frame
	_game.ctx.events.dashed.emit(into)
	_t.check("a boost right after it does", s.lock.counts())


# A real kick off the cache's side wall says both words in one tick, which is how the two are told apart.
func _real_kick() -> void:
	await _stage(1)
	var s = _barred()[0]
	var said := []
	_game.ctx.events.vault_kicked.connect(func(_at, _speed): said.append(["kick", Engine.get_physics_frames()]))
	_game.ctx.events.dashed.connect(func(_dir): said.append(["dash", Engine.get_physics_frames()]))
	var side: Vector3 = s.global_basis.x.normalized()
	for way: float in [1.0, -1.0]:
		var at: Vector3 = s.global_position - s.global_basis.z.normalized() * 4.0 + side * way * 9.5
		at.y = s.global_position.y + 2.6
		_game.player.reset_to(at, -side * way * 12.0)
		_game.player.set_velocity_now(-side * way * 12.0 + Vector3.UP * 2.0)
		_game.camera.snap(-side * way)
		for i in Engine.physics_ticks_per_second:
			_src.hold = {"move": Vector2(0, 1), "jump_pressed": true, "jump_held": true}
			await physics_frame
			if not said.is_empty():
				break
		_src.hold = {}
		if not said.is_empty():
			break
	_t.check("a real kick is told in one tick, first as a kick", said.size() == 2 and said[0][0] == "kick" and said[1][0] == "dash" and said[0][1] == said[1][1], str(said))


func _stick(wish: Vector3) -> Vector2:
	var yaw: float = _game.camera.yaw
	return Vector2(wish.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), wish.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).normalized()
