class_name SkinLooks
extends RefCounted
## Picks the node that brings the player's skin to life, if it has one. All of
## them are cosmetic: no pull, no points, no physics.


## `replay`: a world of stand-ins to live in; nothing there can be grabbed.
static func attach(game: Game, hole: Hole, replay: Node = null) -> void:
	var look: Node3D = null
	match hole.pattern:
		Skins.Pattern.TEETH:
			look = Maw.new()
		Skins.Pattern.EYE:
			look = EyeLook.new()
		Skins.Pattern.VORTEX:
			look = VortexLook.new()
		Skins.Pattern.KRAKEN:
			look = Kraken.new()
	if look:
		if replay and look is Maw:
			(look as Maw).hunts = false
		(replay if replay else game as Node).add_child(look)
		look.call("setup", game, hole)
