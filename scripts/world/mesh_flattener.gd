class_name MeshFlattener
extends RefCounted
## Turns an imported model scene into one static mesh with a surface per
## material. A Kenney car is a body and four wheels, a person two skinned
## meshes on a skeleton: thousands of draw calls for things that never animate.


## Everything under `root` as one mesh, moved by `offset`. Skinned meshes are
## baked in the pose their skeleton is in right now.
static func flatten(root: Node, offset: Vector3) -> Mesh:
	var tools := {}   # Material -> SurfaceTool
	_collect(root, Transform3D(Basis.IDENTITY, offset), tools)
	var out := ImporterMesh.new()
	for mat in tools:
		var st: SurfaceTool = tools[mat]
		st.index()
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, mat)
	# The import made LODs for every part; the joined mesh needs its own.
	out.generate_lods(60.0, 25.0, [])
	return out.get_mesh()


## The same joined mesh in another look of PaintJobs: only the UVs differ.
static func repainted(flat: Mesh, path: String, paint: int) -> Mesh:
	var out := ImporterMesh.new()
	for i in flat.get_surface_count():
		var arrays := flat.surface_get_arrays(i)
		arrays[Mesh.ARRAY_TEX_UV] = PaintJobs.repaint(arrays[Mesh.ARRAY_TEX_UV], path, paint)
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flat.surface_get_material(i))
	out.generate_lods(60.0, 25.0, [])
	return out.get_mesh()


static func _collect(n: Node, xf: Transform3D, tools: Dictionary) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var mi := n as MeshInstance3D
		var mesh := _posed(mi)
		for i in mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if not tools.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[mat] = st
			(tools[mat] as SurfaceTool).append_from(mesh, i, t)
	for c in n.get_children():
		_collect(c, t, tools)


## The mesh as its skeleton shows it, or the mesh itself without one.
static func _posed(mi: MeshInstance3D) -> Mesh:
	var skeleton := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if skeleton == null or mi.skin == null:
		return mi.mesh
	var bones: Array[Transform3D] = []
	for i in mi.skin.get_bind_count():
		var bone := mi.skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(mi.skin.get_bind_name(i))
		bones.append(_bone_pose(skeleton, bone) * mi.skin.get_bind_pose(i))
	var out := ArrayMesh.new()
	for s in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ids: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := ids.size() / maxi(verts.size(), 1)
		for v in verts.size():
			var p := Vector3.ZERO
			var n := Vector3.ZERO
			for k in per:
				var w := weights[v * per + k]
				if w > 0.0:
					var b := bones[ids[v * per + k]]
					p += b * verts[v] * w
					n += b.basis * normals[v] * w
			verts[v] = p
			normals[v] = n.normalized()
		var flat := []
		flat.resize(Mesh.ARRAY_MAX)
		flat[Mesh.ARRAY_VERTEX] = verts
		flat[Mesh.ARRAY_NORMAL] = normals
		flat[Mesh.ARRAY_TEX_UV] = a[Mesh.ARRAY_TEX_UV]
		flat[Mesh.ARRAY_COLOR] = a[Mesh.ARRAY_COLOR]
		flat[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, flat)
	return out


## Pose of a bone in skeleton space. Read from the local poses, because the
## skeleton is not in the tree and does not refresh its global ones.
static func _bone_pose(skeleton: Skeleton3D, bone: int) -> Transform3D:
	var t := Transform3D.IDENTITY
	while bone >= 0:
		t = skeleton.get_bone_pose(bone) * t
		bone = skeleton.get_bone_parent(bone)
	return t
