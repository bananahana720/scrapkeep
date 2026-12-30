extends SceneTree

const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const WayPicture := preload("res://src/ui/way_picture.gd")
const MissSign := preload("res://src/ui/miss_sign.gd")

# The picture of how a Warden is broken comes only to a player who does not find out alone, never
# lies over the ball, the machine or a red warning, and stops for good once the last piece is off.
# `-- --plant-deaf` hides the broken pieces from it and must turn this red.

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


# The first Warden's word for "the wave is up", for a stretch of the seconds since it was made.
class Wave:
	var from := INF
	var now := 0.0

	func plate_reading(_warden) -> Dictionary:
		return {"open": now >= from}


class Flat:
	func height(_x: float, _z: float) -> float:
		return 0.0


var _t := T.new("way_picture_test")
var _cam: Camera3D
var _sign: WayPicture
var _warden: Warden
var _taken: Array[Rect2] = []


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
	_places()
	_nothing_to_say()
	_newcomers()
	_miss_steps_aside()
	quit(_t.verdict())


func _begin(head := "dam") -> void:
	_sign.step(0.0, null, _cam, Rect2(), _others)
	if _warden != null:
		_warden.free()
	_warden = Warden.new()
	_warden.deaf = "--plant-deaf" in OS.get_cmdline_user_args()
	_warden.set_meta(WayPicture.META, head)
	root.add_child(_warden)
	_warden.global_position = Vector3(0.0, 14.0, -45.0)
	_taken.clear()


func _ball() -> Rect2:
	return Rect2(_cam.unproject_position(BALL), Vector2.ZERO).grow(90.0)


func _others() -> Array[Rect2]:
	return _taken


func _step(delta: float) -> void:
	if _warden.mount_driver != null:
		_warden.mount_driver.now += delta
	_sign.step(delta, _warden, _cam, _ball(), _others)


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
	_begin()
	var close := delta * 1.5
	_t.near("the first comes after fifteen seconds", _until(true, delta), 15.0, close)
	_t.near("it stands for three", _until(false, delta), 3.0, close)
	_t.near("the next comes after twenty five", _until(true, delta), 25.0, close)
	_step(1.0)
	_warden.broken = 1
	_step(delta)
	_t.check("a broken piece takes it away", not _sign.shown())
	_t.near("and then it leaves forty seconds to find out alone", _until(true, delta) + delta, 40.0, close)
	_until(false, delta)
	_warden.broken = 2
	_step(delta)
	@warning_ignore("return_value_discarded")
	_t.near("the last piece has a picture of its own, after forty seconds again", _until(true, delta) + delta, 40.0, close)
	_warden.broken = 3
	_step(delta)
	@warning_ignore("return_value_discarded")
	_t.eq("after the last piece none comes again", _until(true, delta, 300.0), -1.0)


func _waves() -> void:
	_sign.size = Vector2(root.size)
	for row in [[0.0, 15.0, "with the wave up it comes at once"], [18.0, 18.0, "it waits for the next wave"], [INF, 21.0, "but not longer than six seconds"]]:
		_begin()
		_warden.mount_driver = Wave.new()
		_warden.mount_driver.from = row[0]
		_t.near(row[2], _until(true, 0.05), row[1], 0.11)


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
	_t.check("and of the machine", not first.has_point(_cam.unproject_position(_warden.global_position)), str(first))

	var plain := Node3D.new()
	root.add_child(plain)
	plain.global_position = _warden.global_position
	_t.eq("a machine without a point of its own to strike has its place too", WayPicture.machine_box(plain, _cam), WayPicture.machine_box(_warden, _cam))
	plain.free()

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
	var place := _sign.rect()
	_taken.append(place)
	var stood := 0.05
	while _sign.shown() and _sign.rect() == place and stood < 2.0:
		_step(0.05)
		stood += 0.05
	@warning_ignore("return_value_discarded")
	_t.check("what comes under it sends it to another place, without a break", _sign.shown() and not _sign.rect().intersects(place), str(_sign.rect()))
	@warning_ignore("return_value_discarded")
	_t.near("and not before it stood there for a moment", stood, WayPicture.STAY_S, 0.11)
	@warning_ignore("return_value_discarded")
	_t.near("its time runs on", _until(false, 0.05) + stood, WayPicture.SHOWN_S, 0.16)
	var all := Rect2(Vector2.ZERO, _sign.size)
	_taken.clear()
	@warning_ignore("return_value_discarded")
	_until(true, 0.05)
	for i in 20:
		_step(0.05)
	_taken.append(all)
	_step(0.05)
	@warning_ignore("return_value_discarded")
	_t.check("with no free place left it goes", not _sign.shown())
	_taken.clear()
	_t.check("nobody has read it, so it comes again at once", _until(true, 0.05, 1.0) >= 0.0)
	@warning_ignore("return_value_discarded")
	_t.near("for the rest of its time", _until(false, 0.05), WayPicture.READ_S, 0.11)
	_until(true, 0.05)
	for i in ceili(WayPicture.READ_S / 0.05) + 1:
		_step(0.05)
	_taken.append(all)
	_step(0.05)
	@warning_ignore("return_value_discarded")
	_t.check("read, it goes as well", not _sign.shown())
	_taken.clear()
	@warning_ignore("return_value_discarded")
	_t.near("and takes its usual rest", _until(true, 0.05), WayPicture.AGAIN_S, 0.11)


# Who never broke two pieces gets it as the fight begins, wave or not, and has longer to read it.
func _newcomers() -> void:
	var known: Array[String] = []
	_sign.knows = func(picture: String) -> bool: return picture in known
	_sign.learned.connect(func(picture: String): known.append(picture))
	_sign.size = Vector2(root.size)
	_begin()
	_warden.mount_driver = Wave.new()
	_t.near("a newcomer gets it as the fight begins, without waiting for the wave", _until(true, 0.05), WayPicture.NEW_FIRST_S, 0.11)
	_t.near("and it stands for five seconds", _until(false, 0.05), WayPicture.NEW_SHOWN_S, 0.11)
	_warden.mount_driver = null
	_t.near("after that it comes as to everybody", _until(true, 0.05), WayPicture.AGAIN_S, 0.11)
	_t.near("and stands for three", _until(false, 0.05), WayPicture.SHOWN_S, 0.11)
	_warden.broken = 2
	_step(0.05)
	_t.eq("two pieces and it is learned, once", known, ["dam"])
	@warning_ignore("return_value_discarded")
	_t.near("the last third is new again: its own picture comes at once", _until(true, 0.05), WayPicture.NEW_LAST_S, 0.11)
	@warning_ignore("return_value_discarded")
	_t.near("and stands for five seconds too", _until(false, 0.05), WayPicture.NEW_SHOWN_S, 0.11)
	@warning_ignore("return_value_discarded")
	_t.eq("two pieces alone do not teach the last third", known, ["dam"])
	# As in the game: he is freed with his last piece, and the fall itself is told.
	_warden.free()
	_sign.fell()
	@warning_ignore("return_value_discarded")
	_t.eq("his fall does", known, ["dam", "dam_last"])
	_warden = null
	_begin()
	_t.near("in the next fight it waits its fifteen seconds", _until(true, 0.05), WayPicture.FIRST_S, 0.11)
	_sign.knows = Callable()


class Misses extends RefCounted:
	var told := 0
	var why := "early"

	func last_miss() -> Dictionary:
		return {"why": why, "told": told}


# The sign of a miss is put beside the drum. When the drum comes under it, it goes to a free place and stays there.
func _miss_steps_aside() -> void:
	var plate := MissSign.new()
	root.add_child(plate)
	plate.size = Vector2(1280.0, 720.0)
	var misses := Misses.new()
	_warden.mount_driver = misses
	var none := func() -> Array[Rect2]: return []
	var warning := [Rect2()]
	var red := func(box: Rect2) -> bool: return warning[0].intersects(box)
	var ball := Rect2(600.0, 400.0, 80.0, 80.0)
	var drum := Rect2(560.0, 60.0, 160.0, 160.0)
	plate.step(0.1, _warden, drum, ball, none, red)
	misses.told = 1
	plate.step(0.1, _warden, drum, ball, none, red)
	var first: Rect2 = plate.rect()
	_t.check("a miss puts its plate up", first.has_area())
	drum = Rect2(first.position, drum.size)
	plate.step(0.1, _warden, drum, ball, none, red)
	_t.eq("it keeps its place for a moment", plate.rect(), first)
	for i in 5:
		plate.step(0.1, _warden, drum, ball, none, red)
	var second: Rect2 = plate.rect()
	_t.check("then it steps aside from the drum", second.has_area() and not second.intersects(drum) and not second.intersects(ball), str(second))
	for i in 5:
		plate.step(0.1, _warden, drum, ball, none, red)
	_t.eq("and stands still there", plate.rect(), second)
	warning[0] = second
	for i in 2:
		plate.step(0.1, _warden, drum, ball, none, red)
	var third: Rect2 = plate.rect()
	_t.check("a red warning under it sends it on", third.has_area() and not third.intersects(second), str(third))
	misses.told = 2
	warning[0] = Rect2(Vector2.ZERO, plate.size)
	plate.step(0.1, _warden, drum, ball, none, red)
	_t.check("with red everywhere there is none", not plate.shown())
	warning[0] = Rect2()
	plate.step(0.1, _warden, drum, ball, none, red)
	_t.check("it waits a moment for a free place", plate.shown())
	warning[0] = Rect2(Vector2.ZERO, plate.size)
	misses.told = 3
	for i in 12:
		plate.step(0.1, _warden, drum, ball, none, red)
	warning[0] = Rect2()
	plate.step(0.1, _warden, drum, ball, none, red)
	_t.check("but not for ever", not plate.shown())
	misses.told = 4
	plate.step(0.1, _warden, drum, ball, none, red)
	_t.check("it is back with the next miss", plate.shown())
	misses.why = ""
	plate.step(0.1, _warden, drum, ball, none, red)
	_t.check("a blow that counts takes it away", not plate.shown())
	_warden.mount_driver = null
	plate.queue_free()
	for key: String in MissSign.WORDS:
		var wide := UiFonts.bold().get_string_size(MissSign.WORDS[key], HORIZONTAL_ALIGNMENT_LEFT, -1, MissSign.FONT).x
		@warning_ignore("return_value_discarded")
		_t.check("there is room for \"%s\"" % MissSign.WORDS[key], wide <= MissSign.BOX.x - MissSign.ICON - 3.0 * MissSign.PAD, str(wide))


func _ground(at: Vector2) -> Vector3:
	var from := _cam.project_ray_origin(at)
	var way := _cam.project_ray_normal(at)
	return from + way * (-from.y / way.y) if way.y < -0.01 else from + way * 40.0


func _nothing_to_say() -> void:
	_begin("reactor")
	_t.eq("a Warden without a picture shows none", _until(true, 0.1), -1.0)
	_begin()
	_until(true, 0.05)
	_sign.step(0.05, null, _cam, _ball(), _others)
	_t.check("the end of the fight takes it away", not _sign.shown())
	_begin()
	_until(true, 0.05)
	_warden.free()
	_sign.step(0.05, null, _cam, _ball(), _others)
	_t.check("also when he is freed with it", not _sign.shown())
	_warden = null
