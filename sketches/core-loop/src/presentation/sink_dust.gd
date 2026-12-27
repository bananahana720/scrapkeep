extends Node3D
## The dust a wall leaves when it drops into the ground: low puffs along the line where it stood, rolling off to both
## sides. It is planned and drawn, unseen, while the wall still stands, so nothing is made in the moment it drops.

const BlastDust := preload("res://src/world/blast_dust.gd")
const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")

var _dust := BlastDust.new()
var _clock := 0.0


## Waits for `works` to take `row` away.
func wait(works: Node3D, row: Dictionary, ground: Callable) -> void:
	_dust.build_along(self, foot(row, ground), hash(row["id"]))
	set_process(false)
	works.sank.connect(func(id: String, seen: bool) -> void:
		if id != row["id"]:
			return
		if seen:
			set_process(true)
		else:
			queue_free())


## Where the ridden face of `row` comes out of the ground, from one end to the other.
static func foot(row: Dictionary, ground: Callable) -> PackedVector3Array:
	var out := PackedVector3Array()
	for frame in PipeSweep.frames(row):
		var line := PipeSweep.section(frame)
		var before := INF
		for i in line.size():
			var over: float = line[i].y - float(ground.call(line[i].x, line[i].z))
			if before != INF and (before < 0.0) != (over < 0.0):
				out.append(line[i - 1].lerp(line[i], before / (before - over)))
				break
			before = over
	return out


func _process(delta: float) -> void:
	_clock += delta
	_dust.pose(_clock)
	if _clock >= _dust.ends_at():
		queue_free()
