extends SceneTree
# smoke: fixed-fps=60 timeout=60s
# A camp of the Dig stands in a park of world 1 too. Its finishes come without the script of the whole scenery,
# which would be read in the middle of the ride there.
# PLANT --plant-reads-scenery -> [the Dig's finishes come without the scenery]

const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const T := preload("res://tests/support/t.gd")
const SCENERY := "res://src/presentation/dig_scenery.gd"

var _t := T.new("dig_surfaces_test")


func _initialize() -> void:
	if _t.refused:
		return
	var asked := 0
	for mat_name: String in EnemyCampBodies.MATERIAL_SURFACES[2]:
		if EnemyCampBodies.MATERIAL_SURFACES[2][mat_name].source == "lamp":
			continue
		asked += 1
		_t.check("%s has its finish" % mat_name, CampSurfaces.resolve(2, mat_name) != null)
	if T.plant_active("--plant-reads-scenery"):
		load(SCENERY)
	_t.check("the Dig's finishes come without the scenery", asked > 0 and not ResourceLoader.has_cached(SCENERY), "%d asked" % asked)
	quit(_t.verdict())
