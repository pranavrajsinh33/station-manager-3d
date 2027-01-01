class_name IndianTrain
extends Node3D

# Rail Island GLBs use +X forward and Y up. Meshes share GPU resources per consist.
var packed := {}
var coaches: Array[Node3D] = []
var rail_distance := 0.0
var boards: Array[Label3D] = []
var collector := preload("res://Scripts/Trains/RoofGear.gd").new()
var collector_index := 0
var dust: CPUParticles3D
var loaded_freight := false
var direction := 1
var exit_path: Curve3D
var centers: Array[float] = []
var wheelbases: Array[float] = []
var spans: Array[float] = []
var doors: Array[Node3D] = []
var name_label: Label3D
var _tail_flash_time := 0.0
var _tail_bulb_mat: ShaderMaterial
var _tail_halo: MeshInstance3D
var _tail_light: OmniLight3D
var _head_spot: SpotLight3D
var _head_beam: MeshInstance3D
var _head_pool: MeshInstance3D
const SURFACES := preload("res://Scripts/Station/SurfaceLibrary.gd")
var door_material := SURFACES.enamel(Color("101922"))
var edge_material := SURFACES.enamel(Color("e8b04a"))

func build(service) -> void:
	direction = service.direction
	set_meta("direction",direction)
	var count := int(service.spec.cars)
	var unit: String = service.spec.model
	var kind: String = service.kind
	var multiple: bool = kind in ["local", "vande", "memu_annd", "memu_vg", "memu_gnc", "memu_cross"]
	collector_index = 1 if multiple and count>2 else 0
	loaded_freight = kind == "goods"
	var remaining := float(service.length_m)/2.0
	# The fleet GLBs store linear paint colours in COLOR_0, not in textures.
	var livery := ShaderMaterial.new()
	livery.shader = preload("res://Shaders/RailPaint.gdshader")
	for i in count:
		var first := i == 0
		var last := i == count-1
		var asset := unit
		var span := float(service.spec.pitch)
		if multiple:
			asset += "_endCar" if first or last else "_middleCar"
		else:
			var loco_length := 20.7 if service.spec.engine != "wap4" else 18.9
			if first:
				asset = service.spec.engine
			span = loco_length if first else (service.length_m-loco_length)/(count-1)
		if not packed.has(asset):
			packed[asset] = load("res://Models/Rail/%s.glb" % asset)
		var car: Node3D = packed[asset].instantiate()
		var coach := Node3D.new()
		coach.name = "Vehicle_%02d" % (i+1)
		add_child(coach)
		coach.add_child(car)
		coaches.append(coach)
		spans.append(span)
		wheelbases.append(span*0.70)
		var mesh := car as MeshInstance3D
		if mesh == null:
			mesh = car.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		mesh.material_override = livery
		var box := mesh.get_aabb()
		var facing := -1 if multiple and last else 1
		var scale_x := (span-0.025)/box.size.x
		var center := remaining-span*0.5
		centers.append(center)
		coach.position.z = direction*center
		coach.rotation.y = PI if direction<0 else 0.0
		_collider(coach,service,span)
		car.rotation.y = -facing*PI/2
		car.scale = Vector3(scale_x,1,1)
		car.position = Vector3(0,0.47-box.position.y,-facing*box.get_center().x*scale_x)
		if multiple or (not first and unit != "boxn"):
			_add_doors(coach,unit,first or last,car.position.z,facing*scale_x,box.size.z/2)
		if i == collector_index:
			coach.add_child(collector)
			collector.build(0.47+box.size.y,int(service.uid))
		if not loaded_freight and (i == 1 or i == count-2):
			_board(coach,box.size.z*0.5,box.size.y)
		remaining -= span
	set_destination(service.id,service.destination)
	_brake_dust()
	_lamps()
	set_headlight(false)
	_add_name_label(service)

func _board(coach: Node3D, half_width: float, body_height: float) -> void:
	for side in [-1,1]:
		var plate := MeshInstance3D.new()
		var panel := BoxMesh.new()
		panel.size = Vector3(0.052,0.42,4.16)
		panel.material = door_material
		plate.mesh = panel
		plate.position = Vector3(side*(half_width+0.03),minf(3.72,body_height+0.06),0)
		plate.visibility_range_end = 85.0
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		coach.add_child(plate)
		var sign_text := Label3D.new()
		sign_text.font = preload("res://Assets/Fonts/mono_bold.ttf")
		sign_text.font_size = 48
		sign_text.modulate = Color("ffca56")
		sign_text.outline_size = 0
		sign_text.rotation.y = side*PI/2
		sign_text.position.x = side*0.035
		sign_text.visibility_range_end = 85.0
		sign_text.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plate.add_child(sign_text)
		boards.append(sign_text)

func set_destination(code: String, destination: String) -> void:
	for board in boards:
		board.text = code+"  •  "+destination.to_upper()
		var width := board.font.get_string_size(board.text,HORIZONTAL_ALIGNMENT_LEFT,-1,board.font_size).x
		board.pixel_size = minf(0.006,3.93/maxf(1.0,width))

func _brake_dust() -> void:
	dust = CPUParticles3D.new()
	dust.emitting = false
	dust.amount = 12
	dust.lifetime = 0.48
	dust.local_coords = false
	dust.direction = Vector3(0,0.4,-1)
	dust.spread = 32.0
	dust.gravity = Vector3(0,0.28,0)
	dust.initial_velocity_min = 0.35
	dust.initial_velocity_max = 1.1
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(1.1,0.06,0.35)
	dust.scale_amount_min = 0.1
	dust.scale_amount_max = 0.31
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(0.55,0.45,0.31,0.23),Color(0.45,0.39,0.34,0.0)])
	dust.color_ramp = fade
	var quad := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://Shaders/BrakeDust.gdshader")
	quad.material = mat
	dust.mesh = quad
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.visibility_range_end = 60.0
	dust.position = Vector3(0,0.63,-wheelbases[0]*0.5)
	coaches[0].add_child(dust)

func _add_name_label(service) -> void:
	name_label = Label3D.new()
	name_label.name = "TrainNameLabel"
	name_label.layers = 1 << 16
	name_label.text = String(service.spec.name)
	name_label.position = Vector3(0.0, 6.4, 0.0)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.no_depth_test = true
	name_label.font_size = 56
	name_label.outline_size = 12
	name_label.outline_modulate = Color(0.05, 0.07, 0.1, 0.92)
	name_label.pixel_size = 0.024
	name_label.modulate = TSWTheme.PRIORITY[clampi(int(service.priority), 1, TSWTheme.PRIORITY.size() - 1)]
	name_label.visibility_range_end = 360.0
	name_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tree := get_tree()
	var game_node = tree.current_scene if tree else null
	if game_node and "settings" in game_node:
		name_label.visible = bool(game_node.settings.get("train_labels", true))
	if not coaches.is_empty():
		coaches[0].add_child(name_label)
	else:
		add_child(name_label)

func set_name_label_visible(enabled: bool) -> void:
	if is_instance_valid(name_label):
		name_label.visible = enabled

func _collider(coach: Node3D,service,span: float) -> void:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.set_meta("train_id",service.id)
	body.set_meta("description",service.spec.name+" • "+service.destination)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.45,4.3,span)
	collider.shape = shape
	collider.position.y = 2.6
	body.add_child(collider)
	coach.add_child(body)

# One translation for the audio/camera root, independent yaw for each rigid
# vehicle. The two bogie centres ride on the same curve at different distances.
func _point(path: Curve3D, target: float, distance: float) -> Vector3:
	var p := RailLayout.point(path if distance<0.0 else exit_path,target,-absf(distance))
	p.z *= direction if distance<0.0 else -direction
	return p

func ride(path: Curve3D, target: float, distance: float, speed := 0.0, braking := false) -> void:
	rail_distance = distance
	position = _point(path,target,distance)
	var strength := smoothstep(0.1,16.0,speed)
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var nearby: bool = camera != null and camera.global_position.distance_squared_to(position) < 22500.0
	var apply_dust := nearby and braking and speed > 1.5 and speed < 10.0
	if dust.emitting != apply_dust:
		dust.emitting = apply_dust
	for i in coaches.size():
		var center := distance+centers[i]
		var half_base := wheelbases[i]*0.5
		var front := _point(path,target,center+half_base)
		var rear := _point(path,target,center-half_base)
		var axis := front-rear
		var yaw := atan2(axis.x,axis.z)
		var chassis := Basis(Vector3.UP,yaw)
		var midpoint := (front+rear)*0.5
		# Bogie centres stay on the rails. Apply small sprung-body motions
		# around axle height, with each coach settling as it comes to rest.
		var body := chassis
		var bounce := 0.0
		if nearby and strength > 0.0:
			var phase := center*TAU/13.0
			var roll := (0.004*sin(center*0.28)+0.002*sin(phase))*strength
			var pitch := (0.001*sin(phase+0.7)+(0.0015 if braking else 0.0))*strength
			body = chassis*Basis(Vector3.BACK,roll)*Basis(Vector3.RIGHT,pitch)
			bounce = (0.005 if loaded_freight else 0.009)*strength*sin(phase)
		coaches[i].transform = Transform3D(body,midpoint-position+Vector3.UP*(0.72+bounce)-body.y*0.72)
		if i == collector_index:
			var contact := _point(path,target,center)+Vector3.UP*6.3
			var local_contact := coaches[i].transform.affine_inverse()*(contact-position)
			collector.follow_wire(local_contact.x,center,speed)

func set_headlight(running: bool) -> void:
	if _head_spot:
		_head_spot.light_energy = 11.0 if running else 2.0
	_head_beam.visible = running
	_head_pool.visible = running

func cab_position() -> Vector3:
	return coaches[0].to_global(Vector3(0,2.6,spans[0]*0.5-4.0))

func _lamps() -> void:
	for end in [-1,1]:
		var index := 0 if end==1 else coaches.size()-1
		var half := spans[index]*0.5
		var mat := SURFACES.enamel(Color("ffe6af") if end == 1 else Color("ff2216"), 4.2 if end == 1 else 2.2)
		var lens := SphereMesh.new()
		lens.radius = 0.088
		lens.height = 0.176
		lens.radial_segments = 10
		lens.rings = 5
		lens.material = mat
		for side in [-1,1]:
			var lamp := MeshInstance3D.new()
			lamp.mesh = lens
			lamp.position = Vector3(side*0.84,1.98,end*(half-0.55))
			coaches[index].add_child(lamp)

	# Forward locomotive headlight (flush on nose + SpotLight3D + connected beam cone + rail pool).
	var lead := coaches[0]
	var lead_half := spans[0] * 0.5
	var head_z := lead_half - 0.62
	var head_y := 2.72
	var head_bulb_mat := SURFACES.enamel(Color("fff6dd"), 6.5)
	var upper_lens := SphereMesh.new()
	upper_lens.radius = 0.14
	upper_lens.height = 0.28
	upper_lens.radial_segments = 10
	upper_lens.rings = 6
	upper_lens.material = head_bulb_mat
	var upper_lamp := MeshInstance3D.new()
	upper_lamp.mesh = upper_lens
	upper_lamp.position = Vector3(0.0, head_y, head_z)
	lead.add_child(upper_lamp)

	if not OS.has_feature("mobile"):
		_head_spot = SpotLight3D.new()
		_head_spot.name = "HeadlightBeam"
		_head_spot.position = Vector3(0.0, head_y, head_z)
		# Godot SpotLight3D points along -Z; rotate PI on Y to shine along +Z.
		_head_spot.rotation = Vector3(-0.12, PI, 0.0)
		_head_spot.light_color = Color("fff0cc")
		_head_spot.light_energy = 11.0
		_head_spot.spot_range = 75.0
		_head_spot.spot_angle = 32.0
		_head_spot.spot_attenuation = 0.72
		_head_spot.shadow_enabled = false
		lead.add_child(_head_spot)

	var cone_shader := Shader.new()
	cone_shader.code = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform vec4 beam_color : source_color = vec4(1.0, 0.93, 0.76, 1.0);
uniform float strength = 0.26;
void fragment(){
	float along = clamp(UV.y, 0.0, 1.0);
	float fade = pow(1.0 - along, 1.85);
	ALBEDO = beam_color.rgb * strength * fade;
	ALPHA = strength * fade;
}
"""
	var cone_mat := ShaderMaterial.new()
	cone_mat.shader = cone_shader
	var cone_len := 34.0
	var cone := CylinderMesh.new()
	cone.top_radius = 0.18
	cone.bottom_radius = 3.8
	cone.height = cone_len
	cone.radial_segments = 16
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	cone.material = cone_mat
	_head_beam = MeshInstance3D.new()
	_head_beam.name = "HeadlightCone"
	_head_beam.mesh = cone
	_head_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Narrow end (+Y) rotates to -Z, starting right inside the upper headlight lens.
	var cone_tilt := 0.042
	_head_beam.position = Vector3(0.0, head_y - sin(cone_tilt) * cone_len * 0.5, head_z + cos(cone_tilt) * cone_len * 0.5)
	_head_beam.rotation = Vector3(-PI * 0.5 + cone_tilt, 0.0, 0.0)
	lead.add_child(_head_beam)

	var pool_shader := Shader.new()
	pool_shader.code = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform vec4 pool_color : source_color = vec4(1.0, 0.91, 0.70, 1.0);
uniform float strength = 0.52;
void fragment(){
	vec2 p = UV * 2.0 - 1.0;
	// PlaneMesh UV.y=0 is at -Z (attached to locomotive), UV.y=1 is far ahead (+Z).
	float z_fade = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.45);
	float width = mix(0.24, 1.0, UV.y);
	float x_fade = exp(-((p.x / width) * (p.x / width)) * 2.6);
	float a = z_fade * x_fade * strength;
	ALBEDO = pool_color.rgb * a;
	ALPHA = a;
}
"""
	var pool_mat := ShaderMaterial.new()
	pool_mat.shader = pool_shader
	var pool_len := 40.0
	var pool_quad := PlaneMesh.new()
	pool_quad.size = Vector2(9.2, pool_len)
	pool_quad.material = pool_mat
	_head_pool = MeshInstance3D.new()
	_head_pool.name = "HeadlightGroundPool"
	_head_pool.mesh = pool_quad
	_head_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_head_pool.position = Vector3(0.0, 0.50, head_z + pool_len * 0.5)
	lead.add_child(_head_pool)

	# Authentic Indian Railways Last Vehicle (LV) board + blinking red LED tail lamp (ICF/LHB).
	var rear := coaches[coaches.size() - 1]
	var rear_half := spans[coaches.size() - 1] * 0.5
	var rear_z := -(rear_half + 0.02)

	# Subtle yellow-on-black "X" LV board on the rear outer wall.
	var lv_board := MeshInstance3D.new()
	var board_mesh := BoxMesh.new()
	board_mesh.size = Vector3(0.56, 0.56, 0.04)
	board_mesh.material = SURFACES.enamel(Color("161618"))
	lv_board.mesh = board_mesh
	lv_board.position = Vector3(0.0, 1.48, rear_z)
	rear.add_child(lv_board)
	var x_mat := SURFACES.enamel(Color("f4c430"), 0.25)
	for angle in [PI * 0.25, -PI * 0.25]:
		var bar := MeshInstance3D.new()
		var bar_mesh := BoxMesh.new()
		bar_mesh.size = Vector3(0.58, 0.085, 0.02)
		bar_mesh.material = x_mat
		bar.mesh = bar_mesh
		bar.position = Vector3(0.0, 1.48, rear_z - 0.025)
		bar.rotation.z = angle
		rear.add_child(bar)

	# Flashing red RDSO LED tail lamp mounted above the LV cross (~60 flashes/min = 1.0 Hz).
	var housing := MeshInstance3D.new()
	var housing_mesh := BoxMesh.new()
	housing_mesh.size = Vector3(0.24, 0.28, 0.14)
	housing_mesh.material = SURFACES.enamel(Color("22252a"))
	housing.mesh = housing_mesh
	housing.position = Vector3(0.0, 2.02, rear_z - 0.04)
	rear.add_child(housing)

	_tail_bulb_mat = SURFACES.enamel(Color("ff1e12"), 7.5)
	var tail_lens := SphereMesh.new()
	tail_lens.radius = 0.115
	tail_lens.height = 0.23
	tail_lens.radial_segments = 12
	tail_lens.rings = 6
	tail_lens.material = _tail_bulb_mat
	var tail_lamp := MeshInstance3D.new()
	tail_lamp.name = "LastVehicleTailLamp"
	tail_lamp.mesh = tail_lens
	tail_lamp.position = Vector3(0.0, 2.02, rear_z - 0.11)
	rear.add_child(tail_lamp)

	var halo_shader := Shader.new()
	halo_shader.code = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform vec4 halo_color : source_color = vec4(1.0, 0.10, 0.05, 1.0);
void fragment(){
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float glow = exp(-r * r * 6.0);
	ALBEDO = halo_color.rgb * glow * 1.4;
	ALPHA = glow;
}
"""
	var halo_mat := ShaderMaterial.new()
	halo_mat.shader = halo_shader
	var halo_quad := QuadMesh.new()
	halo_quad.size = Vector2(1.5, 1.5)
	halo_quad.material = halo_mat
	_tail_halo = MeshInstance3D.new()
	_tail_halo.name = "TailLampHalo"
	_tail_halo.mesh = halo_quad
	_tail_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tail_halo.position = Vector3(0.0, 2.02, rear_z - 0.22)
	rear.add_child(_tail_halo)

	if not OS.has_feature("mobile"):
		_tail_light = OmniLight3D.new()
		_tail_light.name = "TailLampLight"
		_tail_light.position = Vector3(0.0, 2.02, rear_z - 0.55)
		_tail_light.light_color = Color("ff2214")
		_tail_light.light_energy = 4.2
		_tail_light.omni_range = 14.0
		_tail_light.omni_attenuation = 1.0
		_tail_light.shadow_enabled = false
		rear.add_child(_tail_light)
	# Randomize starting phase so multiple trains don't blink in unnatural lockstep.
	_tail_flash_time = randf()

func _process(delta: float) -> void:
	if not _tail_bulb_mat:
		return
	# Authentic Indian Railways LED flasher: ~60 flashes/min (1.0 Hz), crisp ON/OFF pulse.
	_tail_flash_time = fmod(_tail_flash_time + delta, 1.0)
	var blink_on := _tail_flash_time < 0.42
	_tail_bulb_mat.set_shader_parameter("glow", 7.8 if blink_on else 0.15)
	if is_instance_valid(_tail_halo):
		_tail_halo.visible = blink_on
	if is_instance_valid(_tail_light):
		_tail_light.visible = blink_on
		_tail_light.light_energy = 4.2 if blink_on else 0.0

# Sliding aperture over the static imported door faces. Only expose the platform side.
func _add_doors(coach: Node3D, unit: String, cab: bool, center: float, factor: float, width: float) -> void:
	var points := [-10.3,10.3]
	var opening := 0.89
	match unit:
		"western","local":
			points = [6.17,1.645,-2.88,-7.405] if cab else [-6.79,-2.26,2.26,6.79]
			opening = 1.2
		"memu":
			points = [7.15,-5.45] if cab else [-5.325,5.325]
		"vande","orange":
			points = [3.95,-9.81] if cab else [-10.43,10.43]
	for z in points:
		var aperture := Node3D.new()
		aperture.position = Vector3(0,2.64,center+z*factor)
		aperture.set_meta("offset",minf(1.78,width+0.015))
		aperture.visible = false
		aperture.set_meta("berth_z",coach.position.z+direction*aperture.position.z)
		coach.add_child(aperture)
		doors.append(aperture)
		for side in [0,-1,1]:
			var part := MeshInstance3D.new()
			var panel := BoxMesh.new()
			panel.size = Vector3(0.026,1.83,opening if side == 0 else 0.04)
			panel.material = door_material if side == 0 else edge_material
			part.mesh = panel
			part.position.z = side*opening*0.5
			aperture.add_child(part)

func open_doors(platform: int, amount: float) -> void:
	for aperture in doors:
		aperture.visible = amount > 0
		aperture.position.x = float(aperture.get_meta("offset")) * direction * RailLayout.side(platform)
		aperture.scale.z = maxf(0.001,smoothstep(0,1,amount))
