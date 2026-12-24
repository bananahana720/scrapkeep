extends RefCounted

# The one keeper of layered textures: it lets go of them late. Godot 4.7.2 uploads every layer through
# whichever upload worker is free and remembers only the last of them. Freed too early, a texture leaves
# entries behind that name an image the card no longer has, and the graphics driver crashes on them.
# Entries were seen to stay up to 6.2 seconds, and nothing tells the game when they are gone. So a
# texture nobody uses any more stays HOLD_MS longer, and HOLD_FRAMES drawn frames, since a frozen game
# passes nothing on. A load that wants a kept texture again gets it back instead of making a second one.
# So the name says everything a texture is made of (content_name, or a file's checksum), and nobody writes
# into a layered texture once it is made. Terrain3D makes arrays of its own:
# those of its ground looks live as long as the Terrain3DAssets, which hold() keeps; its maps it frees itself.

const HOLD_MS := 30_000
const HOLD_FRAMES := 60
# How much may wait to be let go. Above it the oldest goes early, which `let_go_early` counts.
const MOST_WAITING_BYTES := 256 * 1024 * 1024
# Most imported ones reach materials without passing any script, so the keeper looks for them itself, every frame.
# A script that may drop one before the next frame hands it over with keep(path, texture).
const IMPORTED: Array[String] = [
	"res://assets/textures/surfaces/foundry_ah.webp",
	"res://assets/textures/surfaces/foundry_nr.webp",
	"res://assets/textures/surfaces/mind_ah.webp",
	"res://assets/textures/surfaces/mind_nr.webp",
	"res://assets/textures/surfaces/trough_staves_ah.webp",
	"res://assets/textures/surfaces/trough_staves_nr.webp",
	"res://assets/textures/surfaces/works_ah.webp",
	"res://assets/textures/surfaces/works_nr.webp",
	"res://assets/textures/surfaces/world_one_ah.webp",
	"res://assets/textures/surfaces/world_one_nr.webp",
	"res://assets/textures/surfaces/world_three_ah.webp",
	"res://assets/textures/surfaces/world_three_nr.webp",
	"res://assets/textures/surfaces/world_two_ah.webp",
	"res://assets/textures/surfaces/world_two_nr.webp",
	"res://assets/textures/surfaces/worn_ah.webp",
	"res://assets/textures/surfaces/worn_nr.webp",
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


static var let_go_early := 0

# name -> Kept. Loading tasks put textures in, so everything here happens under the lock.
static var _kept: Dictionary[String, Kept] = {}
static var _lock := Mutex.new()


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
		var file := picture.resource_path if not picture.resource_path.is_empty() else "made at run time %d" % picture.get_instance_id()
		name += ":%s %dx%d %d %s %d" % [file, picture.get_width(), picture.get_height(), picture.get_format(), picture.has_mipmaps(), hash(picture.get_data())]
	return name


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
			name = "%s#%d" % [name, thing.get_instance_id()]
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


static func _step() -> void:
	step(Time.get_ticks_msec(), Engine.get_frames_drawn())


static func step(now_ms: int, frame: int) -> void:
	_lock.lock()
	var unseen := IMPORTED.filter(func(path: String) -> bool: return not _kept.has(path))
	_lock.unlock()
	for path: String in unseen:
		keep(path, ResourceLoader.get_cached_ref(path) as TextureLayered)
	_lock.lock()
	var oldest: Array[String] = []
	for name: String in _kept.keys():
		var each: Kept = _kept[name]
		if not each.only_kept():
			each.waits = false
		elif not each.waits:
			each.waits = true
			each.since_ms = now_ms
			each.since_frame = frame
		elif now_ms - each.since_ms >= HOLD_MS and frame - each.since_frame >= HOLD_FRAMES:
			_kept.erase(name)
			continue
		if each.waits:
			oldest.append(name)
	if _waiting_bytes() > MOST_WAITING_BYTES:
		oldest.sort_custom(func(a: String, b: String) -> bool: return _kept[a].since_ms < _kept[b].since_ms)
		while _waiting_bytes() > MOST_WAITING_BYTES:
			var name: String = oldest.pop_front()
			push_warning("LayeredTextures: %s goes after %d ms, before its time" % [name, now_ms - _kept[name].since_ms])
			_kept.erase(name)
			let_go_early += 1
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
	let_go_early = 0
	_lock.unlock()
