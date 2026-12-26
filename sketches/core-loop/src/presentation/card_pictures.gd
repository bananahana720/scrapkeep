extends RefCounted

# The small pictures of a fight card. The board over the thing a card names shows the same one, so the two belong together
# without a word.
const PICTURES := {
	"load": preload("res://assets/ui/signs/foes/load.svg"),
	"fire": preload("res://assets/ui/signs/foes/fire.svg"),
	"lightning": preload("res://assets/ui/signs/foes/lightning.svg"),
}


static func of(id: String) -> Texture2D:
	return PICTURES.get(id)
