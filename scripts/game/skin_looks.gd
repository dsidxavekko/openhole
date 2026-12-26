class_name SkinLooks
extends RefCounted
## Picks the node that brings the player's skin to life, if it has one. All of
## them are cosmetic: no pull, no points, no physics.


static func attach(game: Game, hole: Hole) -> void:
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
		game.add_child(look)
		look.call("setup", game, hole)
