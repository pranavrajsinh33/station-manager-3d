extends Node3D

var traffic := preload("res://Scripts/Station/RoadTraffic.gd").new()
var rain := preload("res://Scripts/Station/Rain.gd").new()
var crowd := preload("res://Scripts/Passengers/PlatformCrowd.gd").new()
var highlights := preload("res://Scripts/Station/TrackHighlights.gd").new()
var boards := {}
var batches := {}
var materials := {}
var location: Dictionary
var atmosphere := Environment.new()

func _material(key: String, hex: String, metal := 0.0, roughness := 0.7) -> void:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color(hex)
	surface.metallic = metal
	surface.roughness = roughness
	if surface.albedo_color.a < 1.0:
		surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	materials[key] = surface
	batches[key] = []

func _part(key: String, center: Vector3, size: Vector3, angle := 0.0) -> void:
	var basis := Basis(Vector3.BACK, angle) * Basis.from_scale(size)
	batches[key].append(Transform3D(basis, center))

func _yaw_part(key: String, center: Vector3, size: Vector3, yaw: float) -> void:
	var basis := Basis(Vector3.UP, yaw) * Basis.from_scale(size)
	batches[key].append(Transform3D(basis, center))

func _scurve_crossover(x1: float, x2: float, z1: float, z2: float, segments := 16) -> void:
	# Authentic tangential S-curve turnout connecting two parallel running lines
	# using Indian Railways Broad Gauge (1.68 m) rail spacing.
	var prev_x := x1
	var prev_z := z1
	for i in range(1, segments + 1):
		var t := float(i) / float(segments)
		var sx := lerpf(x1, x2, smoothstep(0.0, 1.0, t))
		var sz := lerpf(z1, z2, t)
		var dx := sx - prev_x
		var dz := sz - prev_z
		var seg_len := sqrt(dx * dx + dz * dz)
		var yaw := atan2(dx, dz)
		var mid_x := (prev_x + sx) * 0.5
		var mid_z := (prev_z + sz) * 0.5
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		# Ballast bed only where the turnout pulls away from straight track to avoid Z-fighting.
		var away := minf(absf(mid_x - x1), absf(mid_x - x2))
		if away > 1.2:
			_yaw_part("jct_track", Vector3(mid_x, 0.065, mid_z), Vector3(3.15, 0.16, seg_len + 0.35), yaw)
			_yaw_part("jct_sleeper", Vector3(mid_x, 0.23, mid_z), Vector3(2.45, 0.13, 0.24), yaw)
		# Continuous steel rails (1676 mm broad gauge) joined seamlessly end-to-end.
		for offset in [-0.84, 0.84]:
			_yaw_part("jct_steel", Vector3(mid_x, 0.395, mid_z) + right * offset, Vector3(0.075, 0.155, seg_len + 0.14), yaw)
		prev_x = sx
		prev_z = sz

func _point_machine(x: float, z: float, side_dir: float) -> void:
	# Low-profile railway point motor & small yellow indicator flag beside turnout toe.
	_yaw_part("jct_frame", Vector3(x + side_dir * 1.9, 0.24, z), Vector3(0.65, 0.34, 0.95), 0.0)
	_yaw_part("jct_warning", Vector3(x + side_dir * 1.9, 0.58, z), Vector3(0.22, 0.38, 0.22), 0.0)

func _build_throat_crossovers() -> void:
	# Real-world inspired Indian Railways station throat:
	# - Smooth tangential S-curve scissors crossovers within each track pair
	#   (P1<->P2, P3<->P4, P5<->P6, P7<->P8).
	# - Smooth staggered inter-pair crossovers (P2<->P3, P4<->P5, P6<->P7)
	#   so trains smoothly separate on arrival and merge back on departure.
	for sign_z in [-1.0, 1.0]:
		var pair_near: float = sign_z * 108.0
		var pair_far: float = sign_z * 146.0
		var gap_near: float = sign_z * 124.0
		var gap_far: float = sign_z * 180.0
		for lane in range(1, RailLayout.COUNT):
			var xa := RailLayout.rail(lane)
			var xb := RailLayout.rail(lane + 1)
			if lane % 2 == 1:
				# Paired scissors crossover (smooth 16-segment S-curves + central frog plate).
				_scurve_crossover(xa, xb, pair_far, pair_near, 14)
				_scurve_crossover(xb, xa, pair_far, pair_near, 14)
				var mid_z := (pair_far + pair_near) * 0.5
				_yaw_part("jct_steel", Vector3((xa + xb) * 0.5, 0.32, mid_z), Vector3(1.1, 0.09, 1.6), 0.0)
				_point_machine(xa, pair_far, -1.0)
				_point_machine(xb, pair_near, 1.0)
			else:
				# Inter-pair ladder crossover (smooth 22-segment S-curves across the island gap).
				_scurve_crossover(xa, xb, gap_far, gap_near, 22)
				_scurve_crossover(xb, xa, gap_far, gap_near, 22)
				_point_machine(xa, gap_far, -1.0)
				_point_machine(xb, gap_near, 1.0)

func construct(data: Dictionary, preparing_bake := false) -> void:
	location = data
	add_child(rain)
	add_child(crowd)
	crowd.setup($View)
	add_child(highlights)
	highlights.setup(data.platforms)
	_material("accent",data.color)
	_material("paving", "605d59")
	_material("slab", "a49a88")
	_material("track", "342e30")
	_material("sleeper", "685446")
	_material("steel", "bcc5ca", 0.72, 0.32)
	_material("frame", "364550", 0.5, 0.42)
	_material("glass", "247f9c8a", 0.2, 0.14)
	_material("warning", "ffb414")
	_material("sign", "0c233b")
	_material("wood", "a7532e")
	_material("lamp", "fff1cc")
	# Unbaked junction/tunnel groups so ADI_Bake.tscn's StaticReplacement never hides them.
	_material("jct_track", "342e30")
	_material("jct_sleeper", "685446")
	_material("jct_steel", "c8d1d6", 0.72, 0.30)
	_material("jct_warning", "ffb414")
	_material("jct_frame", "364550", 0.5, 0.42)
	_material("jct_cream", "dcb473")
	materials.lamp.emission_enabled = true
	materials.lamp.emission = Color("ffedca")
	atmosphere.background_mode = Environment.BG_COLOR
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	atmosphere.fog_enabled = false
	$View.environment = atmosphere
	_part("paving", Vector3(0,-0.2,0), Vector3(650,0.35,650))
	for platform in data.platforms:
		_platform(int(platform.id), int(platform.side), int(platform.length_m))
	_build_throat_crossovers()
	for pair in range(1,RailLayout.COUNT+1,2):
		var base := RailLayout.origin(pair)
		for z in range(-150,151,30):
			for side in [-1,1]:
				_part("frame", Vector3(base+4.22*side,3.65,z), Vector3(0.16,7.3,0.16))
			_part("steel", Vector3(base,7.2,z), Vector3(9,0.18,0.15))
	preload("res://Scripts/Station/Neighbourhood.gd").new().populate(self)
	if data.code=="ADI":
		preload("res://Scripts/Station/PlatformFinish.gd").new().populate(self)
	for key in batches:
		var transforms: Array = batches[key]
		if transforms.is_empty():
			continue
		var cube := BoxMesh.new()
		cube.material = preload("res://Scripts/Station/SurfaceLibrary.gd").surface(key,materials[key])
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.mesh = cube
		mesh.instance_count = transforms.size()
		for i in transforms.size():
			mesh.set_instance_transform(i, transforms[i])
		var group := MultiMeshInstance3D.new()
		group.multimesh = mesh
		group.name = "Static_"+key
		group.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		add_child(group)
	if preparing_bake:
		return
	batches.clear()
	_install_lighting(data.code)

func _install_lighting(code: String) -> void:
	var custom := "res://Materials/Baked/%s.tscn" % code
	var generated := "res://Materials/Baked/%s_Bake.tscn" % code
	var path := custom if ResourceLoader.exists(custom) else generated
	if ResourceLoader.exists(path):
		var kit: Node3D = load(path).instantiate()
		var lightmap := kit.get_node_or_null("StationLightmap") as LightmapGI
		if path==generated and (not lightmap or not lightmap.light_data):
			kit.free()
		else:
			var bake_sun := kit.get_node_or_null("BakeSun")
			if bake_sun:
				bake_sun.free()
			add_child(kit)
			if kit.has_node("StaticReplacement"):
				for key in kit.get_meta("replaces",[]):
					var original := get_node_or_null("Static_"+str(key))
					if original:
						original.hide()
			if kit.find_children("*","ReflectionProbe",true,false).size()>0:
				return
	# Compatibility can sample an uninitialized reflection cubemap on GLES.
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":
		return
	var probe := ReflectionProbe.new()
	probe.name = "PlatformReflection"
	probe.position = Vector3(0,4,0)
	probe.size = Vector3(116,12,78)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.36
	probe.enable_shadows = false
	add_child(probe)

func _platform(id: int, side: int, length_m: int) -> void:
	var rail := RailLayout.rail(id)
	var center := RailLayout.x(id,9.1)
	_part("track", Vector3(rail,0.08,0), Vector3(4.5,0.2,370))
	for z in range(-300,301):
		_part("sleeper", Vector3(rail,0.24,z*0.6), Vector3(2.55,0.15,0.24))
	for offset in [-0.84,0.84]:
		_part("steel", Vector3(rail+offset,0.39,0), Vector3(0.065,0.16,370))
	_part("frame", Vector3(rail,6.3,0), Vector3(0.029,0.029,370))
	# Unbaked tunnel extensions so tracks continue seamlessly inside both portals.
	for end_sign in [-1.0, 1.0]:
		var ext_z: float = end_sign * 218.0
		_part("jct_track", Vector3(rail, 0.08, ext_z), Vector3(4.5, 0.2, 74.0))
		for offset in [-0.84, 0.84]:
			_part("jct_steel", Vector3(rail + offset, 0.39, ext_z), Vector3(0.065, 0.16, 74.0))
		_part("jct_frame", Vector3(rail, 6.3, ext_z), Vector3(0.029, 0.029, 74.0))
	_part("paving", Vector3(center,0.62,0), Vector3(9.4,1.24,length_m))
	var half := length_m >> 1
	for z in range(-half,half,2):
		for x in range(5):
			_part("slab", Vector3(center+(x-2)*1.92,1.31,z+1), Vector3(1.91,0.14,1.99))
	_part("warning", Vector3(RailLayout.x(id,5.1),1.39,0), Vector3(0.36,0.026,length_m))
	_part("slab", Vector3(RailLayout.x(id,4.39),1.39,0), Vector3(0.16,0.026,length_m))
	for z in range(-32,33,8):
		_part("steel", Vector3(center,3.7,z), Vector3(0.26,4.7,0.26))
		for wing in [-1,1]:
			_part("accent", Vector3(center+wing*2,6.12,z), Vector3(4.2,0.22,0.16), wing*0.09)
			_part("steel", Vector3(center+wing*0.85,5.12,z), Vector3(2.65,0.13,0.14), wing*0.76)
		for row in range(4):
			_part("wood", Vector3(center+side*(1.3+row*0.14),1.86,z+2), Vector3(0.12,0.075,2.6))
		for dz in [1,3]:
			_part("frame", Vector3(center+side*1.5,1.61,z+dz), Vector3(0.44,0.46,0.09))
		if z == 0:
			_part("sign",Vector3(center,4.35,0),Vector3(5.9,1.16,0.35))
			for dx in [-2.25,2.25]:
				_part("steel",Vector3(center+dx,5.45,0),Vector3(0.045,1.05,0.045))
			var board := preload("res://Scripts/Station/PlatformDisplay.gd").new()
			add_child(board)
			board.setup(id)
			boards[id] = board
		elif z % 16 == 0:
			_part("sign", Vector3(center,4.35,z), Vector3(3.8,1,0.35))
			for face in [-1,1]:
				var label := Label3D.new()
				label.text = "%d    %s" % [id,location.code]
				label.font_size = 64
				label.pixel_size = 0.008
				label.outline_size = 0
				label.position = Vector3(center,4.35,z+face*0.19)
				label.rotation.y = PI if face < 0 else 0.0
				label.visibility_range_end = 65
				add_child(label)
	for wing in [-1,1]:
		_part("glass", Vector3(center+wing*2,6.3,0), Vector3(4.1,0.045,68), wing*0.09)
		_part("lamp", Vector3(center+wing*2,5.98,0), Vector3(0.09,0.06,66))
		for x in range(5):
			_part("frame", Vector3(center+wing*x,6.15+x*0.09,0), Vector3(0.075,0.13,68))
	_part("accent",Vector3(RailLayout.x(id,4.37),1.14,0),Vector3(0.18,0.24,length_m))
	_part("accent",Vector3(RailLayout.x(id,13.14),6.42,0),Vector3(0.11,0.37,68))
	_part("accent",Vector3(RailLayout.x(id,5.06),6.42,0),Vector3(0.11,0.37,68))
	for z in range(-half+2,half,4):
		_part("warning",Vector3(RailLayout.x(id,5.65),1.394,z),Vector3(0.11,0.018,2.5))
	var number := Label3D.new()
	number.text = str(id)
	number.position = Vector3(center,6.95,5)
	number.rotation.x = -PI/2
	number.pixel_size = 0.045
	number.font_size = 84
	number.modulate = Color("ffcb46")
	number.outline_size = 15
	number.visibility_range_begin = 30
	add_child(number)
	var body := StaticBody3D.new()
	body.set_meta("description", "Platform %d   /   %d m" % [id,length_m])
	body.set_meta("platform_id", id)
	body.position = Vector3(center,0.69,0)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(9.6,1.38,length_m)
	collision.shape = shape
	body.add_child(collision)
	add_child(body)

func update_boards(rail: TimetableManager) -> void:
	for id in boards:
		boards[id].show_train(rail.occupant(id))
	highlights.sync(rail)

func set_rain(enabled: bool, quality: int) -> void:
	rain.configure(enabled,quality)
	for key in ["slab","asphalt","paving","track"]:
		var group := get_node_or_null("Static_"+key) as MultiMeshInstance3D
		if group:
			var mat := group.multimesh.mesh.surface_get_material(0) as ShaderMaterial
			if mat:
				mat.set_shader_parameter("wetness",0.62 if enabled else 0.0)
		var baked := get_node_or_null("AhmedabadLighting/StaticReplacement/"+key) as MeshInstance3D
		if baked and baked.mesh:
			var baked_mat := baked.mesh.surface_get_material(0) as ShaderMaterial
			if baked_mat:
				baked_mat.set_shader_parameter("wetness",0.62 if enabled else 0.0)

func illuminate(minute: int) -> void:
	var phase := (minute - 360) * PI / 840.0
	var daylight := clampf(sin(phase)*1.55,0,1)
	var twilight := clampf(1.0 - absf(sin(phase))*3,0,1)
	$Sun.rotation = Vector3(-maxf(0.12,sin(phase)*1.15),phase-1.7,0)
	$Sun.light_color = Color("ff9d52").lerp(Color("fff1d8"), daylight)
	$Sun.light_energy = 0.18 + daylight * 0.81
	materials.lamp.emission_energy_multiplier = 2.4 - daylight * 2
	atmosphere.background_color = Color("102454").lerp(Color("2384d3"),daylight).lerp(Color("ff7944"),twilight*0.65)
	atmosphere.ambient_light_color = Color("7298ed").lerp(Color("afd1ff"), daylight)
	atmosphere.ambient_light_energy = 0.53 + daylight*0.05
