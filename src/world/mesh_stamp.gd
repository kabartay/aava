class_name MeshStamp
extends RefCounted

## Stamps a primitive mesh into a vertex-coloured SurfaceTool.
##
## Every builder in the valley draws its buildings as boxes, cylinders and cones
## merged into one mesh with a colour per piece, and each of them carried its own
## byte-for-byte copy of this loop. One copy means a fix (an indexless mesh, a
## winding change) lands everywhere at once.

## Append `source`, moved by `transform` and painted `colour`, to `tool`. Takes
## the primitive's triangle list as it is: indexed when the primitive has
## indices, flat otherwise.
static func add(tool: SurfaceTool, source: PrimitiveMesh, transform: Transform3D, colour: Color) -> void:
	var arrays := source.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		for i in vertices.size():
			tool.set_color(colour)
			tool.add_vertex(transform * vertices[i])
		return
	for i in indices.size():
		tool.set_color(colour)
		tool.add_vertex(transform * vertices[indices[i]])
