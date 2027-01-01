extends Node3D

const VEHICLES := [
	preload("res://Models/Traffic/tata-starbus.glb"),
	preload("res://Models/Traffic/iveco-daily.glb"),
	preload("res://Models/Traffic/ashok-leyland-viking.glb"),
	preload("res://Models/Traffic/toyota-coaster.glb"),
	preload("res://Models/Traffic/tata-lpt.glb"),
	preload("res://Models/Traffic/ashok-leyland-captain.glb")
]
var moving: Array[Node3D] = []
var speeds: Array[float] = []
const Walker := preload("res://Scripts/Passengers/PassengerActor.gd")
const People := preload("res://Scripts/Passengers/PlatformCrowd.gd")
var street_time := 0.0
var walkers: Array[Walker] = []
var birds: MultiMeshInstance3D
var scooters: MultiMeshInstance3D

func _ready() -> void:
	for side in [-1,1]:
		for i in 2:
			var direction: int = side if i==0 else -side
			for j in 7:
				var index := (j+i*2+int(side)+1)%VEHICLES.size()
				var car := spawn(index,side*(RailLayout.EDGE+26.0+i*4.0),-170.0+j*50.0+i*20.0,direction)
				moving.append(car)
				speeds.append(direction*(7.5+i*2.0))
		for j in 5:
			spawn([3,1,0,2,3][j],side*(RailLayout.EDGE+23.3),-34+j*17,side)

func spawn(index: int,x: float,z: float,direction: int) -> Node3D:
	var vehicle := VEHICLES[index].instantiate() as Node3D
	preload("res://Scripts/Station/SurfaceLibrary.gd").paint_import(vehicle)
	for mesh in vehicle.find_children("*","MeshInstance3D",true,false):
		mesh.visibility_range_end = 145
		mesh.visibility_range_end_margin = 10
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vehicle.position = Vector3(x,0.06,z)
	vehicle.rotation.y = -direction*PI/2
	add_child(vehicle)
	return vehicle

func advance(seconds: float, quality := 1, period := "") -> void:
	street_time += seconds
	var view := get_viewport().get_camera_3d()
	if view:
		_market_crowd(view,quality,period)
		_flock(quality)
		_two_wheelers(view,quality)
	for i in moving.size():
		moving[i].position.z = wrapf(moving[i].position.z+speeds[i]*seconds,-175,175)

func _traveller(i: int) -> Walker:
	var actor := Walker.new()
	var style := (3*i+2)%People.MODELS.size()
	actor.setup(People.MODELS[style],style)
	add_child(actor)
	walkers.append(actor)
	if i%3 == 1:
		var bag := Node3D.new()
		actor.add_child(bag)
		bag.position = Vector3(0.22,0.0,-0.18)
		_bag_part(bag,Vector3(0,0.19,0),Vector3(0.19,0.30,0.11),Color("983d2e") if i%2 else Color("205375"))
		_bag_part(bag,Vector3(0,0.405,0.015),Vector3(0.025,0.15,0.025),Color("98a2a4"))
		for dx in [-0.07,0.07]:
			_bag_part(bag,Vector3(dx,0.023,0),Vector3(0.03,0.046,0.045),Color("202227"))
	return actor

func _bag_part(root: Node3D, center: Vector3, size: Vector3, paint: Color) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = paint
	mesh.material = material
	instance.mesh = mesh
	instance.position = center
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)

func _market_crowd(view: Camera3D, quality: int, period: String) -> void:
	var limit: int = [4,8,14][quality]
	if period == "Night freight":
		limit = maxi(2,limit/3)
	elif period not in ["Morning rush","Evening peak"]:
		limit = maxi(3,limit*3/4)
	var nearby := view.global_position.distance_squared_to(Vector3(-79,1,74)) < 115.0*115.0
	if not nearby:
		limit = 0
	for i in range(limit,walkers.size()):
		walkers[i].hide()
	for i in limit:
		var actor := walkers[i] if i < walkers.size() else _traveller(i)
		var speed := 1.05+float(i%4)*0.105
		var distance := fposmod(street_time*speed+i*28.31,128.0)
		var z := 42.0+minf(distance,128.0-distance)
		var turn := smoothstep(63.1,64.9,distance)-smoothstep(127.1,128.9,distance)
		if distance < 0.9:
			turn = 1.0-smoothstep(127.1,128.9,distance+128.0)
		var x := lerpf(-78.16,-79.15,turn)+sin(distance*0.29+i)*0.12
		actor.position = Vector3(x,0.30,z)
		actor.visible = view.is_position_in_frustum(actor.global_position+Vector3.UP) and view.global_position.distance_squared_to(actor.global_position)<6400.0
		if not actor.visible:
			continue
		var phase := street_time*speed/0.58+i
		var step := sin(phase*PI)
		var foot := 0.26*cos(phase*PI)
		var yaw := PI*smoothstep(63.1,64.9,distance)+PI*smoothstep(127.1,128.9,distance)
		if distance < 0.9:
			yaw = -PI*(1.0-smoothstep(127.1,128.9,distance+128.0))
		actor.pose(People.HEIGHTS[actor.style],yaw,street_time+i,phase,0.04,
			Vector2(foot,maxf(0.0,-step)*0.10),Vector2(-foot,maxf(0.0,step)*0.10),1.0)

func _flock(quality: int) -> void:
	if birds == null:
		birds = MultiMeshInstance3D.new()
		var mesh := BoxMesh.new()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("303944")
		mesh.material = mat
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = 36
		birds.multimesh = batch
		birds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(birds)
	var count: int = [4,8,12][quality]
	birds.multimesh.visible_instance_count = count*3
	for i in count:
		var angle := street_time*0.215-i*0.067
		var radius := 34.0+(i%4)*1.9
		var center := Vector3(-31+radius*sin(angle),22.0+sin(angle*3+i)+0.48*i,33+radius*cos(angle))
		var flight := Basis(Vector3.UP,angle+PI/2)*Basis(Vector3.BACK,-0.23)
		birds.multimesh.set_instance_transform(i*3,Transform3D(flight*Basis.from_scale(Vector3(0.11,0.09,0.38)),center))
		var flap := 0.13+0.72*sin(street_time*18.0+i)*smoothstep(-0.35,0.5,sin(street_time*1.3+i))
		for wing in 2:
			var side := 2*wing-1
			var tilt := flight*Basis(Vector3.BACK,side*flap)
			var offset := tilt*Vector3(side*0.20,0,0)
			birds.multimesh.set_instance_transform(i*3+1+wing,Transform3D(tilt*Basis.from_scale(Vector3(0.42,0.034,0.16)),center+offset))

# The outer kerb lane is clear of the parked coaches and auto stand.
# Bake each silhouette once, then move the whole scooter and rider together.
func _scooter_mesh() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in [-0.61,0.61]:
		for i in 14:
			var angle := TAU*i/14.0
			var center := Vector3(0,0.265+0.21*cos(angle),z+0.21*sin(angle))
			_piece(mesh,center,Vector3(0.11,0.10,0.105),"202226",angle)
		_piece(mesh,Vector3(0,0.265,z),Vector3(0.125,0.28,0.28),"717776")
	_piece(mesh,Vector3(0,0.42,0),Vector3(0.37,0.12,1.12),"343c41")
	_piece(mesh,Vector3(0,0.59,-0.39),Vector3(0.45,0.25,0.84),"bb3f2b")
	_piece(mesh,Vector3(0,0.76,-0.34),Vector3(0.42,0.10,0.82),"332920")
	_piece(mesh,Vector3(0,0.74,0.46),Vector3(0.36,0.68,0.17),"bb3f2b",-0.23)
	_piece(mesh,Vector3(0,1.06,0.42),Vector3(0.62,0.07,0.11),"353739")
	_piece(mesh,Vector3(0,1.06,0.51),Vector3(0.19,0.14,0.09),"ffe8bb")
	_piece(mesh,Vector3(0,0.65,-0.83),Vector3(0.22,0.08,0.05),"e43523")
	_piece(mesh,Vector3(0,1.12,-0.095),Vector3(0.38,0.61,0.25),"36817e",0.16)
	_piece(mesh,Vector3(0,1.56,-0.015),Vector3(0.27,0.28,0.29),"252834")
	_piece(mesh,Vector3(0,1.54,0.13),Vector3(0.25,0.105,0.055),"546776")
	for side in [-1,1]:
		_piece(mesh,Vector3(side*0.17,0.87,0.02),Vector3(0.14,0.16,0.38),"27334c")
		_piece(mesh,Vector3(side*0.17,0.68,0.19),Vector3(0.13,0.4,0.14),"27334c")
		_piece(mesh,Vector3(side*0.22,1.19,0.18),Vector3(0.105,0.11,0.56),"36817e",0.52)
	mesh.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	mesh.set_material(material)
	return mesh.commit()

func _piece(surface: SurfaceTool, center: Vector3, size: Vector3, color: String, angle := 0.0) -> void:
	var cube := BoxMesh.new()
	cube.size = size
	var arrays := cube.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var basis := Basis(Vector3.RIGHT,angle)
	for index in arrays[Mesh.ARRAY_INDEX]:
		surface.set_color(Color(color))
		surface.add_vertex(center+basis*vertices[index])

func _two_wheelers(view: Camera3D, quality: int) -> void:
	if scooters == null:
		scooters = MultiMeshInstance3D.new()
		var fleet := MultiMesh.new()
		fleet.mesh = _scooter_mesh()
		fleet.transform_format = MultiMesh.TRANSFORM_3D
		fleet.instance_count = 10
		scooters.multimesh = fleet
		add_child(scooters)
	var count: int = [4,6,10][quality]
	var visible_count := 0
	for i in count:
		var side := 1 if i%2 else -1
		var speed := 10.5 if side == 1 else 9.1
		var z := wrapf(-side*street_time*speed+float(i/2)*70.0+side*12.0,-175.0,175.0)
		var pos := Vector3(75.46 if side == 1 else -73.67,0.06,z)
		if view.global_position.distance_squared_to(pos) > 130.0*130.0:
			continue
		var facing := Basis(Vector3.UP,PI if side==1 else 0.0)
		scooters.multimesh.set_instance_transform(visible_count,Transform3D(facing,pos))
		visible_count += 1
	scooters.multimesh.visible_instance_count = visible_count
