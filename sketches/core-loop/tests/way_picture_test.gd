extends SceneTree

const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")
const WayPicture := preload("res://src/ui/way_picture.gd")

# The picture of how a Warden is broken comes once in a fight, with the moment it speaks of, such as the lamps that count.
# It never lies over the ball, the machine, its gate or a red warning, not beside anything else to read, and goes when the
# player does what it shows or has broken a piece.
# Plants, each must turn this red: --plant-deaf (it hears of no broken piece), --plant-late (the lamps count without a word),
# --plant-blind (nobody says that the ball is on its way), --plant-chatty (nobody says that something else is up),
# --plant-standing (the ball in the picture stands).

const RATES := [60, 90, 120]
const SCREENS := [Vector2(1280, 720), Vector2(1600, 900), Vector2(2560, 1440)]
const BALL := Vector3(0.0, 1.0, 0.0)


class Warden extends Node3D:
	var broken := 0
	var deaf := false
	var mount_driver = null

	func chunks_lost() -> int:
		return 0 if deaf else broken

	func family_point_at() -> Vector3:
		return global_position


# What the first Warden says of its fight.
class Wave:
	var from := INF
	var now := 0.0
	var coming := false

	func plate_reading(_warden) -> Dictionary:
		var args := OS.get_cmdline_user_args()
		return {"counts": now >= from and not "--plant-late" in args, "coming": coming and not "--plant-blind" in args, "gate": Vector3(9.0, 8.0, -70.0)}


class Flat:
	func height(_x: float, _z: float) -> float:
		return 0.0


var _t := T.new("way_picture_test")
var _cam: Camera3D
var _sign: WayPicture
var _warden: Warden
var _taken: Array[Rect2] = []
var _busy := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1600, 900)
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_cam)
	_cam.global_position = Vector3(0.0, 5.0, 9.0)
	_cam.look_at(Vector3(0.0, 3.0, -10.0))
	_sign = WayPicture.new()
	root.add_child(_sign)
	for rate: int in RATES:
		_clock(1.0 / rate)
	_waves()
	_rolls()
	_places()
	_nothing_to_say()
	quit(_t.verdict())


func _begin(head := "dam") -> void:
	_sign.step(0.0, null, _cam, Rect2(), _others, false)
	if _warden != null:
		_warden.free()
	_warden = Warden.new()
	_warden.deaf = "--plant-deaf" in OS.get_cmdline_user_args()
	_warden.set_meta(WayPicture.META, head)
	root.add_child(_warden)
	_warden.global_position = Vector3(0.0, 14.0, -45.0)
	_taken.clear()
	_busy = false
	_warden.mount_driver = Wave.new()
	_warden.mount_driver.from = 0.0


func _ball() -> Rect2:
	return Rect2(_cam.unproject_position(BALL), Vector2.ZERO).grow(90.0)


func _others() -> Array[Rect2]:
	return _taken


func _step(delta: float) -> void:
	if _warden != null and _warden.mount_driver != null:
		_warden.mount_driver.now += delta
	_sign.step(delta, _warden, _cam, _ball(), _others, _busy and not "--plant-chatty" in OS.get_cmdline_user_args())


# Seconds until it is there, or gone, or -1 when that does not happen in time.
func _until(there: bool, delta: float, most := 90.0) -> float:
	var steps := 0
	while _sign.shown() != there:
		if steps * delta > most:
			return -1.0
		_step(delta)
		steps += 1
	return steps * delta


func _clock(delta: float) -> void:
	_sign.size = Vector2(root.size)
	var close := delta * 1.5
	_begin()
	_warden.mount_driver.from = 3.5
	_t.near("it comes with the first count", _until(true, delta), 3.5, close)
	var stood := _until(false, delta)
	_t.near("it stands for three seconds", stood, WayPicture.SHOWN_S, close)
	_t.check("and never longer than four", stood <= 4.0)
	_t.eq("it comes once in a fight", _until(true, delta, 120.0), -1.0)
	_begin()
	_t.near("the next fight has it again", _until(true, delta), 0.0, close)
	_warden.broken = 1
	_step(delta)
	_t.check("a broken piece takes it away", not _sign.shown())
	_t.eq("for the rest of the fight", _until(true, delta, 120.0), -1.0)


func _waves() -> void:
	_sign.size = Vector2(root.size)
	_begin()
	_warden.mount_driver.coming = true
	_t.eq("it does not come to a ball that rolls at the gate", _until(true, 0.05, 10.0), -1.0)
	_warden.mount_driver.coming = false
	_until(true, 0.05)
	_warden.mount_driver.coming = true
	_step(0.05)
	_t.check("and goes when the ball sets off", not _sign.shown())
	_warden.mount_driver.coming = false
	_t.eq("for the rest of the fight", _until(true, 0.05, 60.0), -1.0)
	_begin()
	_busy = true
	_t.eq("while something else is up to be read it waits", _until(true, 0.05, 20.0), -1.0)
	_busy = false
	_t.near("then it comes", _until(true, 0.05), 0.0, 0.11)
	_busy = true
	_step(0.05)
	_t.check("and makes way for the next card", not _sign.shown())


func _places() -> void:
	for screen: Vector2 in SCREENS:
		_sign.size = screen
		_begin()
		_until(true, 0.05)
		var box := _sign.rect()
		_t.check("it is whole on the screen", Rect2(Vector2.ZERO, screen).encloses(box), "%s in %s" % [box, screen])
	_sign.size = Vector2(root.size)
	_begin()
	_until(true, 0.05)
	var first := _sign.rect()
	_t.check("clear of the ball", not first.intersects(_ball()), str(first))
	var gate := _cam.unproject_position(_warden.mount_driver.plate_reading(_warden).gate)
	_t.check("and of the gate", not first.has_point(gate), "%s gate %s" % [first, gate])
	_t.check("and of the machine", not first.has_point(_cam.unproject_position(_warden.global_position)), str(first))

	_begin()
	_taken.append(first)
	_until(true, 0.05)
	_t.check("a plate in its place sends it elsewhere", _sign.shown() and not _sign.rect().intersects(first), str(_sign.rect()))

	_begin()
	var under := _ground(first.get_center() + Vector2(0.0, first.size.y * 0.4))
	var red := Telegraph.lane(root, Flat.new(), Threat.Type.LANE, under, Vector3.RIGHT, 12.0, 5.0)
	_until(true, 0.05)
	_t.check("a red strip there does too", _sign.shown() and _sign.rect() != first, "%s strip %s" % [_sign.rect(), under])
	red.free()

	_begin()
	_taken.append(Rect2(0.0, 0.0, _sign.size.x, _sign.size.y * 0.55))
	_until(true, 0.05)
	_t.check("with the whole upper half taken there is still a place", _sign.shown())

	_begin()
	_taken.append(Rect2(Vector2.ZERO, _sign.size))
	_t.eq("with no free place it waits", _until(true, 0.05), -1.0)
	_taken.clear()
	_step(0.05)
	_t.check("and comes as soon as there is one", _sign.shown())
	_taken.append(_sign.rect())
	_step(0.05)
	_t.check("what comes under it sends it away", not _sign.shown())
	_t.check("nobody has read it, so it comes again at once", _until(true, 0.05, 1.0) >= 0.0)
	_t.check("in another place", not _sign.rect().intersects(_taken[0]), str(_sign.rect()))
	for i in ceili(WayPicture.READ_S / 0.05):
		_step(0.05)
	_taken.clear()
	_taken.append(_sign.rect())
	_step(0.05)
	_taken.clear()
	_t.eq("read and then pushed away, it does not come back", _until(true, 0.05), -1.0)


func _ground(at: Vector2) -> Vector3:
	var from := _cam.project_ray_origin(at)
	var way := _cam.project_ray_normal(at)
	return from + way * (-from.y / way.y) if way.y < -0.01 else from + way * 40.0


# The picture may not read as "stand and wait": its ball never stands, and ends higher and further on than it began.
func _rolls() -> void:
	var path: Array = WayPicture.PICTURES.dam.path
	var stood := 0
	var last := WayPicture.rolled(path, 0.0).origin
	var first := last
	for i in range(1, 29):
		var here := WayPicture.rolled(path, 0.0 if "--plant-standing" in OS.get_cmdline_user_args() else i / 28.0).origin
		stood += int(here.x - last.x < 0.5)
		last = here
	_t.eq("the ball in the picture never stands", stood, 0)
	_t.check("and rolls up", last.y < first.y - 40.0, "%s to %s" % [first, last])
	_t.check("it rolls more than once while the picture is there", WayPicture.SHOWN_S > 2.0 * WayPicture.ROLLS_S)


func _nothing_to_say() -> void:
	_begin("reactor")
	_t.eq("a Warden without a picture shows none", _until(true, 0.1), -1.0)
	_begin()
	_until(true, 0.05)
	_sign.step(0.05, null, _cam, _ball(), _others, false)
	_t.check("the end of the fight takes it away", not _sign.shown())
	_warden.free()
