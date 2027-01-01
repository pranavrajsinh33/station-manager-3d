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
var sky_material := ShaderMaterial.new()
var scattering := ShaderMaterial.new()
var shafts := MeshInstance3D.new()
var lamp_shader: ShaderMaterial
var yard_lamp_shader: ShaderMaterial
var lamp_bulb_mat: StandardMaterial3D
var yard_surface_mats: Array[ShaderMaterial] = []
var yard_lights: Array[OmniLight3D] = []
var sky_tick := -1
var cloud_cover := 0.0
var winter_mist := 0.0
var summer_heat := 0.0
var flash_strength := 0.0
var strike: MeshInstance3D
var strike_material := StandardMaterial3D.new()
var strike_number := 0
var ambient_base := 1.0
var sun_base := 1.0
var wet_surfaces: Array[ShaderMaterial] = []

func _sky() -> void:
	sky_material.shader = preload("res://Shaders/Evening.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_64 if OS.has_feature("mobile") else Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	atmosphere.sky = sky
	atmosphere.background_mode = Environment.BG_SKY
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	atmosphere.ambient_light_sky_contribution = 1.0
	atmosphere.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	atmosphere.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	$View.environment = atmosphere
	var screen := QuadMesh.new()
	screen.size = Vector2(2,2)
	scattering.shader = preload("res://Shaders/Shafts.gdshader")
	scattering.render_priority = 95
	screen.material = scattering
	shafts.mesh = screen
	shafts.extra_cull_margin = 1024.0
	shafts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	$View.add_child(shafts)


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

func _build_throat_crossovers() -> void:
	_build_ladder(1)
	_build_ladder(-1)
	_build_approach_lamps()

func _build_approach_lamps() -> void:
	# Overhead gantry lamps spanning the approach and departure tracks.
	for direction in [-1, 1]:
		for z in range(-325, -90, 32):
			var gz := float(z * direction)
			for lx in [-42.0, -14.0, 14.0, 42.0]:
				_part("jct_frame", Vector3(lx, 7.26, gz), Vector3(3.2, 0.14, 0.42))
				_part("yard_lamp", Vector3(lx, 7.14, gz), Vector3(2.9, 0.1, 0.34))
	# Stylized low-poly heritage Indian railway street lamps batched via MultiMesh
	# (~60 tris each vs 30,050 tris in street_lamp_01_1k.gltf — 99.8% fewer tris on mobile).
	for direction in [-1, 1]:
		for z in range(94, 331, 38):
			var gz := float(z * direction)
			for side in [-1, 1]:
				var px := float(side * 56)
				# Stepped cast-iron plinth & collar
				_part("jct_frame", Vector3(px, 0.32, gz), Vector3(0.72, 0.64, 0.72))
				_part("jct_frame", Vector3(px, 0.88, gz), Vector3(0.50, 0.50, 0.50))
				# Tapered mast column + decorative collar ring
				_part("jct_frame", Vector3(px, 4.35, gz), Vector3(0.24, 6.45, 0.24))
				_part("jct_steel", Vector3(px, 7.35, gz), Vector3(0.42, 0.18, 0.42))
				# Swept bracket arm reaching inward toward the track
				_part("jct_steel", Vector3(px - side * 1.15, 7.82, gz), Vector3(2.45, 0.14, 0.16), side * -0.18)
				# Lantern hood, rim, and glowing bulb
				var lx: float = px - float(side) * 2.25
				_part("jct_frame", Vector3(lx, 8.22, gz), Vector3(0.84, 0.18, 0.62))
				_part("jct_steel", Vector3(lx, 8.38, gz), Vector3(0.42, 0.14, 0.42))
				_part("yard_lamp", Vector3(lx, 7.98, gz), Vector3(0.58, 0.32, 0.42))

func _place_street_lamp_models() -> void:
	# Kept as a no-op: street lamps are now batched in _build_approach_lamps() for smooth mobile FPS.
	pass

func _install_yard_lights() -> void:
	for light in yard_lights:
		if is_instance_valid(light):
			light.queue_free()
	yard_lights.clear()
	# Mobile/GLES uses the zero-overhead yard_glow ground shader instead of heavy per-pixel OmniLights.
	if OS.has_feature("mobile"):
		return
	for direction in [-1, 1]:
		var light := OmniLight3D.new()
		light.name = "YardLight_%s" % ("N" if direction < 0 else "S")
		light.position = Vector3(0.0, 10.5, direction * 205.0)
		light.light_color = Color("ffd89e")
		light.light_energy = 0.0
		light.omni_range = 190.0
		light.omni_attenuation = 0.65
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		yard_lights.append(light)

func _build_ladder(direction: int) -> void:
	# Shared segments are drawn once even if several routes use them.
	var drawn := {}
	var switches := {}
	for origin in range(1,RailLayout.COUNT+1):
		var source := RailLayout.rail(origin)
		for destination in range(1,RailLayout.COUNT+1):
			if destination == origin:
				continue
			var target := RailLayout.rail(destination)
			var last := Vector3(source,0,direction*RailLayout.NORTH)
			for z in range(RailLayout.NORTH+1,RailLayout.SOUTH+1):
				var point := Vector3(RailLayout.crossover_x(source,target,z),0,z*direction)
				var delta := point-last
				var mid := (point+last)*0.5
				var segment := Vector3i(roundi(last.x*1000),roundi(point.x*1000),z)
				last = point
				if absf(delta.x)<0.0001 or drawn.has(segment):
					continue
				drawn[segment] = true
				var yaw := atan2(delta.x,delta.z)
				var right := Vector3(cos(yaw),0,-sin(yaw))
				var span := delta.length()
				_yaw_part("contact_wire",mid+Vector3.UP*6.3,Vector3(0.029,0.029,span+0.012),yaw)
				if (z+325)%32 == 0:
					_part("contact_wire",mid+Vector3.UP*6.8,Vector3(0.035,1.0,0.035))
				for side in [-1,1]:
					_yaw_part("jct_steel",mid+right*(side*0.84)+Vector3.UP*0.391,Vector3(0.065,0.16,span+0.035),yaw)
				var gap := INF
				for lane in range(1,RailLayout.COUNT+1):
					gap = minf(gap,absf(mid.x-RailLayout.rail(lane)))
				if gap>1.1:
					_yaw_part("jct_track",mid+Vector3.UP*0.075,Vector3(4.1,0.2,span+0.16),yaw)
					for shift in [-0.25,0.25]:
						_yaw_part("jct_sleeper",mid+delta*shift+Vector3.UP*0.238,Vector3(2.55,0.15,0.24),yaw)
				if absf(mid.x-source)<0.08:
					var motor := Vector2i(origin,signi(destination-origin))
					if not switches.has(motor):
						switches[motor] = true
						_part("jct_frame",Vector3(source-motor.y*1.95,0.24,z*direction),Vector3(0.56,0.32,0.95))
						_part("jct_warning",Vector3(source-motor.y*1.95,0.48,z*direction),Vector3(0.23,0.16,0.31))
	# A clear span over the ladder keeps columns out of every route.
	for z in range(-325,-90,32):
		for lane in range(1,RailLayout.COUNT+1):
			_part("contact_wire",Vector3(RailLayout.rail(lane),6.8,z*direction),Vector3(0.038,1.0,0.038))
		for side in [-1,1]:
			_part("jct_frame",Vector3(side*50,3.65,z*direction),Vector3(0.25,7.3,0.25))
		_part("jct_steel",Vector3(0,7.35,z*direction),Vector3(100,0.26,0.25))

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
	_material("contact_wire","453d34",0.48,0.55)
	_material("jct_sleeper", "685446")
	_material("jct_steel", "c8d1d6", 0.72, 0.30)
	_material("jct_warning", "ffb414")
	_material("jct_frame", "364550", 0.5, 0.42)
	_material("jct_cream", "dcb473")
	_material("yard_lamp", "ffefc2")
	materials.lamp.emission_enabled = true
	materials.lamp.emission = Color("ffedca")
	materials.yard_lamp.emission_enabled = true
	materials.yard_lamp.emission = Color("ffdfa8")
	_sky()
	_part("paving", Vector3(0,-0.2,0), Vector3(650,0.35,780))
	for platform in data.platforms:
		_platform(int(platform.id), int(platform.side), int(platform.length_m))
	_build_throat_crossovers()
	for pair in range(1,RailLayout.COUNT+1,2):
		var base := RailLayout.origin(pair)
		for z in range(-90,91,30):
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
		if key in ["slab","asphalt","paving","track","jct_track","steel","jct_steel","sleeper","jct_sleeper","roof"]:
			wet_surfaces.append(cube.material as ShaderMaterial)
		if key == "lamp":
			lamp_shader = cube.material as ShaderMaterial
		elif key == "yard_lamp":
			yard_lamp_shader = cube.material as ShaderMaterial
		elif key in ["paving", "track", "jct_track", "sleeper", "jct_sleeper", "steel", "jct_steel", "jct_frame"]:
			yard_surface_mats.append(cube.material as ShaderMaterial)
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
	_place_street_lamp_models()
	_install_yard_lights()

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
					# The previous baked frame includes masts through the new switches.
					if path==generated and key=="frame":
						kit.get_node("StaticReplacement/frame").hide()
						continue
					var original := get_node_or_null("Static_"+str(key))
					if original:
						var baked := kit.get_node_or_null("StaticReplacement/"+str(key)) as MeshInstance3D
						if baked and path==generated:
							baked.material_override = original.multimesh.mesh.surface_get_material(0)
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
	for end_sign in [-1,1]:
		var reach := 535.0
		var ext_z: float = end_sign*(185.0+reach)*0.5
		var span := reach-185.0
		_part("jct_track", Vector3(rail,0.08,ext_z), Vector3(4.5,0.2,span))
		for offset in [-0.84,0.84]:
			_part("jct_steel",Vector3(rail+offset,0.39,ext_z),Vector3(0.065,0.16,span))
		_part("jct_frame",Vector3(rail,6.3,ext_z),Vector3(0.029,0.029,span))
		for i in range(301,590):
			_part("jct_sleeper",Vector3(rail,0.24,end_sign*i*0.6),Vector3(2.55,0.15,0.24))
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
		boards[id].show_train(rail.occupant(id), rail.incidents.closed_reason(id))
	highlights.sync(rail)

func set_weather(weather, quality: int) -> void:
	rain.configure(weather.rain,quality)
	scattering.set_shader_parameter("samples",[2,4,8][quality])
	shafts.set_meta("enabled_quality",quality >= 2 or (quality == 1 and not OS.has_feature("mobile")))
	for surface in wet_surfaces:
		surface.set_shader_parameter("wetness",weather.wet)
		surface.set_shader_parameter("rainfall",weather.rain if quality > 0 else 0.0)
	cloud_cover = weather.cloud
	winter_mist = weather.mist
	summer_heat = weather.heat
	sky_material.set_shader_parameter("cloud_cover",cloud_cover)
	sky_material.set_shader_parameter("summer_heat",summer_heat)
	atmosphere.fog_enabled = winter_mist > 0.01 or weather.rain > 0.05
	atmosphere.fog_density = 0.0038*winter_mist + 0.0011*weather.rain
	atmosphere.fog_sky_affect = 0.24
	atmosphere.fog_height = 3.0
	atmosphere.fog_height_density = 0.045*winter_mist

func _strike() -> void:
	if not strike:
		strike = MeshInstance3D.new()
		strike.name = "DistantLightning"
		strike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strike_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		strike_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		strike_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		add_child(strike)
	var rng := RandomNumberGenerator.new()
	strike_number += 1
	rng.seed = 8041+strike_number*907
	var azimuth := rng.randf_range(-PI,PI)
	strike.position = Vector3(sin(azimuth),0,cos(azimuth))*208.0
	strike.rotation.y = azimuth
	var bolt := ImmediateMesh.new()
	bolt.surface_begin(Mesh.PRIMITIVE_TRIANGLES,strike_material)
	var tip := Vector3(0,104,0)
	for i in 20:
		var end := tip+Vector3(rng.randf_range(-4.0,4.0),-5.2,0)
		_stroke(bolt,tip,end,0.19-i*0.005)
		if i == 6 or i == 12:
			var branch := tip
			for j in 6:
				var next := branch+Vector3((1 if i == 6 else -1)*rng.randf_range(0.7,4.0),-3.1,0)
				_stroke(bolt,branch,next,0.08)
				branch = next
		tip = end
	bolt.surface_end()
	strike.mesh = bolt

func _stroke(bolt: ImmediateMesh, start: Vector3, end: Vector3, width: float) -> void:
	var edge := Vector3.RIGHT*width
	for point in [start-edge,start+edge,end-edge,end-edge,start+edge,end+edge]:
		bolt.surface_add_vertex(point)

func set_lightning(strength: float) -> void:
	if flash_strength == 0.0 and strength > 0.0:
		_strike()
	if strike:
		strike.visible = strength > 0.01
		strike_material.albedo_color = Color(0.78,0.9,1.0,strength)
	flash_strength = strength
	$Sun.light_energy = sun_base + 0.43*strength
	atmosphere.ambient_light_energy = ambient_base + 0.44*strength
	$Sun.light_color = sun_tint.lerp(Color("b6d7ff"),strength)

var sun_tint := Color.WHITE

func illuminate(minute: int) -> void:
	# Keep a long golden hour on both sides of the shift.
	var phase := (minute-255)*PI/935.0
	var elevation := sin(phase)
	var daylight := smoothstep(0.04,0.72,elevation)
	var sunlight := smoothstep(-0.085,0.12,elevation)
	var angle := maxf(0.035,elevation*0.86)
	$Sun.rotation = Vector3(-angle,PI/2-phase,0)
	var direction: Vector3 = $Sun.basis.z
	sun_tint = Color("ff9851").lerp(Color("fff0d9"),daylight).lerp(Color("c5d5eb"),cloud_cover)
	sun_base = sunlight*(0.79+daylight*0.16)*(1.0-0.73*cloud_cover-0.3*winter_mist)
	atmosphere.fog_light_color = Color("394966").lerp(Color("a4b4bc"),daylight)
	atmosphere.fog_light_energy = 0.48+0.32*daylight
	if lamp_shader:
		lamp_shader.set_shader_parameter("glow",2.4-daylight*2.0)
	var night_factor := 1.0 - daylight*(1.0-0.36*cloud_cover)
	if yard_lamp_shader:
		yard_lamp_shader.set_shader_parameter("glow",0.15+night_factor*3.6)
	if lamp_bulb_mat:
		lamp_bulb_mat.emission_energy_multiplier = 0.2 + night_factor * 4.5
	for smat in yard_surface_mats:
		if smat:
			smat.set_shader_parameter("yard_glow", night_factor * 0.95)
	for light in yard_lights:
		light.visible = night_factor > 0.02
		light.light_energy = night_factor * 8.0
	ambient_base = lerpf(1.65,0.62,daylight)*(1.0+cloud_cover*0.16)
	set_lightning(flash_strength)
	shafts.visible = sunlight>0.01 and bool(shafts.get_meta("enabled_quality", true))
	scattering.set_shader_parameter("sun_dir",direction)
	scattering.set_shader_parameter("intensity",sunlight*(0.67-daylight*0.47)*(1.0-0.92*cloud_cover))
	var tick := floori(minute/3.0)
	if tick != sky_tick:
		sky_tick = tick
		sky_material.set_shader_parameter("sun_dir",direction)
		sky_material.set_shader_parameter("day",daylight)
		sky_material.set_shader_parameter("sunlight",sunlight)
		sky_material.set_shader_parameter("drift",minute*0.0008)
