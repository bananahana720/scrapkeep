extends Resource

# One of each kind of material the game builds in code. Nothing loads this in play: the export
# reads it and ships the finished shaders, so a first start does not have to translate them.
# tools/code_materials.gd writes the file.

@export var materials: Array[Material] = []
