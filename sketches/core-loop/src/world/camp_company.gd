extends Node

# What each of the company adds to Camp once they are home. A row is a pilot's id and what they do
# to the yard; it is called on every walk in, with the hub, and must be safe to call again.
# Moss needs no row: the kettle has been on since before anyone came back.

const ADDS := {}

var hub


static func attach(to) -> void:
	var company := new()
	company.name = "Company"
	company.hub = to
	to.root.add_child(company)
	to.walk_entered.connect(company.settle)


func settle() -> void:
	for id: String in hub.crew_standing():
		if ADDS.has(id):
			(ADDS[id] as Callable).call(hub)
