extends Resource

# One triangle for each kind of mesh the models bring that load before the pilots are shown: the
# same material switches and the same vertex layout, which together decide what the graphics
# driver has to compile. FirstDraws asks for them. tools/first_meshes.gd writes the file.

@export var materials: Array[Material] = []
@export var surfaces: Array[Dictionary] = []
