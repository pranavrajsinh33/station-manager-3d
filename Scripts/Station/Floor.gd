extends Node3D

var catalog: Dictionary
var alerts := []
var buildings := {}
var rain: CPUParticles3D
var station

func part(parent: Node3D, pos: Vector3, dimensions: Vector3, color: String, rounded := false) -> void:
	var item := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	if rounded:
		var shape := CapsuleMesh.new()
		shape.radial_segments = 10
		shape.rings = 4
		item.mesh = shape
		item.scale = dimensions
	else:
		var cube := BoxMesh.new()
		cube.size = dimensions
		item.mesh = cube
	item.position = pos
	item.material_override = mat
	parent.add_child(item)

func selectable(text: String, key: String, value, dimensions: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	add_child(body)
	body.set_meta("description",text)
	body.set_meta(key,value)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	collider.shape = box
	collider.position.y = dimensions.y/2
	body.add_child(collider)
	return body

func label(parent: Node3D, y: float, color: Color) -> Label3D:
	var tag := Label3D.new()
	tag.position.y = y
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.modulate = color
	tag.font_size = 40
	tag.outline_size = 9
	tag.pixel_size = 0.017
	tag.visibility_range_end = 68
	parent.add_child(tag)
	return tag

func setup(data: Dictionary) -> void:
	catalog = data
	station = get_parent()
	for i in 5:
		var body := selectable("Incident","issue",0,Vector3(1.6,3,1.6))
		part(body,Vector3(0,0.02,0),Vector3(1.3,0.025,0.9),"604136",true)
		part(body,Vector3(0.4,0.32,0),Vector3(0.28,0.64,0.28),"e25d18")
		part(body,Vector3(0.4,0.42,0),Vector3(0.29,0.12,0.29),"f9e2bc")
		var tag := label(body,3.3,Color("ffbe4a"))
		tag.no_depth_test = true
		alerts.append([body,tag])
	for lane in range(1,RailLayout.COUNT+1):
		for z in [-1,1]:
			part(self,Vector3(RailLayout.x(lane,11.4),1.95,z),Vector3(0.56,1.1,0.24),"455662")
			part(self,Vector3(RailLayout.x(lane,11.4),2.52,z),Vector3(0.42,0.06,0.18),"20d29b")
	rain = CPUParticles3D.new()
	rain.emitting = false
	rain.amount = 650
	rain.lifetime = 0.8
	rain.position.y = 16
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(58,1,38)
	rain.direction = Vector3.DOWN
	rain.spread = 3
	rain.initial_velocity_min = 19
	rain.initial_velocity_max = 23
	var drop := BoxMesh.new()
	drop.size = Vector3(0.016,0.42,0.016)
	rain.mesh = drop
	add_child(rain)

func worker(role: String, index: int) -> Node3D:
	var body := selectable(role,"staff",index,Vector3(0.65,1.85,0.65))
	var color: String = {"Cleaner":"22b89a","Security":"2852ae","Technician":"ed8520","Dispatcher":"b54354"}[role]
	part(body,Vector3(0,1.6,0),Vector3(0.25,0.15,0.24),"986142",true)
	part(body,Vector3(0,1.76,0),Vector3(0.29,0.1,0.28),color)
	part(body,Vector3(0,1.14,0),Vector3(0.44,0.38,0.32),color,true)
	for side in [-1,1]:
		part(body,Vector3(side*0.12,0.46,0),Vector3(0.18,0.46,0.2),"253448",true)
		part(body,Vector3(side*0.26,1.1,0),Vector3(0.13,0.31,0.16),color,true)
	label(body,2.4,Color("84ede4")).text = role
	return body

func install(key: String) -> void:
	if buildings.has(key):
		return
	var i := catalog.keys().find(key)
	var title: String = catalog[key][0]
	var body := selectable(title,"facility",key,Vector3(1.6,2.4,3))
	buildings[key] = body
	body.position = Vector3(RailLayout.x(1+i%RailLayout.COUNT,12.6),1.4,-19+floori(i/2.0)*6)
	if key=="bench":
		part(body,Vector3(0,0.46,0),Vector3(0.7,0.11,2.9),"ad6738")
		for z in [-1,1]:
			part(body,Vector3(0,0.22,z),Vector3(0.45,0.44,0.14),"263944")
	else:
		part(body,Vector3(0,1.15,0),Vector3(1.5,2.3,2.8),"20354a")
		part(body,Vector3(0,1.45,0),Vector3(1.54,0.9,2.45),"59969a")
		part(body,Vector3(0,2.36,0),Vector3(1.8,0.2,3.1),station.location.color)
	label(body,2.95,Color("ffcb59")).text = title

func display_events(director) -> void:
	for i in alerts.size():
		var body: StaticBody3D = alerts[i][0]
		body.visible = i<director.issues.size()
		body.collision_layer = 1 if body.visible else 0
		if body.visible:
			var issue: Dictionary = director.issues[i]
			body.set_meta("issue",issue.id)
			body.position = director.spot(issue)
			alerts[i][1].text = ("✓ " if issue.assigned else "! ")+issue.kind
			alerts[i][1].modulate = Color("64edb2") if issue.assigned else Color("ff9858")

func extend_deck(old_length: int) -> void:
	for head in get_tree().get_nodes_in_group("signal_1"):
		head.position.z = signf(head.position.z)*82
	var extra := (160-old_length)/2.0
	for side in [-1,1]:
		var z: float = side*(old_length/2.0+extra/2)
		var deck := selectable("Platform 1   /   160 m","platform_id",1,Vector3(9.6,1.38,extra))
		deck.position = Vector3(RailLayout.x(1,9.1),0,z)
		part(deck,Vector3(0,0.69,0),Vector3(9.6,1.38,extra),"a49a88")
		part(deck,Vector3(4,1.39,0),Vector3(0.36,0.026,extra),"ffb414")
	for child in station.get_children():
		if child.get_meta("platform_id",0)==1:
			child.set_meta("description","Platform 1   /   160 m")
