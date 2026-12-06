class_name Vassals
extends RefCounted
## Factory for the guardians whose challenge is implemented on a VassalBody.

static func create(letter: String, world: Node) -> VassalBody:
	var body: VassalBody
	match letter:
		"Y":
			body = VassalY.new()
		"M":
			body = VassalM.new()
	body.set("world", world)
	return body
