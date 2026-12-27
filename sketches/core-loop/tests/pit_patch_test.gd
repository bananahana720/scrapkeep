# smoke: timeout=300s fixed-fps=60 (the real Pit, headless; with a display it measures the picture as well)
extends SceneTree

# A blow on the hoist burns a dark patch into the skip, and the skip then drops by 4 m. The patch goes down with it and comes
# up again with it. Left in the air it is a dark sheet that the lens passes from above to below, and the picture blinks.
# With a display the brightness of the picture beside the ramp is measured with the patch and without it, from the
# places where a film showed the sheet.
# PLANT --plant-hanging -> [the patch goes down with the skip, burnt 30 m out], [the patch goes down with the skip, burnt 34 m out], [the patch goes down with the skip, burnt 37 m out]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const BlastWeight := preload("res://src/combat/blast_weight.gd")

const SKIP := 1
const REACH := 7.0
# The skip is drawn between two ticks, and falls at 15 m a second.
const OFF_M := 0.5
# Out from the middle, where the blow falls.
const BLOWS := [30.0, 34.0, 37.0]
# The ball, the lens, its yaw and its pitch.
const VIEWS := [[Vector3(33.99, -98.77, 254.86), Vector3(39.06, -94.85, 254.81), 1.5750, -0.1042], [Vector3(33.87, -98.81, 254.86), Vector3(38.99, -95.01, 254.82), 1.5750, -0.1028],
	[Vector3(33.93, -98.80, 254.76), Vector3(38.78, -95.04, 254.74), 1.5778, -0.0993], [Vector3(33.67, -98.86, 254.77), Vector3(38.59, -95.21, 254.76), 1.5778, -0.0984]]
# Most of the picture's brightness that a patch on the ground may take.
const DARKER := 0.08


# A patch that keeps its place in the world, whatever happens to the ground under it.
class Hanging:
	extends BlastWeight

	func _ground(at: Vector3) -> Variant:
		var ground = super(at)
		if ground != null:
			ground.merge({"on": null, "body_at": ground.at, "body_up": ground.up}, true)
		return ground


var t := T.new("pit_patch_test")
var game
var player
var pit


func _initialize() -> void:
	seed(1)
	# Only the pictures that are measured are drawn.
	RenderingServer.render_loop_enabled = false
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(3):
			break
	game.run.set_max_hp(99999.0)
	var warden = game.flow.warden
	pit = warden.mount_driver.pit if is_instance_valid(warden) and warden.mount_driver != null else null
	if t.check("the Pit stands its hoist", pit != null):
		var weight: BlastWeight = Hanging.new() if T.plant_active("--plant-hanging") else BlastWeight.new()
		root.add_child(weight)
		weight.build()
		for r: float in BLOWS:
			await _blow(weight, r)
		if DisplayServer.get_name() != "headless":
			await _pictures(weight)
	quit(t.verdict())


func _burn(weight: BlastWeight, r: float) -> void:
	for i in 40:
		_tip(0.0)
		await physics_frame
	weight.clear()
	var at: Vector3 = pit.rig.global_position + pit.rig.bearings[SKIP] * r
	at.y = pit.rig.surface(at.x, at.z) + 0.2
	weight.blast(at, REACH)


func _blow(weight: BlastWeight, r: float) -> void:
	player.reset_to(pit.rig.global_position + pit.rig.bearings[SKIP] * 100.0 + Vector3.UP * 30.0, Vector3.ZERO)
	await _burn(weight, r)
	var most := 0.0
	var seen := 0
	for i in 120:
		_tip(clampf(minf(i / 20.0, (110 - i) / 40.0), 0.0, 1.0))
		await physics_frame
		await process_frame
		for patch in weight.patches():
			seen += 1
			most = maxf(most, absf(patch.origin.y - pit.rig.surface(patch.origin.x, patch.origin.z)))
	t.check("the patch goes down with the skip, burnt %.0f m out" % r, seen > 100 and most <= OFF_M, "at most %.2f m off the skip in %d pictures" % [most, seen])


func _pictures(weight: BlastWeight) -> void:
	if T.plant_active("--plant-hanging"):
		var look: Shader = weight.get_child(1).material_override.shader
		look.code = look.code.replace("abs(below)", "0.0")
	# The old renderer draws the far land's sky in front of everything.
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		for far: Node3D in root.find_children("FarLand", "", true, false):
			far.hide()
	var worst := 0.0
	var at := ""
	for r: float in BLOWS.slice(1):
		await _burn(weight, r)
		weight.set_process(false)
		for i in 40:
			_tip(minf(1.0, i / 20.0))
			await physics_frame
		weight._process(1.0)
		weight.set_process(false)
		var lens := Camera3D.new()
		lens.fov = 79.0
		root.add_child(lens)
		lens.make_current()
		for k in VIEWS.size():
			player.reset_to(VIEWS[k][0], Vector3.ZERO)
			lens.global_transform = Transform3D(Basis.from_euler(Vector3(VIEWS[k][3], VIEWS[k][2], 0.0)), VIEWS[k][1])
			_tip(1.0)
			await process_frame
			weight.hide()
			var bare := _bright()
			weight.show()
			var burnt := _bright()
			var less := 1.0 - burnt / maxf(bare, 0.001)
			print("  burnt %.0f m out, view %d: %.1f without the patch, %.1f with it" % [r, k, bare * 255.0, burnt * 255.0])
			if less > worst:
				worst = less
				at = "burnt %.0f m out, view %d" % [r, k]
		lens.free()
	t.check("beside the ramp the picture stays as bright with the patch as without", worst <= DARKER, "%.0f%% darker, %s" % [worst * 100.0, at])


func _bright() -> float:
	RenderingServer.force_draw(false)
	var picture := root.get_texture().get_image()
	picture.resize(32, 18, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	for y in 18:
		for x in 32:
			sum += picture.get_pixel(x, y).get_luminance()
	return sum / 576.0


func _tip(share: float) -> void:
	pit.hoist.phase = Hoist.Phase.SKIP
	pit.hoist.last_skip = SKIP
	pit.hoist.height = Hoist.LEVEL * share
	pit.hoist.speed = 0.0
	pit.hoist.open_left = 0.0
	pit.hoist.idle = 0.0
	pit.ore.clear()
