extends Node3D

# Somebody just out of a cage, drawn: their own body, moved by freed_run.gd, and the one thing each of them does. The
# things in their hands are far too big for real life, so they read from 13 m away. A person without a row here cheers.

const FreedRun := preload("res://src/presentation/freed_run.gd")
const PlainShapes := preload("res://src/presentation/plain_shapes.gd")

const BRASS := Color(0.85, 0.66, 0.3)
const STEEL := Color(0.72, 0.75, 0.78)
const ENAMEL := Color(0.95, 0.93, 0.86)
const ROPE := Color(0.93, 0.80, 0.52)
const TEA := Color(0.55, 0.3, 0.14)
const COPPER := Color(0.78, 0.42, 0.24)
const BUTTON := Color(0.35, 0.78, 0.95)
# ear: how far they turn off the ball, to listen to it instead of looking.
const PEOPLE := {
	"tarn": {"holds": "cup", "paw": true, "does": "hold_up"},
	"rivet": {"holds": "key", "does": "toss", "ear": 1.2},
	"kest": {"does": "hover"},
	"tally": {"holds": "padlock", "hugs": true, "throws": "button", "does": "toss"},
	"patch": {"holds": "kettle", "hugs": true, "does": "hold_up"},
	"dam_judge": {"holds": "plate", "does": "hold_up"},
	"pit_diner": {"holds": "spoon", "does": "wave"},
	"rope_hand": {"holds": "rope", "does": "haul"},
}
# The number on the plate, by the line they say. A line without one leaves the plate blank.
const MARKS := {"dam_judge.freed.1": "9", "dam_judge.freed.2": "4", "dam_judge.freed.3": "7"}
const INK := Color(0.1, 0.12, 0.16)
const RUN_CLIPS := ["move", "idle_loop"]
# Pilots have a cheer. The others keep running on the spot and jump for joy.
const ACT_CLIPS := ["big_cheer", "move", "idle_loop"]
const JOY_M := 0.45
const STRIDE := 13.0
const THROWN_G := 16.0

var run := FreedRun.new()
var who := ""

var _row := {}
var _body: Node3D
var _animator: AnimationPlayer
var _tall := 1.0
var _feet := 0.0
var _held: Node3D
var _thrown: Node3D
var _throw_v := Vector3.ZERO
var _threw := false
var _clip := ""
var _t := 0.0


func setup(body: Node3D, animator: AnimationPlayer, person: String, ball: Vector3, velocity: Vector3, ground: Callable, look := Vector3.ZERO) -> void:
	who = person
	_row = PEOPLE.get(person, {})
	_animator = animator
	_body = body
	var at := body.global_position
	if body.get_parent() != null:
		body.get_parent().remove_child(body)
	add_child(body)
	var span := PlainShapes.span(body)
	_feet = -span.x * body.scale.y
	_tall = (span.y - span.x) * body.scale.y
	run.setup(at - Vector3.UP * _feet, ball, velocity, ground, look)
	if _row.has("holds"):
		_held = _thing(_row["holds"])
		add_child(_held)
	if _row.has("throws"):
		_thrown = _thing(_row["throws"])
		_thrown.visible = false
		add_child(_thrown)
	_draw()


func step(dt: float, ball: Vector3, velocity: Vector3) -> void:
	_t += dt
	run.step(dt, ball, velocity)
	if _threw and is_instance_valid(_thrown):
		_throw_v.y -= THROWN_G * dt
		_thrown.position += _throw_v * dt
		_thrown.rotate_object_local(Vector3.RIGHT, 9.0 * dt)
	_draw()


# The id of the line they are saying, "" for none.
func says(line: String) -> void:
	if _held == null or not MARKS.has(line):
		return
	for face: float in [1.0, -1.0]:
		var digit := Label3D.new()
		digit.text = MARKS[line]
		digit.font_size = 160
		digit.pixel_size = 0.0036
		digit.outline_size = 0
		digit.modulate = INK
		digit.double_sided = false
		digit.position.z = 0.045 * face
		digit.rotation.y = 0.0 if face > 0.0 else PI
		_held.add_child(digit)


func over() -> bool:
	return run.state == FreedRun.GONE


# On their feet and in the picture, so that somebody saw who it was.
func seen_by(camera: Camera3D) -> bool:
	return camera != null and run.state == FreedRun.RUN and camera.is_position_in_frustum(global_position + Vector3.UP * _tall * 0.5)


func _draw() -> void:
	position = run.pos
	var act := run.act if run.act > 0.0 and run.act < 1.0 else 0.0
	var pulse := sin(PI * act)
	var ear := float(_row.get("ear", 0.0)) if run.state == FreedRun.RUN and run.act < 1.0 else 0.0
	rotation.y = run.yaw + ear * run.side
	var pace := Vector2(run.vel.x, run.vel.z).length()
	var bob := absf(sin(_t * STRIDE)) * clampf(pace / 10.0, 0.0, 1.0) * 0.22 if run.state != FreedRun.FLUNG else 0.0
	var does := String(_row.get("does", ""))
	var lean := 0.0
	if does == "hover":
		bob = lerpf(bob, 1.7, pulse)
	elif does == "haul":
		lean = -0.6 * pulse
	elif does in ["hold_up", "wave"]:
		bob = maxf(bob, JOY_M * absf(sin(TAU * act)))
	var turned := Basis(Vector3.RIGHT, run.spin + lean) * Basis(Vector3.BACK, sin(_t * STRIDE) * 0.13 * (1.0 - pulse))
	var middle := Vector3.UP * _tall * 0.5
	_body.transform = Transform3D(turned * Basis(Vector3.UP, PI).scaled(_body.scale), turned * (Vector3.UP * _feet - middle) + middle + Vector3.UP * bob)
	_play(ACT_CLIPS if act > 0.0 else RUN_CLIPS)
	_hold(does, act, bob)


func _play(clips: Array) -> void:
	if _animator == null:
		return
	for clip: String in clips:
		if _animator.has_animation(clip):
			if clip != _clip:
				_clip = clip
				_animator.play(clip, 0.12)
			return


func _hold(does: String, act: float, bob: float) -> void:
	var over_head := Vector3(0.0, _tall + 0.45 + bob, 0.0)
	if does == "toss" and act > 0.3 and not _threw:
		_threw = true
		if _thrown == null:
			_thrown = _held
			_held = null
		else:
			_thrown.position = Vector3(0.4, _tall * 0.7, 0.2)
			_thrown.visible = true
		_thrown.reparent(get_parent())
		var out := Vector3(run.vel.x, 0.0, run.vel.z).cross(Vector3.UP).normalized() * run.side
		_throw_v = Vector3(run.vel.x, 0.0, run.vel.z) * 0.8 + out * 4.0 + Vector3.UP * 10.0
	if _held == null:
		return
	_held.visible = run.state != FreedRun.FLUNG or does == "wave"
	if _row.get("hugs", false):
		_held.position = Vector3(-0.1, _tall * 0.5 + bob, 0.42)
	elif _row.get("paw", false):
		_held.position = Vector3(0.75, _tall * (0.6 + 0.5 * sin(PI * act)) + bob, 0.35)
	elif does == "haul":
		# Nothing holds at the other end: the loose rope flies up, and the arms with it.
		var loose := clampf((act - 0.45) / 0.55, 0.0, 1.0)
		_held.position = Vector3(0.0, _tall * 0.55 + bob + sin(PI * loose) * 1.5, 0.5 - loose * 0.9)
		_held.rotation.x = PI * 0.5 - loose * 4.0
	elif does == "wave":
		_held.position = over_head + Vector3(0.35, -0.2, 0.0)
		_held.rotation.z = -0.25 + sin(act * TAU * 2.0) * 0.7
	else:
		_held.position = over_head


func _exit_tree() -> void:
	if is_instance_valid(_thrown) and _thrown.get_parent() != self:
		_thrown.queue_free()


static func _thing(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = kind.capitalize()
	match kind:
		"key":
			root.add_child(PlainShapes.piece(PlainShapes.ring(0.09, 0.19), BRASS, Vector3(0.0, 0.2, 0.0), Vector3(PI * 0.5, 0.0, 0.0)))
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.045, 0.42), BRASS, Vector3(0.0, -0.18, 0.0)))
			root.add_child(PlainShapes.piece(PlainShapes.box(0.17, 0.07, 0.06), BRASS, Vector3(0.1, -0.34, 0.0)))
			root.add_child(PlainShapes.piece(PlainShapes.box(0.13, 0.06, 0.06), BRASS, Vector3(0.08, -0.22, 0.0)))
		"padlock":
			root.add_child(PlainShapes.piece(PlainShapes.box(0.5, 0.4, 0.2), BRASS, Vector3(0.0, -0.1, 0.0)))
			root.add_child(PlainShapes.piece(PlainShapes.ring(0.13, 0.21), STEEL, Vector3(0.0, 0.12, 0.0), Vector3(PI * 0.5, 0.0, 0.0)))
		"plate":
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.35, 0.05), BRASS, Vector3.ZERO, Vector3(PI * 0.5, 0.0, 0.0)))
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.29, 0.07), ENAMEL, Vector3.ZERO, Vector3(PI * 0.5, 0.0, 0.0)))
		"spoon":
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.03, 0.42), STEEL, Vector3(0.0, -0.1, 0.0)))
			var bowl := SphereMesh.new()
			bowl.radius = 0.13
			bowl.height = 0.32
			root.add_child(PlainShapes.piece(bowl, STEEL, Vector3(0.0, 0.22, 0.0)))
		"rope":
			for i in 7:
				root.add_child(PlainShapes.piece(PlainShapes.rod(0.075, 0.24), ROPE, Vector3(sin(i * 1.1) * 0.09, i * 0.2 - 0.6, 0.0), Vector3(0.0, 0.0, -cos(i * 1.1) * 0.45)))
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.14, 0.2), ROPE, Vector3(0.0, 0.85, 0.0)))
		"cup":
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.26, 0.4), ENAMEL, Vector3.ZERO))
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.22, 0.02), TEA, Vector3(0.0, 0.2, 0.0)))
			root.add_child(PlainShapes.piece(PlainShapes.ring(0.1, 0.17), ENAMEL, Vector3(0.3, 0.02, 0.0), Vector3(PI * 0.5, 0.0, 0.0)))
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.4, 0.04), ENAMEL, Vector3(0.0, -0.22, 0.0)))
		"kettle":
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.3, 0.34), COPPER, Vector3.ZERO))
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.2, 0.1), COPPER, Vector3(0.0, 0.2, 0.0)))
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.05, 0.1), ENAMEL, Vector3(0.0, 0.28, 0.0)))
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.06, 0.32), COPPER, Vector3(0.36, 0.08, 0.0), Vector3(0.0, 0.0, -0.9)))
			root.add_child(PlainShapes.piece(PlainShapes.ring(0.2, 0.26), STEEL, Vector3(0.0, 0.26, 0.0), Vector3(PI * 0.5, 0.0, 0.0)))
		"button":
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.16, 0.06), BUTTON, Vector3.ZERO))
	return root
