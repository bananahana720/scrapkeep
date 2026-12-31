# smoke: timeout=60s
extends SceneTree
# guards: src/presentation/hall_light.gd src/presentation/pipe_look.gd assets/shaders/works_hall.gdshaderinc
# The closed hall in the Dam has its own light, without a ReflectionProbe: one that is drawn anywhere makes the engine
# ask the driver for one more pipeline of every surface in the game.
# Planted: a ReflectionProbe.new() in any script of the game -> FAIL on "no part of the game draws a ReflectionProbe".

const HallLight := preload("res://src/presentation/hall_light.gd")
const T := preload("res://tests/support/t.gd")
const ROOM := AABB(Vector3(100.0, 0.0, 480.0), Vector3(40.0, 18.0, 70.0))

var _t := T.new("hall_light_test")


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("return_value_discarded")


func _run() -> void:
	var probes: Array[String] = []
	_find("res://src", probes)
	_find("res://assets", probes)
	_t.eq("no part of the game draws a ReflectionProbe", probes, [] as Array[String])
	var hall := HallLight.new(ROOM)
	_t.eq("the middle of the room has the light of the room", hall.inside(ROOM.get_center()), 1.0)
	_t.eq("the open has none of it", hall.inside(ROOM.position - Vector3.ONE), 0.0)
	var at_wall := Vector3(ROOM.position.x, ROOM.get_center().y, ROOM.get_center().z)
	var last := -1.0
	var steps := 0
	for i in 16:
		var share := hall.inside(at_wall + Vector3.RIGHT * i * 0.1)
		steps += int(share > last or share == 1.0)
		last = share
	_t.eq("it comes up step by step behind the wall", [steps, hall.inside(at_wall)], [16, 0.0])
	hall.free()
	var air := Environment.new()
	air.ambient_light_color = Color("92adc8")
	air.ambient_light_energy = 0.28
	air.ambient_light_sky_contribution = 0.25
	var out := HallLight.mixed(air, 0.0)
	var near: Color = out.color
	_t.check("at the wall nothing jumps", near.is_equal_approx(air.ambient_light_color)
		and is_equal_approx(out.energy, 0.28) and is_equal_approx(out.sky, 0.25))
	var deep := HallLight.mixed(air, 1.0)
	var energy: float = deep.energy
	var far: Color = deep.color
	var light := far.srgb_to_linear() * energy
	var walls := HallLight.LIGHT.srgb_to_linear()
	_t.check("inside only the walls give light", absf(light.r - walls.r) < 0.001 and absf(light.g - walls.g) < 0.001
		and absf(light.b - walls.b) < 0.001 and deep.sky == 0.0)
	await _gives_back()
	var shader := FileAccess.get_file_as_string("res://assets/shaders/works_hall.gdshaderinc")
	var said := "vec3(%.2f, %.2f, %.2f)" % [HallLight.LIGHT.r, HallLight.LIGHT.g, HallLight.LIGHT.b]
	_t.check("the walls' own shader has the same light and the same depth",
		shader.contains("hall_ambient : source_color = " + said) and shader.contains("/ %.1f, 0.0, 1.0)" % HallLight.BLEND_M))
	quit(_t.verdict())


# In a world: the light is held while the lens is in the room, and given back as it leaves and as the room goes.
func _gives_back() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.ambient_light_energy = 0.28
	root.add_child(world)
	var lens := Camera3D.new()
	root.add_child(lens)
	lens.make_current()
	var hall := HallLight.new(ROOM)
	root.add_child(hall)
	lens.global_position = ROOM.get_center()
	await process_frame
	await process_frame
	_t.check("the lens in the room changes the air", hall.holds())
	_t.eq("the environment keeps its own numbers", snappedf(world.environment.ambient_light_energy, 0.01), 0.28)
	lens.global_position = ROOM.position - Vector3.ONE * 5.0
	await process_frame
	await process_frame
	_t.check("outside it is given back", not hall.holds())
	lens.global_position = ROOM.get_center()
	await process_frame
	await process_frame
	root.remove_child(hall)
	_t.check("a room that goes gives it back", not hall.holds())
	hall.free()
	lens.free()
	world.free()


@warning_ignore_restore("return_value_discarded")


func _find(folder: String, found: Array[String]) -> void:
	for sub in DirAccess.get_directories_at(folder):
		_find(folder.path_join(sub), found)
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() in ["gd", "tscn"]:
			var text := FileAccess.get_file_as_string(folder.path_join(file))
			if text.contains("ReflectionProbe.new()") or text.contains("type=\"ReflectionProbe\""):
				found.append(folder.path_join(file))
