# old map: only the rig's other start has one; pit_warden_stills names the park itself
extends "res://tools/pit_warden_stills.gd"

# What a player who comes to the Pit's Warden for the first time has in the picture: the ball in its usual place, the
# game's own camera and everything the HUD shows. Asleep from afar, then awake, turned away, and beside him.
#   godot --path sketches/core-loop --fixed-fps 60 --resolution 1280x720 \
#     --script res://tools/pit_first_look_stills.gd -- --out=<absolute folder>
# `--only=c_40m,g_beside_him` draws those alone, awake, in that order, once his name's card has gone from the side.
# `--cage` shows the fight as its stage has it, from the way in to the slam on the ramp, with the real ball ramming the cage.
# With `--first-step` as well it ends when the cage is on its way up.
# With `--ramp` as well it draws only the ramp, once the cage has been rammed.
# `--strip` before it: eight pictures of the first hit in motion.
# LOOK lines say how far the ball is from the mark, which sign stands in the picture and which at its edge.

const ObjectiveView := preload("res://src/ui/objective_view.gd")

const LET_IT_SETTLE := 50
const SIZE := Vector2i(1280, 720)
# The card that names the place comes on entry, hundreds of metres before the hoist is in sight.
const CARD_FRAMES := 1800
const NAME_CARD_FRAMES := 480
# How much of its way up the cage has come in the pictures of it.
const TRAVELS := [0.2, 0.35, 0.5]
# Metres out, metres to the side, and how far the ball is turned from the tower.
const VIEWS := {
	"a_130m": [128.0, 14.0, 0.0], "b_60m": [98.0, 10.0, 0.0], "c_40m": [78.0, 6.0, 0.0], "d_20m": [60.0, 2.0, 0.0],
	"e_awake_60m": [98.0, -10.0, 0.0], "f_turned_away": [98.0, -10.0, PI * 0.75], "g_beside_him": [24.0, 17.0, 0.0],
	# The cage outside: from the way in, 20 m before it, and at it.
	"k_way_in": [190.0, 5.0, 0.0], "l_before_it": [117.0, 1.0, 0.0], "m_at_it": [106.0, 0.0, 0.0],
	"h_beside_turned": [24.0, 24.0, PI], "i_other_side": [-60.0, 20.0, 0.0], "j_after_20s": [98.0, 10.0, 0.0],
}


func _tool_tag() -> String:
	return "pit_first_look_stills"


func _stills() -> void:
	root.size = SIZE
	for i in CARD_FRAMES:
		if not game.hud.launch_card.visible:
			break
		await physics_frame
	print("LOOK place card gone: %s" % (not game.hud.launch_card.visible))
	game.player.body().freeze = false
	pit.lesson.end()
	if "--cage" in OS.get_cmdline_user_args():
		await _cage_stills()
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			await _place_ball("a_130m", NAME_CARD_FRAMES)
			pit.wake(game.flow.warden)
			for id in arg.trim_prefix("--only=").split(","):
				await _look(id)
			return
	for id: String in VIEWS:
		if id.begins_with("e_"):
			pit.wake(game.flow.warden)
		if id.begins_with("j_"):
			for i in 1500:
				await physics_frame
				if pit.where_sign(game.flow.warden).get("swell", 0.0) >= pit.LOUDER:
					break
		await _look(id)


# The ball at rest in one of the views, on the first ramp's side.
func _place_ball(id: String, frames: int) -> Vector3:
	var view: Array = VIEWS[id]
	var at := _spot(0, view[0], view[1])
	var way := _flat(rig.global_position - at).normalized().rotated(Vector3.UP, view[2])
	game.player.reset_to(at, Vector3.ZERO)
	game.camera.snap(way)
	for i in frames:
		await physics_frame
		game.player.reset_to(at, Vector3.ZERO)
	return at


func _look(id: String, before := "") -> void:
	var at := await _place_ball(id, LET_IT_SETTLE)
	await _save(before + id)
	var signs := []
	for marker in game.hud.edge_markers.markers(Vector2(root.size)):
		if marker.get("head", "") != "":
			signs.append("%s %s" % [marker.head, "in the picture" if marker.has("box") else "at the edge"])
	print("LOOK %s: %.0f m to the mark, %s, tower in picture %s, job %s" % [id, at.distance_to(pit.mark_on.at), signs, rig.tower_in_picture(), pit.job(game.flow.warden)])


# Its first step and what comes of it. Pieces are photographed on the way, so the ball rolls between them.
func _cage_stills() -> void:
	var warden = game.flow.warden
	pit.begin_with_cage(warden, true)
	_no_words()
	await _place_ball("a_130m", NAME_CARD_FRAMES)
	if "--strip" in OS.get_cmdline_user_args():
		await _strip()
	if "--ramp" in OS.get_cmdline_user_args():
		var from := await _place_ball("l_before_it", LET_IT_SETTLE)
		game.player.reset_to(from, _flat(rig.global_position - from).normalized() * 22.0)
		for i in 300:
			await physics_frame
			if pit.out.on_its_way():
				break
		await _cage_home()
		for id in ["c_40m", "d_20m"]:
			await _look(id, "q_")
		return
	for id in ["k_way_in", "l_before_it", "m_at_it"]:
		if id != "k_way_in":
			pit.wake(warden)
		await _look(id)
		if id == "k_way_in":
			var devils: Array = game.find_children("DustDevil", "", true, false)
			for devil in devils:
				devil.visible = false
			await _look(id, "still_air_")
			for devil in devils:
				devil.visible = true
	for row: Array in [["n_first_hit", 14.0], ["o_lid_springs", 14.0]]:
		var at := await _place_ball("l_before_it", LET_IT_SETTLE)
		game.player.reset_to(at, _flat(rig.global_position - at).normalized() * row[1])
		for i in 600:
			await physics_frame
			if pit.out.since_ram < 1.0:
				break
		if row[0] == "n_first_hit":
			await _shot("n_hit_begins")
			print("HIM %.1f m up" % (warden.global_position.y - rig.global_position.y))
		for i in (12 if row[0] == "n_first_hit" else 21):
			await physics_frame
		await _shot(row[0])
		print("HIM %.1f m up" % (warden.global_position.y - rig.global_position.y))
		if row[0] == "n_first_hit":
			await _place_ball("a_130m", 600)
	for share: float in TRAVELS:
		for i in 600:
			await physics_frame
			if pit.out.way_in() >= share:
				break
		await _shot("p_travels_%d" % roundi(share * 100.0))
	if "--first-step" in OS.get_cmdline_user_args():
		return
	await _cage_home()
	for id in ["l_before_it", "e_awake_60m", "c_40m", "d_20m", "g_beside_him"]:
		await _look(id, "q_")


# The first hit in motion, from just before it on.
func _strip() -> void:
	var from := await _place_ball("l_before_it", LET_IT_SETTLE)
	game.player.reset_to(from, _flat(rig.global_position - from).normalized() * 14.0)
	for i in 600:
		await physics_frame
		if pit.out.since_ram < 1.0:
			break
	for k in 8:
		await _save("s_%d" % k)
		print("STRIP %d: %.2f s after the hit, he is drawn %s off" % [k, pit.out.since_ram, rig.rider_shift()])
		for i in 8:
			await physics_frame
	await _place_ball("a_130m", 600)


func _cage_home() -> void:
	for i in 600:
		await physics_frame
		if not pit.out.on_its_way():
			break
	pit.lesson.end()


# A reader of these pictures is to find out by the picture alone: neither the job's line nor anybody's words are in it.
func _no_words() -> void:
	for node in game.hud.find_children("*", "Control", true, false):
		if node.get_script() == ObjectiveView:
			node.self_modulate.a = 0.0
	for player in game.find_children("FlourishPlayer", "", true, false):
		for layer in player.find_children("*", "CanvasLayer", true, false):
			layer.offset = Vector2(0.0, 1e5)


func _shot(id: String) -> void:
	await _save(id)
	print("LOOK %s: %.1f m from the cage, lamp %.2f rad off the ball, job %s" % [id, game.player.shown_position().distance_to(rig.cage.global_position), rig.eye_off(game.player.shown_position()), pit.job(game.flow.warden)])


func _cost() -> void:
	pass
