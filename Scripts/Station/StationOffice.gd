extends Node3D

# Office furniture occupies a separate visual layer so its monitor never
# samples its own viewport. All cameras share the active station World3D.
const ROOM := 1 << 17
const OVERLAYS := 1 << 16
const Paint := preload("res://Scripts/Station/SurfaceLibrary.gd")
const PHONE_MODEL := preload("res://Models/Office/vintage-rotary-telephone.glb")
const RADIO_MODEL := preload("res://Models/Office/vintage_radio_transceiver/vintage_radio_transceiver_1k.gltf")
const PANEL_MODEL := preload("res://Models/Office/route-panel-console.glb")
const INK := Color("10222b")
const TEAL := Color("184349")
const BRASS := Color("d7a753")
const PAPER := Color("f6e4ba")
const AUDIO_GREEN := Color("6effa7")
const EYE := Vector3(0,1.71,2.68)
var game
var rail: TimetableManager
var feed: SubViewport
var lens: Camera3D
var channel := 1
var expanded := false
var active := false
var pan := Vector2.ZERO
var feed_time := 0.0
var previous_fov := 48.0
var previous_mask := 1
var last_minute := -1
var last_calls := ""
var materials := {}
var timetable: Label3D
var station_time: Label3D
var camera_caption: Label3D
var clock_hour: Node3D
var clock_minute: Node3D
var call_led: MeshInstance3D
var strip_labels: Array[Label3D] = []
var strip_lights: Array[MeshInstance3D] = []
var targets := {}

func setup(manager) -> void:
	game = manager
	rail = game.rail
	position = Vector3(-55.5,11.4,59.0)
	rotation.y = -PI/2
	_room()
	_displays()
	_equipment()
	rail.changed.connect(update_desk)
	hide()

func _finish(color: Color, lit := false) -> Material:
	var key := color.to_html()+str(lit)
	if not materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.58
		if lit:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		elif color == BRASS:
			mat.metallic = 0.52
		materials[key] = mat
	return materials[key]

func _mesh(parent: Node3D, mesh: Mesh, point: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = point
	part.layers = ROOM
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part

func _box(point: Vector3, size: Vector3, color: Color, lit := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(self,mesh,point,_finish(color,lit))

func _label(point: Vector3, words: String, height: float, tint := PAPER) -> Label3D:
	var label := Label3D.new()
	label.font = preload("res://Assets/Fonts/mono_bold.ttf")
	label.font_size = 48
	label.pixel_size = height/48.0
	label.modulate = tint
	label.outline_size = 0
	label.text = words
	label.layers = ROOM
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.position = point
	add_child(label)
	return label

func _room() -> void:
	var wood := Color("7d4830")
	var plaster := Color("dfcca8")
	_box(Vector3(0,-0.07,1.44),Vector3(6.6,0.14,4.3),wood)
	_box(Vector3(0,3.0,1.44),Vector3(6.6,0.14,4.3),plaster)
	_box(Vector3(0,1.48,3.56),Vector3(6.6,3.0,0.12),TEAL)
	_box(Vector3(0,0.53,-0.64),Vector3(6.6,1.06,0.16),TEAL)
	_box(Vector3(0,1.09,-0.58),Vector3(6.6,0.08,0.35),wood)
	_box(Vector3(0,2.84,-0.64),Vector3(6.6,0.27,0.18),TEAL)
	for side in [-1,1]:
		_box(Vector3(side*3.25,1.5,1.46),Vector3(0.12,3,4.3),plaster)
		_box(Vector3(side*2.67,1.91,-0.64),Vector3(1.26,1.78,0.16),TEAL)
		_box(Vector3(side*2.04,1.92,-0.54),Vector3(0.09,1.76,0.14),wood)
		_box(Vector3(side*0.94,1.92,-0.60),Vector3(0.05,1.68,0.08),INK)
		_box(Vector3(side*2.12,0.46,0.45),Vector3(0.61,0.92,1.34),wood)
		_box(Vector3(side*1.24,2.93,0.68),Vector3(1.7,0.04,0.18),PAPER,true)
	for i in 3:
		_box(Vector3(0,2.68-i*0.064,-0.48),Vector3(4.02,0.03,0.12),Color("b39662")).rotation.x = -0.26
	var desk := _box(Vector3(0,0.91,0.52),Vector3(4.94,0.11,1.58),wood)
	var timber := StandardMaterial3D.new()
	timber.albedo_color = wood
	desk.material_override = Paint.surface("wood",timber)
	_box(Vector3(0,0.96,1.29),Vector3(4.93,0.017,0.028),BRASS)
	_box(Vector3(0,0.973,0.82),Vector3(1.64,0.012,0.82),TEAL)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("ffdfac")
	lamp.light_energy = 1.35
	lamp.omni_range = 5.0
	lamp.light_cull_mask = ROOM
	lamp.position = Vector3(0,2.67,1.45)
	add_child(lamp)
	_clock()
	_box(Vector3(2.51,2.12,-0.52),Vector3(0.84,0.58,0.045),BRASS)
	_box(Vector3(2.51,2.12,-0.49),Vector3(0.8,0.54,0.025),INK)
	_label(Vector3(2.51,2.12,-0.47),"WR   /   ADI\nAHMEDABAD\nJUNCTION",0.103,BRASS)
	_label(Vector3(-2.44,1.59,-0.51),"STATION TIME",0.073)
	# Timetable binders, brass bookends and a dispatch ledger.
	for i in 6:
		var color: Color = [TEAL,wood,INK][i%3]
		_box(Vector3(-2.24+0.083*i,1.19,0.01),Vector3(0.078,0.45,0.31),color)
		_box(Vector3(-2.24+0.083*i,1.26,0.17),Vector3(0.057,0.12,0.014),PAPER)
	for i in 2:
		_box(Vector3(0.85,0.991+i*0.009,0.87),Vector3(0.41,0.009,0.46),PAPER).rotation.y = 0.16*i
	_box(Vector3(0.79,1.01,0.87),Vector3(0.018,0.015,0.29),INK).rotation.y = -0.37

func _clock() -> void:
	var origin := Vector3(-2.44,2.04,-0.51)
	for i in 2:
		var face := CylinderMesh.new()
		face.top_radius = 0.365-0.03*i
		face.bottom_radius = face.top_radius
		face.height = 0.046
		_mesh(self,face,origin+Vector3.BACK*0.04*i,_finish(BRASS if i == 0 else PAPER,true)).rotation.x = PI/2
	for i in 12:
		var angle := TAU*i/12.0
		_box(origin+Vector3(sin(angle)*0.287,cos(angle)*0.287,0.07),Vector3(0.016,0.055,0.012),INK,true).rotation.z = -angle
	for i in 2:
		var pivot := Node3D.new()
		pivot.position = origin+Vector3.BACK*(0.085+i*0.015)
		add_child(pivot)
		var hand := BoxMesh.new()
		hand.size = Vector3(0.024-0.009*i,0.19+i*0.088,0.01)
		_mesh(pivot,hand,Vector3.UP*hand.size.y*0.41,_finish(INK if i == 0 else Color("a72418"),true))
		if i == 0:
			clock_hour = pivot
		else:
			clock_minute = pivot

func _displays() -> void:
	for i in 3:
		var x := (i-1)*1.18
		_box(Vector3(x,1.06,0.12),Vector3(0.12,0.21,0.12),INK)
		_box(Vector3(x,0.986,0.12),Vector3(0.46,0.04,0.27),INK)
		_box(Vector3(x,1.415,0.15),Vector3(1.14,0.718,0.11),Color("22292c"))
		_box(Vector3(x,1.42,0.209),Vector3(1.085,0.654,0.012),Color("081720"),true)
		var action: String = ["Timetable","Interlocking","CCTV"][i]
		targets[action] = AABB(Vector3(x-0.57,1.055,0.08),Vector3(1.14,0.73,0.16))
		_box(Vector3(x,1.649,0.222),Vector3(1.02,0.008,0.006),BRASS,true)
	_label(Vector3(-1.18,1.7,0.225),"TIMETABLE",0.077,BRASS)
	_label(Vector3(0,1.7,0.225),"INTERLOCKING",0.077,BRASS)
	camera_caption = _label(Vector3(1.18,1.7,0.225),"",0.075,BRASS)
	timetable = _label(Vector3(-1.18,1.409,0.225),"",0.064,Color("afe9f2"))
	station_time = _label(Vector3(-1.18,1.15,0.225),"",0.076,AUDIO_GREEN)
	for i in 8:
		var x := -0.251 if i < 4 else 0.251
		var y := 1.575-(i%4)*0.123
		strip_labels.append(_label(Vector3(x+0.033,y,0.226),"",0.058))
		strip_lights.append(_box(Vector3(x-0.197,y,0.222),Vector3(0.048,0.048,0.012),TEAL,true))
	feed = SubViewport.new()
	feed.name = "PlatformCCTV"
	feed.world_3d = get_world_3d()
	feed.render_target_update_mode = SubViewport.UPDATE_DISABLED
	feed.size = Vector2i(320,162)
	add_child(feed)
	lens = Camera3D.new()
	lens.cull_mask = 0xfffff & ~(ROOM | OVERLAYS)
	lens.fov = 56.0
	lens.far = 190.0
	feed.add_child(lens)
	lens.current = true
	var video := StandardMaterial3D.new()
	video.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	video.albedo_texture = feed.get_texture()
	var screen := QuadMesh.new()
	screen.size = Vector2(1.047,0.515)
	_mesh(self,screen,Vector3(1.18,1.37,0.227),video)

func _apply_room_layer(node: Node) -> void:
	if node is MeshInstance3D:
		node.layers = ROOM
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_apply_room_layer(child)

func _place_model(scene: PackedScene, point: Vector3, scale_vec: Vector3, yaw := 0.0, base_y := 0.0) -> Node3D:
	var model := scene.instantiate() as Node3D
	model.scale = scale_vec
	model.rotation.y = yaw
	model.position = Vector3(point.x, point.y - base_y * scale_vec.y, point.z)
	_apply_room_layer(model)
	add_child(model)
	return model

func _equipment() -> void:
	# Phone: vintage black bakelite rotary desk telephone (CC0)
	_place_model(PHONE_MODEL, Vector3(-1.19, 0.965, 0.80), Vector3.ONE * 0.24, 0.28, -0.6872)
	call_led = _box(Vector3(-1.45, 0.99, 0.95), Vector3(0.045, 0.024, 0.045), INK, true)
	_label(Vector3(-1.19, 1.015, 1.05), "PHONE", 0.072)
	targets.Phone = AABB(Vector3(-1.56, 0.96, 0.56), Vector3(0.75, 0.34, 0.54))
	# Radio: weathered vintage transceiver with speaker, antenna, mic & Morse key (Poly Haven CC0)
	_place_model(RADIO_MODEL, Vector3(1.44, 0.965, 0.80), Vector3.ONE * 1.25, -0.22, 0.0)
	_label(Vector3(1.40, 1.015, 1.12), "RADIO", 0.072, AUDIO_GREEN)
	targets.Radio = AABB(Vector3(1.02, 0.96, 0.54), Vector3(0.84, 0.42, 0.62))
	# Route panel: sloped dispatch console with knobs, meters & faders (CC0)
	_place_model(PANEL_MODEL, Vector3(0.0, 0.979, 0.75), Vector3(0.52, 0.26, 0.34), 0.0, -0.4018)
	_label(Vector3(0.0, 1.01, 1.02), "ROUTE PANEL", 0.061, BRASS)
	targets.Panel = AABB(Vector3(-0.55, 0.95, 0.50), Vector3(1.10, 0.24, 0.54))

func update_desk() -> void:
	if not active or expanded:
		return
	var minute := int(game.cycle.minute)
	if last_minute != minute:
		last_minute = minute
		clock_hour.rotation.z = -TAU*minute/720.0
		clock_minute.rotation.z = -TAU*minute/60.0
		station_time.text = "ADI   "+String(game.cycle.clock_text())
	var calls := PackedStringArray()
	for item in rail.get_upcoming(5):
		var lane := rail.planner.target(item.id)
		var svc_no := String(item.get("name", item.id)).get_slice(" ", 0)
		calls.append("%s %-5s %s" % [item.clock,svc_no,"P%d" % lane if lane else "--"])
	var upcoming := "\n".join(calls)
	if upcoming != last_calls:
		last_calls = upcoming
		timetable.text = upcoming
	for i in 8:
		var train := rail.occupant(i+1)
		var closed := not rail.incidents.closed_reason(i+1).is_empty()
		var name_text := "SHUT" if closed else "----"
		var tint := Color("fe5744") if closed else Color("33515a")
		if train:
			name_text = train.id
			tint = AUDIO_GREEN if train.green or train.entry_aspect() else BRASS
		var row := "%d %-5s" % [i+1,name_text]
		if row != strip_labels[i].text:
			strip_labels[i].text = row
		strip_lights[i].material_override = _finish(tint,true)
	call_led.material_override = _finish(Color("ffde58") if rail.incidents.can_respond() else INK,true)

func enter(view: Camera3D) -> void:
	previous_fov = view.fov
	previous_mask = view.cull_mask
	active = true
	pan = Vector2.ZERO
	feed.size = Vector2i(256,128) if int(game.settings.quality)==0 else Vector2i(384,192)
	show_desk(view)

func leave(view: Camera3D) -> void:
	active = false
	expanded = false
	hide()
	feed.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.cull_mask = previous_mask
	view.fov = previous_fov

func show_desk(view: Camera3D) -> void:
	expanded = false
	show()
	view.cull_mask = (previous_mask | ROOM) & ~OVERLAYS
	view.fov = 51.0
	_position_eye(view)
	set_channel(view,channel,false)
	update_desk()

func _position_eye(view: Camera3D) -> void:
	view.global_transform = global_transform*Transform3D(Basis.from_euler(Vector3(-0.135+pan.y,pan.x,0)),EYE)

func look(view: Camera3D, drag: Vector2) -> void:
	if expanded:
		return
	pan.x = clampf(pan.x-drag.x*0.0024,-0.68,0.68)
	pan.y = clampf(pan.y-drag.y*0.0024,-0.32,0.27)
	_position_eye(view)

func set_channel(view: Camera3D, lane: int, enlarge := true) -> void:
	channel = wrapi(lane,1,9)
	var side := RailLayout.side(channel)
	var x := RailLayout.rail(channel)
	var position_on_post := Vector3(x+side*3.43,5.38,side*49.0)
	lens.global_position = position_on_post
	lens.look_at(Vector3(x+side*1.6,1.9,side*25.0))
	camera_caption.text = "CCTV   /   P%d" % channel
	expanded = enlarge
	visible = not expanded
	if expanded:
		feed.render_target_update_mode = SubViewport.UPDATE_DISABLED
		view.global_transform = lens.global_transform
		view.fov = 56.0
		view.cull_mask = previous_mask & ~(ROOM | OVERLAYS)
	else:
		feed.render_target_update_mode = SubViewport.UPDATE_ONCE

func tick(delta: float) -> void:
	if expanded or game.suspended or game.get_node("SafeArea").console.visible:
		return
	feed_time += delta
	var interval := 0.25 if int(game.settings.quality)==0 else 0.125
	if feed_time >= interval:
		feed_time = 0.0
		feed.render_target_update_mode = SubViewport.UPDATE_ONCE

func hit(view: Camera3D, pixel: Vector2) -> String:
	if expanded:
		return "Desk"
	var eye := to_local(view.project_ray_origin(pixel))
	var ray := global_transform.basis.inverse()*view.project_ray_normal(pixel)
	var nearest := INF
	var action := ""
	for key in targets:
		var bounds: AABB = targets[key]
		var point = bounds.intersects_ray(eye,ray)
		if point is Vector3 and eye.distance_squared_to(point) < nearest:
			nearest = eye.distance_squared_to(point)
			action = String(key)
	return action
