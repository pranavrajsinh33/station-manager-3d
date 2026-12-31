class_name IndianTrain
extends Node3D

# Rail Island GLBs use +X forward and Y up. Meshes share GPU resources per consist.
var packed := {}
var doors: Array[Node3D] = []
var door_material := StandardMaterial3D.new()
var edge_material := StandardMaterial3D.new()

func build(service) -> void:
	var count := int(service.spec.cars)
	var unit: String = service.spec.model
	var kind: String = service.kind
	var multiple: bool = kind in ["local", "vande"]
	var remaining := float(service.length_m)/2.0
	# The fleet GLBs store linear paint colours in COLOR_0, not in textures.
	var livery := ShaderMaterial.new()
	livery.shader = preload("res://Shaders/RailPaint.gdshader")
	door_material.albedo_color = Color("101922")
	edge_material.albedo_color = Color("e8b04a")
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
		add_child(car)
		var mesh := car as MeshInstance3D
		if mesh == null:
			mesh = car.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		mesh.material_override = livery
		var box := mesh.get_aabb()
		var direction := -1 if multiple and last else 1
		var scale_x := (span-0.025)/box.size.x
		var center := remaining-span*0.5
		car.rotation.y = -direction*PI/2
		car.scale = Vector3(scale_x,1,1)
		car.position = Vector3(0,0.47-box.position.y,center-direction*box.get_center().x*scale_x)
		if multiple or (not first and unit != "boxn"):
			_add_doors(unit,first or last,car.position.z,direction*scale_x,box.size.z/2)
		remaining -= span
	_lamps(service.length_m*0.5)
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.set_meta("train_id",service.id)
	body.set_meta("description",service.spec.name+" • "+service.destination)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.45,4.3,service.length_m)
	collider.shape = shape
	collider.position.y = 2.6
	body.add_child(collider)
	add_child(body)

func _lamps(half: float) -> void:
	for end in [-1,1]:
		var mat := StandardMaterial3D.new()
		mat.emission_enabled = true
		mat.emission = Color("ffe6af") if end == 1 else Color("ff2216")
		mat.albedo_color = mat.emission
		mat.emission_energy_multiplier = 3
		var lens := SphereMesh.new()
		lens.radius = 0.083
		lens.height = 0.166
		lens.radial_segments = 10
		lens.rings = 5
		lens.material = mat
		for side in [-1,1]:
			var lamp := MeshInstance3D.new()
			lamp.mesh = lens
			lamp.position = Vector3(side*0.84,1.98,end*(half-0.55))
			add_child(lamp)

# Sliding aperture over the static imported door faces. Only expose the platform side.
func _add_doors(unit: String, cab: bool, center: float, factor: float, width: float) -> void:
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
		add_child(aperture)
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
		aperture.position.x = float(aperture.get_meta("offset")) * RailLayout.side(platform)
		aperture.scale.z = maxf(0.001,smoothstep(0,1,amount))
