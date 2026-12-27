extends Node3D
## The dust a wall leaves when it drops into the ground: low puffs along the line where it stood, rolling off to both
## sides, and a white splash where water stands. Both are planned and drawn, unseen, while the wall still stands, so
## nothing is made or asked in the moment it drops.

const BlastDust := preload("res://src/world/blast_dust.gd")
const DamGround := preload("res://src/presentation/dam_ground.gd")
const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")

const STEP_M := 1.1
const LOOK_M := 0.7

## This many pictures the clouds are drawn wherever the lens looks, with nothing to see. A picture under a full-screen
## cover does not count: the world is not drawn in it.
const REHEARSED := 30

var _dust := BlastDust.new()
var _splash := BlastDust.new()
var _line := PackedVector3Array()
var _water: DamGround
var _pictures := 0
var _asked := 0
var _drops := false
var _clock := 0.0
var _ends_at := 0.0


## Waits for `works` to take `row` away.
func wait(works: Node3D, row: Dictionary, ground: Callable) -> void:
	_line = foot(row, ground)
	_dust.build_along(self, _line, hash(row["id"]))
	_splash.build_splash_along(self, _line, hash(row["id"]))
	_ends_at = _dust.ends_at()
	_stand_by(true)
	works.sank.connect(func(id: String, seen: bool) -> void:
		if id != row["id"]:
			return
		if seen:
			_drop()
		else:
			queue_free())


## One place a picture, so that nothing is left to ask when the wall drops.
func _get_ready() -> void:
	if _pictures < REHEARSED and not get_viewport().disable_3d:
		_pictures += 1
		if _pictures == REHEARSED:
			_stand_by(false)
	if not _finds_water():
		return
	if is_ready():
		set_process(_pictures < REHEARSED)
	else:
		_ask()


## Whether the water's bed is known along the whole line.
func is_ready() -> bool:
	return _asked == _line.size()


func _finds_water() -> bool:
	if not is_instance_valid(_water):
		_water = get_tree().get_first_node_in_group(DamGround.GROUP) as DamGround
	return _water != null


func _ask() -> void:
	if _water.floods_at(_line[_asked]):
		_dust.mark_bed(_asked)
		_splash.mark_bed(_asked)
	_asked += 1


func _drop() -> void:
	_drops = true
	if _pictures < REHEARSED:
		_stand_by(false)
	var full := _finds_water() and _water.is_full()
	while full and not is_ready():
		_ask()
	_dust.flood(full)
	_splash.flood(full)
	set_process(true)


func _stand_by(everywhere: bool) -> void:
	_dust.stand_by(everywhere)
	_splash.stand_by(everywhere)


## How many puffs of dust and how many of the splash are left to draw.
func puffs() -> Vector2i:
	return Vector2i(_dust.count(), _splash.count())


## Where the ridden face of `row` comes out of the ground, from one end to the other, a point every STEP_M or closer.
static func foot(row: Dictionary, ground: Callable) -> PackedVector3Array:
	var out := PackedVector3Array()
	for frame in PipeSweep.frames(row):
		var at := _comes_out(PipeSweep.section(frame), ground)
		if at == Vector3.INF:
			continue
		if not out.is_empty():
			var last := out[-1]
			var steps := ceili(last.distance_to(at) / STEP_M)
			for k in range(1, steps):
				out.append(_on_ground(last.lerp(at, float(k) / steps), ground))
		out.append(at)
	return out


## From the wall's top down to where it goes into the ground for good, past any heap it only cuts through. The ground may
## rise between two corners of the section, so it is asked for along the way too.
static func _comes_out(line: PackedVector3Array, ground: Callable) -> Vector3:
	var last := Vector3.INF
	var before := line[0].y - float(ground.call(line[0].x, line[0].z))
	for i in range(1, line.size()):
		var steps := maxi(1, ceili(line[i - 1].distance_to(line[i]) / LOOK_M))
		for k in range(1, steps + 1):
			var at := line[i - 1].lerp(line[i], float(k) / steps)
			var over := at.y - float(ground.call(at.x, at.z))
			if before >= 0.0 and over < 0.0:
				last = _on_ground(at.lerp(line[i - 1].lerp(line[i], float(k - 1) / steps), over / (over - before)), ground)
			before = over
	return last


static func _on_ground(at: Vector3, ground: Callable) -> Vector3:
	return Vector3(at.x, float(ground.call(at.x, at.z)), at.z)


func _process(delta: float) -> void:
	if not _drops:
		_get_ready()
		return
	_clock += delta
	_dust.pose(_clock)
	_splash.pose(_clock)
	if _clock >= _ends_at:
		queue_free()
