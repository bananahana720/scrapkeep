extends SceneTree
# The sheet of plates lies on the pump by UVs written into its models, near and far. A part that is exported again loses
# them and turns flat; tools/plate_uv.py puts them back.
# guards: src/presentation/flume_pump.gd _mount _laid

const T := preload("res://tests/support/t.gd")
const MODELS := "res://assets/models/world_one/flume_pump_%s%s.glb"
const PLATED: Array[String] = ["arm", "bell", "boom", "column", "core", "horn", "outlet", "whistle"]
# The wheel and the small lamps keep their own look.
const BARE: Array[String] = ["handle", "lamp"]
var t := T.new("flume_pump_plate_uv_test")


func _initialize() -> void:
	var no_steel: Array[String] = []
	var flat: Array[String] = []
	var dressed: Array[String] = []
	for model: String in PLATED + BARE:
		for end: String in ["", "_lod60"]:
			var model_root: Node = (load(MODELS % [model, end]) as PackedScene).instantiate()
			var steel := 0
			for piece: MeshInstance3D in model_root.find_children("*", "MeshInstance3D", true, false):
				var mesh := piece.mesh as ArrayMesh
				for i: int in mesh.get_surface_count():
					if mesh.surface_get_material(i).resource_name != "hot_steel":
						continue
					steel += 1
					var laid: bool = mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_TEX_UV != 0
					if laid != (model in PLATED):
						var list: Array[String] = dressed if laid else flat
						list.append("%s%s/%s" % [model, end, piece.name])
			if model in PLATED and steel == 0:
				no_steel.append(model + end)
			model_root.free()
	var _r1 := t.eq("every plated part, near and far, still has its steel", ", ".join(no_steel), "")
	var _r2 := t.eq("all of that steel has its place on the sheet", ", ".join(flat), "")
	var _r3 := t.eq("the wheel and the lamps wear no sheet", ", ".join(dressed), "")
	quit(t.verdict())
