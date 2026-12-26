class_name Edible
extends RigidBody3D
## Anything a hole can swallow.

var kind := ""
var extent := 1.0
var height := 1.0
## Collider box size (real, scaled model size).
var size := Vector3.ONE
## Chunks only: centre of that box relative to the body origin.
var box_center := Vector3.ZERO
var fit_size := 1.0
## Driving car: kinematic, moved by the game every physics tick.
var moving := false
## Buildings ignore the magnet; they only fall when the hole is under them.
var magnetic := true
var move_speed := 0.0
var points := 1
var falling_into: Node3D = null
var cell := Vector2i.ZERO
## Falls apart into chunks (see Demolition). Set by EdibleFactory.
var breakable := false
## Model used to cut chunks: res path, and how the model sits in the body
## (body-local = model_basis * (model_point - model_center)). `model_tint`
## multiplies the material colours, so the chunks of a tinted building keep
## their colour instead of popping back to the stock Kenney palette.
var model_path := ""
var model_basis := Basis.IDENTITY
var model_center := Vector3.ZERO
var model_tint := Color.WHITE
## Which look of PaintJobs the model wears; chunks take it over too.
var model_paint := 0
## Chunks only: points of the whole thing they came from, fraction of the
## original city item (`weight`), the other chunks this one holds up, and how
## many chunks still hold this one up (`held_by` lists them; either array may
## hold freed chunks).
var whole_points := 0
var weight := 1.0
var supports: Array[Edible] = []
var supporters := 0
var held_by: Array[Edible] = []
var grounded := true
