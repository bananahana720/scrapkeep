extends RefCounted

# The one keeper of layered textures: it lets go of them late. Godot 4.7.2 uploads every layer through
# whichever upload worker is free and remembers only the last of them. Freed too early, a texture leaves
# entries behind that name an image the card no longer has, and the graphics driver crashes on them.
# Nothing tells the game when the entries are gone. They were seen to stay 7 seconds while the game draws, and
# as long as a frame stands still, 20 seconds in one start. So a texture nobody uses any more stays HOLD_MS
# longer, and HOLD_FRAMES drawn frames on top: neither is enough alone.
# A load that wants a kept texture again gets it back instead of making a second one.
# So the name says everything a texture is made of (content_name, or a file's checksum), and nobody writes
# into a layered texture once it is made. Terrain3D makes arrays of its own:
# those of its ground looks live as long as the Terrain3DAssets, which hold() keeps, and its maps as long as the
# node, which ParkTerrain.rested() sets aside.

const AppShell := preload("res://src/core/app_shell.gd")

const HOLD_MS := 30_000
const HOLD_FRAMES := 60
# More than this may wait only with a warning: letting one go early is what crashes.
const WAITING_BYTES_EXPECTED := 256 * 1024 * 1024
# Never let go. Scripts and materials name these inside themselves (lint L63), so a pool thread that reads one of those
# must find them loaded: game.gd asks for them first.
const WHOLE_RUN: Array[String] = [
	"res://assets/textures/surfaces/trough_staves_ah.webp",
	"res://assets/textures/surfaces/trough_staves_nr.webp",
	"res://assets/textures/surfaces/works_ah.webp",
	"res://assets/textures/surfaces/works_nr.webp",
]


class Kept:
	var thing: RefCounted
	var bytes := 0
	var waits := false
	var since_ms := 0
	var since_frame := 0

	# Asked in here, because a read from outside holds a reference of its own while it counts.
	func only_kept() -> bool:
		return thing.get_reference_count() == 1


# How often more waited than expected, and the most that ever did.
static var times_over := 0
static var most_waiting := 0

# name -> Kept. Loading tasks put textures in, so everything here happens under the lock.
static var _kept: Dictionary[String, Kept] = {}
static var _lock := Mutex.new()
static var _waited := 0
# Counts whatever needs a name of its own, and what each picture without a file got. Under the lock too.
static var _serial := 0
static var _nameless: Dictionary[int, int] = {}


# Main thread, once per run or before the first texture: looks after what is kept, frame by frame.
static func watch() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if not is_instance_valid(tree) or tree.process_frame.is_connected(_step):
		return
	tree.process_frame.connect(_step)


# A name for whatever is made of these pictures: the same only for the same files, sizes, formats and pixels.
# hash() reads 144 MB in a few hundredths of a second. A SHA-256 took longer than making the texture again.
# Its 32 bits are enough because a file keeps its content in a built game. A picture without a file has a name of its own.
static func content_name(kind: String, pictures: Array) -> String:
	var name := kind
	for picture: Image in pictures:
		var file := picture.resource_path if not picture.resource_path.is_empty() else "made at run time %d" % _serial_of(picture)
		name += ":%s %dx%d %d %s %d" % [file, picture.get_width(), picture.get_height(), picture.get_format(), picture.has_mipmaps(), hash(picture.get_data())]
	return name


# The same picture keeps its number for as long as the game runs.
static func _serial_of(picture: Image) -> int:
	_lock.lock()
	if not _nameless.has(picture.get_instance_id()):
		_serial += 1
		_nameless[picture.get_instance_id()] = _serial
	var serial := _nameless[picture.get_instance_id()]
	_lock.unlock()
	return serial


# The kept texture of that name, or null. Any thread.
static func again(name: String) -> TextureLayered:
	_lock.lock()
	var found: Kept = _kept.get(name)
	var texture: TextureLayered = null
	if is_instance_valid(found):
		texture = found.thing as TextureLayered
		found.waits = false
	_lock.unlock()
	return texture


# Every layered texture the game makes comes here once, under a name that says what is in it. Any thread.
static func keep(name: String, texture: TextureLayered) -> void:
	if not is_instance_valid(texture):
		return
	_put(name, texture, bytes_of(texture))


# The same wait for something that owns layered textures and frees them when it goes. It is never handed back. Any thread.
static func hold(owner: RefCounted, bytes: int) -> void:
	_put("held", owner, bytes)


static func _put(name: String, thing: RefCounted, bytes: int) -> void:
	var fresh := Kept.new()
	fresh.thing = thing
	fresh.bytes = bytes
	_lock.lock()
	if not _has(thing):
		# Two loads may have made the same one at once. The first keeps the name, the other waits beside it.
		if _kept.has(name):
			_serial += 1
			name = "%s#%d" % [name, _serial]
		_kept[name] = fresh
	_lock.unlock()


# Under any name: two entries for one thing would each count as its user, and it would never go.
static func _has(thing: RefCounted) -> bool:
	for each: Kept in _kept.values():
		if each.thing.get_instance_id() == thing.get_instance_id():
			return true
	return false


static func waiting_bytes() -> int:
	_lock.lock()
	var sum := _waiting_bytes()
	_lock.unlock()
	return sum


static func bytes_of(texture: TextureLayered) -> int:
	return texture.get_layers() * size_on_card(texture.get_width(), texture.get_height(), texture.get_format(), texture.has_mipmaps())


# Every format can make a square of 4 by 4, compressed or not.
static func size_on_card(width: int, height: int, format: Image.Format, mipmaps: bool) -> int:
	var square := Image.create_empty(4, 4, false, format).get_data_size()
	var bytes := width * height * square >> 4
	return bytes + (floori(bytes / 3.0) if mipmaps else 0)


# Milliseconds and drawn frames: the card waits for both. Without a window nothing is ever drawn and there is no card, so
# there every step of the game counts. Otherwise a long test would keep the ground of every park it has been to.
static func now() -> Vector2i:
	return Vector2i(Time.get_ticks_msec(), Engine.get_process_frames() if AppShell.headless() else Engine.get_frames_drawn())


static func is_over(since: Vector2i) -> bool:
	var gone := now() - since
	return gone.x >= HOLD_MS and gone.y >= HOLD_FRAMES


static func _step() -> void:
	step(now().x, now().y)


static func step(now_ms: int, frame: int) -> void:
	_lock.lock()
	for name: String in _kept.keys():
		if name in WHOLE_RUN:
			continue
		var each: Kept = _kept[name]
		if not each.only_kept():
			each.waits = false
		elif not each.waits:
			each.waits = true
			each.since_ms = now_ms
			each.since_frame = frame
		elif now_ms - each.since_ms >= HOLD_MS and frame - each.since_frame >= HOLD_FRAMES:
			_kept.erase(name)
	var waiting := _waiting_bytes()
	if waiting > WAITING_BYTES_EXPECTED and _waited <= WAITING_BYTES_EXPECTED:
		times_over += 1
		push_warning("LayeredTextures: %d MB wait to be let go" % (waiting >> 20))
	_waited = waiting
	most_waiting = maxi(most_waiting, waiting)
	_lock.unlock()


static func _waiting_bytes() -> int:
	var sum := 0
	for each: Kept in _kept.values():
		if each.waits:
			sum += each.bytes
	return sum


static func reset_for_tests() -> void:
	_reset()


static func _reset() -> void:
	_lock.lock()
	_kept.clear()
	_nameless.clear()
	_serial = 0
	times_over = 0
	most_waiting = 0
	_waited = 0
	_lock.unlock()
