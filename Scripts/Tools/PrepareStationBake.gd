extends SceneTree

# Authoring only. Run with the desktop Godot editor executable.
const OUTPUT := "res://Materials/Baked/ADI_Bake.tscn"
const GROUPS := ["slab","track","sleeper","steel","frame","wood","sign","accent","warning"]

func _initialize() -> void:
	_prepare.call_deferred()

func _prepare() -> void:
	var station := preload("res://Scripts/Station/Station.gd").new()
	var camera := Camera3D.new()
	camera.name = "View"
	station.add_child(camera)
	var stations: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://Data/stations.json"))
	station.construct(stations.ahmedabad,true)
	var kit := Node3D.new()
	kit.name = "AhmedabadLighting"
	var geometry := Node3D.new()
	geometry.name = "StaticReplacement"
	kit.add_child(geometry)
	geometry.owner = kit
	var replaced := PackedStringArray()
	for key in GROUPS:
		var batch := station.get_node_or_null("Static_"+key) as MultiMeshInstance3D
		if batch==null:
			continue
		var multi := batch.multimesh
		var mesh := _unwrap_boxes(multi,station.batches[key])
		var part := MeshInstance3D.new()
		part.name = key
		part.mesh = mesh
		part.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		geometry.add_child(part)
		part.owner = kit
		replaced.append(key)
	kit.set_meta("replaces",replaced)
	var lightmap := LightmapGI.new()
	lightmap.name = "StationLightmap"
	lightmap.max_texture_size = 2048
	lightmap.texel_scale = 0.5
	lightmap.generate_probes_subdiv = LightmapGI.GENERATE_PROBES_DISABLED
	lightmap.use_denoiser = false
	lightmap.set_bake_quality(LightmapGI.BAKE_QUALITY_MEDIUM)
	lightmap.bounces = 2
	lightmap.directional = false
	lightmap.environment_mode = LightmapGI.ENVIRONMENT_MODE_CUSTOM_COLOR
	lightmap.environment_custom_color = Color("cadaee")
	lightmap.environment_custom_energy = 0.2
	kit.add_child(lightmap)
	lightmap.owner = kit
	var sun := DirectionalLight3D.new()
	sun.name = "BakeSun"
	sun.rotation = Vector3(-1.05,-0.5,0)
	sun.light_energy = 0.72
	sun.light_bake_mode = Light3D.BAKE_DYNAMIC
	sun.shadow_enabled = true
	kit.add_child(sun)
	sun.owner = kit
	var packed := PackedScene.new()
	var result := packed.pack(kit)
	if result==OK:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://Materials/Baked"))
		result = ResourceSaver.save(packed,OUTPUT)
	kit.free()
	station.free()
	quit(result)

# Each station batch consists solely of transformed unit boxes. Pack their
# rectangular faces directly, with two texels of padding on every edge.
func _unwrap_boxes(multi: MultiMesh, transforms: Array) -> ArrayMesh:
	var arrays := multi.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var points := PackedVector3Array()
	var directions := PackedVector3Array()
	var coords := PackedVector2Array()
	var triangles := PackedInt32Array()
	# Sort by short edge so long rails do not waste full rows of texels.
	# The dummy headless renderer cannot read back MultiMesh transforms.
	var charts := []
	for i in transforms.size():
		var transform: Transform3D = transforms[i]
		var base := points.size()
		var faces := {}
		for j in vertices.size():
			var n := normals[j]
			var a := (n.abs().max_axis_index()+1)%3
			var b := (a+1)%3
			if transform.basis[a].length()<transform.basis[b].length():
				var tmp := a
				a = b
				b = tmp
			if not faces.has(n):
				var w := maxi(2,ceili(transform.basis[a].length()/0.4))
				var h := maxi(2,ceili(transform.basis[b].length()/0.4))
				faces[n] = {"w":w,"h":h,"indices":[]}
				charts.append(faces[n])
			faces[n].indices.append(base+j)
			var v := vertices[j]
			points.append(transform*v)
			directions.append((transform.basis*n).normalized())
			coords.append(Vector2(v[a]+0.5,v[b]+0.5))
		for index in indices:
			triangles.append(base+index)
	charts.sort_custom(func(a,b): return a.h>b.h)
	var x := 2
	var y := 2
	var row := 0
	var width := 1536
	for chart in charts:
		if x+chart.w+2>width:
			x = 2
			y += row+4
			row = 0
		for index in chart.indices:
			coords[index] = Vector2(x,y)+coords[index]*Vector2(chart.w,chart.h)
		row = maxi(row,chart.h)
		x += chart.w+4
	var size := Vector2i(width,y+row+2)
	for j in coords.size():
		coords[j] = coords[j]/Vector2(size)
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_NORMAL] = directions
	data[Mesh.ARRAY_TEX_UV2] = coords
	data[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	mesh.surface_set_material(0,multi.mesh.surface_get_material(0))
	mesh.lightmap_size_hint = size
	return mesh
