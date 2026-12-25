extends "res://tools/pit_warden_stills.gd"

# What a player who comes to the Pit's Warden for the first time has in the picture: the ball in its usual place, the
# game's own camera and everything the HUD shows. Asleep from afar, then awake, turned away, and beside him.
#   godot --path sketches/core-loop --fixed-fps 60 --resolution 1280x720 \
#     --script res://tools/pit_first_look_stills.gd -- --out=<absolute folder>
# `--cage-first` shows the fight whose first step is a ram on the cage.
# LOOK lines say how far the ball is from the mark, which sign stands in the picture and which at its edge.

const LET_IT_SETTLE := 50
const SIZE := Vector2i(1280, 720)
# The card that names the place comes on entry, hundreds of metres before the hoist is in sight.
const CARD_FRAMES := 1800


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
	if "--cage-first" in OS.get_cmdline_user_args():
		pit.begin_with_cage(game.flow.warden, true)
	await _look("a_130m", 128.0, 14.0, 0.0)
	await _look("b_60m", 98.0, 10.0, 0.0)
	await _look("c_40m", 78.0, 6.0, 0.0)
	await _look("d_20m", 60.0, 2.0, 0.0)
	pit.wake(game.flow.warden)
	await _look("e_awake_60m", 98.0, -10.0, 0.0)
	await _look("f_turned_away", 98.0, -10.0, PI * 0.75)
	await _look("g_beside_him", 24.0, 17.0, 0.0)
	await _look("h_beside_turned", 24.0, 24.0, PI)
	await _look("i_other_side", -60.0, 20.0, 0.0)
	for i in 1500:
		await physics_frame
		if pit.where_sign(game.flow.warden).get("swell", 0.0) >= pit.LOUDER:
			break
	await _look("j_after_20s", 98.0, 10.0, 0.0)


# The ball at rest `r` metres out on the first ramp's side, `off` to the side, looking at the tower turned by `turned`.
func _look(id: String, r: float, off: float, turned: float) -> void:
	var at := _spot(0, r, off)
	var way := _flat(rig.global_position - at).normalized().rotated(Vector3.UP, turned)
	game.player.reset_to(at, Vector3.ZERO)
	game.camera.snap(way)
	for i in LET_IT_SETTLE:
		await physics_frame
		game.player.reset_to(at, Vector3.ZERO)
	await _save(id)
	var signs := []
	for marker in game.hud.edge_markers.markers(Vector2(root.size)):
		if marker.get("head", "") != "":
			signs.append("%s %s" % [marker.head, "in the picture" if marker.has("box") else "at the edge"])
	print("LOOK %s: %.0f m to the mark, %s, tower in picture %s, job %s" % [id, at.distance_to(pit.mark_on.at), signs, rig.tower_in_picture(), pit.job(game.flow.warden)])


func _cost() -> void:
	pass
