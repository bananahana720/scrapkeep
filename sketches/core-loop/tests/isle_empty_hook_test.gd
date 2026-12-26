extends SceneTree

# smoke: solo fixed-fps=90 timeout=600s
# A ball has cut the line that brings the Warden of the Islands his stones. Once, as soon as that ball is down and before any
# blow, the hook they hung on comes down before it with nothing on it, stops, is shaken and goes up again. It is in the
# picture and large there, a ball rolls under it, it hangs beside its way, he looks at it, and it is heard. No ring warns of
# it and it hurts nobody. Then a rope comes, right after it, with its whole warning before it can hurt. From there on his
# blows keep their pace, and he never does it again. In the whole game, at 60, 90 and 120 Hz.
# PLANT --plant-twice -> [he does it once]
# PLANT --plant-low -> [a ball rolls under it]
# PLANT --plant-behind -> [it is in the picture]
# PLANT --plant-waits -> [then his ropes keep their pace]
# PLANT --plant-small -> [it is large in the picture]
# PLANT --plant-sooner -> [nothing strikes before a whole warning after it]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const STAGE := 5
const SEEN := 0.85
const MIDDLE := Vector3(0, 0, 520)
const LISTENS_S := 24.0
# While it is shaken it is so high in the picture, as a share of it, and so far beside the ball's way.
const LARGE := 0.12
const BESIDE_M := 5.0
# The ball is down for so long at the most before it comes, and the first rope is told so soon after it.
const COMES_S := 0.9
const FOLLOWS_S := 0.35

var t := T.new("isle_empty_hook_test")
var _g
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	while _g.flow == null or _g.hud == null:
		await physics_frame
	_g.ctx.calm = true
	_g.flow.force_warden = true
	_g.player.source = _source
	_g.flow.press_start()
	_g.flow.choose_class(0)
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _reaches(hz)
	Engine.physics_ticks_per_second = 90
	quit(t.verdict())


func _reaches(hz: int) -> void:
	_source.hold = {}
	_g.flow.enter_stage(STAGE, Vector3.ZERO, false)
	_g.run.set_max_hp(99999.0)
	for i in hz:
		await physics_frame
	var hand = _g.flow.warden
	var driver = hand.mount_driver
	driver.gone[0] = true
	driver.hits += 1
	var line = _g.world.stone_line
	_g.player.reset_to(line.crossing() + Vector3.LEFT * 8.0, Vector3.RIGHT * 24.0)
	for i in hz:
		await physics_frame
		if not line.feeds():
			break
	if not t.check("the line is cut, %d Hz" % hz, not line.feeds()):
		return
	_g.player.reset_to(MIDDLE + Vector3(-70, 60, -60), Vector3.BACK * 25.0)
	_g.camera.snap(Vector3.BACK, -0.2)
	var hook = driver.view().empty_hook()
	var audio = _g.presentation.audio
	var cues: int = audio.cue_log_total
	var heard := {}
	var up := 0
	var seen := 0
	var gazed := 0
	var hurt := 0
	var threats := 0
	var low := INF
	var blows: Array[float] = []
	var kinds := ""
	var ends := -1.0
	var was := 0
	var before := {"plucks": driver.plucks, "stones": driver.stones}
	var hp: float = _g.run.hp
	var began := -1.0
	var ended := -1.0
	var landed := -1.0
	var struck := -1.0
	var large := INF
	var beside := INF
	for tick in roundi(hz * LISTENS_S):
		_round_the_bowl()
		await physics_frame
		var now := float(tick) / hz
		if landed < 0.0 and _g.player.state.grounded:
			landed = now
		if began >= 0.0 and not hook.up() and ended < 0.0:
			ended = now
		if T.plant_active("--plant-sooner") and ended >= 0.0 and struck < 0.0 and now >= ended + 0.5:
			_g.run.hp -= 5.0
		if ended >= 0.0 and struck < 0.0 and _g.run.hp < hp:
			struck = now
		if hook.up():
			if T.plant_active("--plant-small"):
				hook.get_child(0).scale *= 0.4
			if now - began > hook.SHAKES_AT and now - began < hook.HAULED_S and began >= 0.0:
				large = minf(large, _share(hook))
				var off: Vector3 = (hook.place() - _g.player.shown_position()).slide(Vector3.UP)
				beside = minf(beside, absf(off.dot(_g.player.state.velocity.slide(Vector3.UP).normalized().cross(Vector3.UP))))
			began = now if began < 0.0 else began
			up += 1
			if T.plant_active("--plant-behind"):
				hook.global_position = _g.camera.cam.global_basis.z * 200.0
			if T.plant_active("--plant-low"):
				hook.global_position = Vector3.DOWN * 12.0
			seen += int(_g.camera.cam.is_position_in_frustum(hook.place()))
			gazed += int(driver.gaze().is_equal_approx(hook.place()))
			var ground: float = _g.ctx.terrain.height(hook.place().x, hook.place().z)
			low = minf(low, _lowest(hook) - ground)
			if driver.threats() > 0:
				threats += 1
			hurt += int(_g.run.hp < hp and driver.threats() == 0)
			hook.global_position = Vector3.ZERO
		hp = _g.run.hp
		if driver.plucks > before.plucks or driver.stones > before.stones:
			kinds += "R" if driver.plucks > before.plucks else "S"
			before = {"plucks": driver.plucks, "stones": driver.stones}
			blows.append(now)
			if T.plant_active("--plant-waits") and blows.size() == 1:
				driver.between_s.assign([5.5, 5.5])
			if T.plant_active("--plant-twice") and blows.size() == 3:
				hook.show_to(_g.player.shown_position(), _g.player.state.velocity, Vector3.BACK, _g.ctx.terrain)
				driver.reached += 1
		for row: Array in audio.cue_log.slice(-mini(audio.cue_log_total - cues, audio.cue_log.size())) if audio.cue_log_total > cues else []:
			if row.size() > 2 and row[2] in ["now", "duck", "skip"]:
				heard[row[1]] = int(heard.get(row[1], 0)) + 1
		cues = audio.cue_log_total
	t.eq("he does it once, %d Hz" % hz, driver.reached, 1)
	t.near("it lasts as long as it should, %d Hz" % hz, float(up) / hz, hook.WHOLE_S, 0.1)
	t.check("it is in the picture, %d Hz" % hz, up > 0 and seen >= up * SEEN, "%d of %d" % [seen, up])
	t.check("it is large in the picture, %d Hz" % hz, large < INF and large >= LARGE, "%.2f of its height" % large)
	t.check("it hangs beside the ball's way, %d Hz" % hz, beside >= BESIDE_M, "%.1f m" % beside)
	t.check("it comes as soon as the ball is down, %d Hz" % hz, began >= landed and began - landed <= COMES_S, "%.2f s, down at %.2f s" % [began, landed])
	t.check("before any blow, and the first is told right after it, %d Hz" % hz, not blows.is_empty() and blows[0] >= ended - 0.05 and blows[0] - ended <= FOLLOWS_S,
			"gone at %.2f s, first told at %.2f s" % [ended, blows[0] if not blows.is_empty() else -1.0])
	t.check("nothing strikes before a whole warning after it, %d Hz" % hz, struck < 0.0 or struck - ended >= Islands.PLUCK_WARN - 0.05, "%.2f s after it" % (struck - ended))
	t.check("he looks at it, %d Hz" % hz, up > 0 and gazed == up, "%d of %d" % [gazed, up])
	t.check("a ball rolls under it, %d Hz" % hz, low > Tuning.RADIUS * 2.0 + 0.4, "%.1f m over the ground" % low)
	t.check("it is heard, %d Hz" % hz, int(heard.get("hook_slack", 0)) >= 2, str(heard.get("hook_slack", 0)))
	t.check("nothing warns of it and it hurts nobody, %d Hz" % hz, threats == 0 and hurt == 0, "%d, %d" % [threats, hurt])
	t.check("only ropes come after it, %d Hz" % hz, kinds.length() >= 4 and not kinds.contains("S"), kinds)
	# From there on a blow follows the one before it after the rope's warning and the pause of this part of the fight, hook or not.
	var pause: float = Islands.PLUCK_WARN + Islands.BETWEEN_S[clampi(driver.cuts() - 1, 0, 1)]
	var longest := 0.0
	for k in range(1, blows.size()):
		longest = maxf(longest, blows[k] - blows[k - 1])
	t.check("then his ropes keep their pace, %d Hz" % hz, longest <= pause + 0.1, "%.2f s between two ropes, %.2f s is his pause" % [longest, pause])


# A wide circle at a rolling pace, with the camera behind the ball.
func _round_the_bowl() -> void:
	if not _g.player.state.grounded:
		_source.hold = {}
		return
	var out: Vector3 = (_g.player.shown_position() - MIDDLE).slide(Vector3.UP)
	var to := out.normalized().rotated(Vector3.UP, 1.4 if out.length() < 90.0 else 1.9)
	var yaw: float = _g.camera.yaw
	var want := atan2(-to.x, -to.z)
	_g.camera.look(Vector2(-clampf(wrapf(want - yaw, -PI, PI), -0.03, 0.03) / 0.0025, 0.0))
	_source.hold = {"move": Vector2(to.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), to.dot(Vector3(-sin(yaw), 0.0, -cos(yaw))))}


# How much of the picture's height it takes.
func _share(hook: Node3D) -> float:
	var cam: Camera3D = _g.camera.cam
	var low := INF
	var high := -INF
	for part: MeshInstance3D in hook.get_child(0).find_children("*", "MeshInstance3D", true, false):
		var box := part.global_transform * part.get_aabb()
		for k in 8:
			var y := cam.unproject_position(box.get_endpoint(k)).y
			low = minf(low, y)
			high = maxf(high, y)
	return (high - low) / cam.get_viewport().get_visible_rect().size.y


func _lowest(hook: Node3D) -> float:
	var low := INF
	for part: MeshInstance3D in hook.find_children("*", "MeshInstance3D", true, false):
		var box := part.global_transform * part.get_aabb()
		low = minf(low, box.position.y)
	return low
