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

func advance(seconds: float) -> void:
	for i in moving.size():
		moving[i].position.z = wrapf(moving[i].position.z+speeds[i]*seconds,-175,175)
