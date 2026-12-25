extends SceneTree

# Camp and its ball name the files they are made of, so that a first start can read them in beforehand.

const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const PilotShell := preload("res://src/presentation/pilot_shell.gd")
const Kit := preload("res://src/world/camp_kit.gd")
const CampHub := preload("res://src/world/camp_hub.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("read_ahead_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var camp := CampHub.files()
	_t.eq("every file of Camp is there", camp.filter(func(path: String) -> bool: return not ResourceLoader.exists(path)), [])
	var worn := {}
	for key: String in Kit.MATERIALS:
		var paint := Kit.material(key) as ShaderMaterial
		worn[paint.shader.resource_path] = true
		for slot in ["look", "relief", "rough"]:
			var scan = paint.get_shader_parameter(slot)
			if scan is Resource:
				worn[scan.resource_path] = true
	_t.check("Camp wears scans", worn.size() > 10)
	_t.eq("Camp names every scan it wears", worn.keys().filter(func(path: String) -> bool: return path not in camp), [])
	_t.eq("and none it does not wear", Kit.files().filter(func(path: String) -> bool: return not worn.has(path)), [])
	for pilot: String in HeroAssets.SHELLS:
		_look_at_ball(pilot)
	quit(_t.verdict())


func _look_at_ball(pilot: String) -> void:
	var named := PilotShell.files(pilot)
	_t.eq("%s: every file is there" % pilot, named.filter(func(path: String) -> bool: return not ResourceLoader.exists(path)), [])
	var holder := Node3D.new()
	root.add_child(holder)
	var shell := PilotShell.seat(holder, pilot, Color.WHITE)
	_t.check("%s sits in a ball" % pilot, not shell.is_empty())
	var used := {}
	for view: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		var path := view.mesh.resource_path.get_slice("::", 0) if view.mesh != null else ""
		if path != "":
			used[path] = true
	_t.check("%s: models from files" % pilot, not used.is_empty(), str(used.keys()))
	_t.eq("%s: names every model it is made of" % pilot, used.keys().filter(func(path: String) -> bool: return path not in named), [])
	holder.free()
