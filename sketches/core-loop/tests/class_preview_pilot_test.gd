extends SceneTree
# guards: src/ui/preview_stage.gd target outcrop

const ClassDef := preload("res://src/core/class_def.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const ClassPreview := preload("res://src/ui/class_preview.gd")
const ClassCard := preload("res://src/ui/class_card.gd")
const ResultsPilot := preload("res://src/ui/results_pilot.gd")
const Profile := preload("res://src/core/profile.gd")
const T := preload("res://tests/support/t.gd")
const Trigger := preload("res://tests/support/pilot_clip_trigger.gd")

# The class card's preview seats the same animated pilot the game does: for every row
# with a hero shell, an "AnimatedPilot" under the preview Pod instanced from
# HeroAssets.PILOTS[id], or the hand-built figure where the pilot has one (checked by its scene_file_path), and the shell's embedded
# "Pilot" placeholder hidden the way hide_placeholder hides it.
#
# Two checks added 2026-10-11 (PE-0, PILOT-CLIPS sections 1.4 and 3 rule 9), on synthetic clips
# where the GLB lacks them (Sable ships idle_loop since 2026-10-18, not unlock): the preview pilot
# plays idle_loop when the GLB has it, and
# under --profile=sitting the first focus of a launch plays unlock, then idle_loop, and a second
# focus plays nothing new.

const SABLE_PILOT := "res://assets/models/pilot_sable_anim.glb"

var _t := T.new("class_preview_pilot_test")


func _init() -> void:
	var rows := 0
	for def in ClassDef.all():
		if not HeroAssets.SHELLS.has(def.id):
			continue
		rows += 1
		_check_row(def)
	_t.check("rows with shells", rows >= 5, "%d rows" % rows)
	_check_clips()
	_check_targets()
	_check_results.call_deferred()


# The card's enemies are pictures of enemies: none may count in a fight.
func _check_targets() -> void:
	var preview := ClassPreview.new(ClassDef.by_id("runner_gunner"))
	var targets := preview.find_children("Target*", "Node3D", true, false)
	var counted := preview.find_children("*", "Node3D", true, false).filter(
		func(node): return node.is_in_group("enemy") or node.is_in_group("windup_subject"))
	_t.check("the card stands enemies for the move to hit", targets.size() >= 2, "%d targets" % targets.size())
	_t.eq("none of them counts as an enemy", counted.size(), 0)
	_t.check("the preview keeps the Chaser model without a live attack signal",
		preview.find_child("ChaserBody", true, false) != null and not preview.find_children("*", "Node3D", true, false).any(
			func(node): return node.has_signal("attack_phase")))
	preview.free()


# A finished clip falls back to the rest pose, so the results portrait must still be on its beat long after.
func _check_results() -> void:
	for id in ["pylon_engineer", "remembered_cannon"]:
		await _check_pose(id)
	_check_worn()
	await _check_whole_ball()
	quit(_t.verdict())


# Results show the shell and paint the player wears, not the plain one.
func _check_worn() -> void:
	var def := ClassDef.by_id("remembered_cannon")
	var profile := Profile.new(OS.get_user_data_dir().path_join("class_preview_worn.json"))
	for row in [["shell", "shell_cannon_choir"], ["paint", "paint_any_night"]]:
		profile.unlock_cosmetic(row[1])
		profile.equip(def.id, row[0], row[1])
	var card := ResultsPilot.new(def, true, profile)
	root.add_child(card)
	_t.eq("results show the worn shell", card.preview.variant, "shell_cannon_choir")
	_t.eq("results show the worn paint", card.preview.paint_id, "paint_any_night")
	card.free()
	var plain := ResultsPilot.new(def, true)
	root.add_child(plain)
	_t.eq("without a profile results show the plain shell", plain.preview.variant, "")
	plain.free()
	var choice := ClassCard.new(def)
	root.add_child(choice)
	choice.bind_profile(profile)
	# The card builds its cockpit over several draws.
	for i in 40:
		choice.prepare_preview(ClassPreview)
	_t.eq("the class card shows the worn shell", choice.preview.variant, "shell_cannon_choir")
	choice.free()


# The Cannon's results picture shows its ball: whole, and without the lane and targets of the card's demonstration.
func _check_whole_ball() -> void:
	var card := ResultsPilot.new(ClassDef.by_id("remembered_cannon"), false)
	root.add_child(card)
	for i in 5:
		await process_frame
	var preview: ClassPreview = card.preview
	var camera: Camera3D = preview.find_children("*", "Camera3D", true, false).front()
	var frame := Rect2(Vector2.ZERO, camera.get_viewport().get_visible_rect().size)
	var outside := 0
	for i in 24:
		var side := camera.basis * (Vector3.RIGHT.rotated(Vector3.BACK, TAU * i / 24.0))
		if not frame.has_point(camera.unproject_position(preview.ball.global_position + side)):
			outside += 1
	_t.eq("the results picture holds the whole ball", outside, 0)
	var shown: Array = camera.get_viewport().get_children().filter(func(node):
		return node is Node3D and node.visible and node != preview.ball and not node is Camera3D and not node is Light3D)
	_t.check("no lane or target stands beside it", shown.is_empty(), str(shown))
	card.free()


func _check_pose(id: String) -> void:
	for won in [true, false]:
		var card := ResultsPilot.new(ClassDef.by_id(id), won)
		root.add_child(card)
		var animator: AnimationPlayer = card.preview.find_children("*", "AnimationPlayer", true, false).front()
		var clip := "big_cheer" if won else "slump"
		var passed := 0.0
		while passed < animator.get_animation(clip).length + 0.5:
			await process_frame
			passed += root.get_process_delta_time()
		var held: bool = animator.current_animation == clip \
			and is_equal_approx(animator.current_animation_position, animator.get_animation(clip).length * 0.5)
		_t.check("%s holds %s after the clip ends" % [id, clip], held,
			"playing '%s'" % animator.current_animation)
		card.free()


func _check_row(def: ClassDef) -> void:
	var preview := ClassPreview.new(def)
	var pod := preview.ball.get_node_or_null("HeroPod") as Node3D
	var pilot := pod.get_node_or_null("AnimatedPilot") if pod != null else null
	var path: String = pilot.scene_file_path if pilot != null else ""
	var hand_built: bool = CraftBall.KITS.has(def.id)
	_t.eq(def.id + " pilot scene", path, CraftBall.PILOT % CraftBall.KITS[def.id] if hand_built else HeroAssets.PILOTS[def.id])
	var grip := pod.get_node_or_null("CraftBall/Level/Grips" if hand_built else "CraftCockpitRig/YokeRig") if pod != null else null
	var pilot_motion := pilot.find_child("PilotLiveliness", true, false) if pilot != null else null
	_t.check(def.id + " preview uses the seated pilot's controls",
		grip != null and pilot_motion != null and pilot_motion.cockpit_control("yoke") == grip)
	var camera: Camera3D = preview.find_children("*", "Camera3D", true, false).front()
	var direction := camera.position - preview.ball.position
	var facing := -pod.basis.z.dot(direction.normalized()) if pod != null else 0.0
	_t.check(def.id + " looks out of the cockpit at the player", facing > 0.85, str(facing))
	_t.check(def.id + " shows a target", preview.find_child("Target", true, false) != null)
	var core := preview.ball.get_node_or_null("HeroCore") as MeshInstance3D
	if core != null:
		var original := core.get_active_material(0)
		preview.paint_id = ""
		_t.check(def.id + " keeps its finish when reopened", core.get_active_material(0) == original)
	var start := preview.ball.position
	preview.open = 1.0
	for i in 30:
		preview._process(1.0 / 30.0)
	_t.check(def.id + " gets a full second in view before the demonstration",
		preview.ball.visible and preview.ball.position.is_equal_approx(start))
	var saved_motion := ClassPreview.reduced_motion
	ClassPreview.reduced_motion = true
	for i in 12:
		preview._process(0.25)
	ClassPreview.reduced_motion = saved_motion
	_t.check(def.id + " reduced motion keeps the cockpit steady", preview.ball.position.is_equal_approx(start))
	if def.id in ["tally", "remembered_cannon"]:
		_t.check(def.id + " not Sable pilot", pilot != null and path != SABLE_PILOT, "scene %s" % path)
	var placeholders: Array = []
	if pod != null:
		for node in pod.find_children("Pilot", "GeometryInstance3D", true, false):
			# The pilot glb's own body mesh is also named Pilot; only the shell's is a placeholder.
			if pilot == null or not pilot.is_ancestor_of(node):
				placeholders.append(node)
	var shown: Array = []
	for node in placeholders:
		var gi := node as GeometryInstance3D
		if gi.layers != 0 or gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shown.append(str(gi.get_path()))
	# The bespoke Tarn, Tally, cannon and Patch shells model no seated GeometryInstance3D placeholder to hide.
	var bespoke: bool = def.id in ["tarn", "tally", "remembered_cannon", "line_splicer"]
	_t.check(def.id + " placeholder present", placeholders.size() >= 1 or bespoke, "%d found" % placeholders.size())
	_t.eq(def.id + " placeholder hidden (%d found)" % placeholders.size(), shown, [])
	# The animated pilot's own body mesh must stay visible; only the shell's placeholder hides.
	var own_hidden: Array = []
	if pilot != null:
		for node in pilot.find_children("*", "GeometryInstance3D", true, false):
			var gi := node as GeometryInstance3D
			if gi.layers == 0:
				own_hidden.append(str(gi.get_path()))
	_t.eq(def.id + " animated pilot visible", own_hidden, [])
	preview.free()


func _check_clips() -> void:
	var preview := ClassPreview.new(ClassDef.by_id("pylon_engineer"))
	var animator: AnimationPlayer = preview.find_children("*", "AnimationPlayer", true, false).front()
	if animator == null:
		_t.check("preview pilot has an animator", false)
		preview.free()
		return
	# Sable's GLB ships a real idle_loop (2026-10-18): the preview must already be playing it.
	var seated_still := (animator.is_playing() and animator.current_animation == "idle_loop") \
		if animator.has_animation("idle_loop") else not animator.is_playing()
	Trigger.add_synthetic_clips(animator, "pylon_engineer")
	_t.check("preview plays idle_loop when the GLB has it (seated still before)",
		seated_still and preview.seat_pilot() == "idle_loop" and animator.is_playing() and animator.current_animation == "idle_loop")
	preview.sitting = true
	preview.open = 1.0
	preview.track_focus()
	var first := preview.last_focus_clip
	var first_playing := animator.current_animation
	animator.advance(animator.current_animation_length + 0.01)
	var after := animator.current_animation
	preview.open = 0.0
	preview.track_focus()
	preview.open = 1.0
	preview.track_focus()
	_t.check("sitting: first focus plays unlock, then idle_loop; a second focus does not",
		first == "unlock" and first_playing == "unlock" and after == "idle_loop" and preview.last_focus_clip == "",
		"first %s playing %s after %s second %s" % [first, first_playing, after, preview.last_focus_clip])
	preview.free()
