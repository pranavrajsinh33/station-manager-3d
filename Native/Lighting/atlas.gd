extends SceneTree
const BASE := "res://Materials/Baked/ADI_Bake"
const W := 1536
const H := 1792
func _initialize() -> void:
	var kit: Node3D = load(BASE+".tscn").instantiate()
	var lamp: LightmapGI = kit.get_node("StationLightmap")
	var data := LightmapGIData.new()
	var offsets := [0,0,0]
	var folder := OS.get_environment("BAKE_DIR")
	var writing := OS.get_cmdline_user_args().has("save")
	var output := FileAccess.open(folder+"/mesh.bin",FileAccess.WRITE) if not writing else null
	for part in kit.get_node("StaticReplacement").get_children():
		var mesh: ArrayMesh = part.mesh
		var layer := 1 if part.name in ["sleeper","track","accent"] else (0 if part.name in ["slab","steel"] else 2)
		var y := int(offsets[layer])
		var size := mesh.lightmap_size_hint
		if size.y+y>H or size.x!=W:
			push_error("Lightmap chart exceeds atlas bounds")
			quit(1)
			return
		offsets[layer] += size.y
		data.add_user(NodePath("../StaticReplacement/"+str(part.name)),Rect2(0,float(y)/H,1,float(size.y)/H),layer,-1)
		if writing:
			continue
		var a := mesh.surface_get_arrays(0)
		var positions: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		output.store_32(positions.size())
		output.store_32(indices.size())
		output.store_32(size.y)
		output.store_32(y+layer*H)
		output.store_buffer(positions.to_byte_array())
		output.store_buffer(normals.to_byte_array())
		output.store_buffer(uv.to_byte_array())
		output.store_buffer(indices.to_byte_array())
	if writing:
		var images: Array[Image] = []
		for i in 3:
			var pixels := FileAccess.get_file_as_bytes(folder+"/layer%d.rgb" % i)
			var image := Image.create_from_data(W,H,false,Image.FORMAT_RGB8,pixels)
			image.convert(Image.FORMAT_RGBAH)
			images.append(image)
		var atlas := Texture2DArray.new()
		var err := atlas.create_from_images(images)
		if err!=OK:
			quit(err)
			return
		var textures: Array[TextureLayered] = [atlas]
		data.set_lightmap_textures(textures)
		data.set_uses_spherical_harmonics(false)
		err = ResourceSaver.save(data,BASE+".lmbake",ResourceSaver.FLAG_COMPRESS|ResourceSaver.FLAG_CHANGE_PATH)
		if err==OK:
			data.take_over_path(BASE+".lmbake")
			lamp.light_data = data
			var packed := PackedScene.new()
			err = packed.pack(kit)
			if err==OK:
				err = ResourceSaver.save(packed,BASE+".tscn")
		kit.free()
		quit(err)
	else:
		output.close()
		kit.free()
		quit()
