extends Node3D

# The shoe rides on the contact wire. Articulation stays independent of
# the vehicle body's suspension and follows the actual crossover centreline.
const Paint := preload("res://Scripts/Station/SurfaceLibrary.gd")
var arms: Array[MeshInstance3D] = []
var shoe: MeshInstance3D
var arc: MeshInstance3D
var base_y := 4.45
var seed_offset := 0
var metal := Paint.enamel(Color("53382d"))

func _bar(size: Vector3, material: Material) -> MeshInstance3D:
	var bar := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	bar.mesh = mesh
	bar.visibility_range_end = 135.0
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bar)
	return bar

func build(roof: float, serial: int) -> void:
	base_y = clampf(roof-0.12,4.02,5.30)
	seed_offset = serial*37
	var insulator := Paint.enamel(Color("424951"))
	var base := _bar(Vector3(1.38,0.12,1.85),insulator)
	base.position.y = base_y
	for i in 4:
		arms.append(_bar(Vector3(0.058,0.058,1.0),metal))
	shoe = _bar(Vector3(1.92,0.075,0.22),insulator)
	arc = _bar(Vector3(0.055,0.17,0.055),Paint.enamel(Color("a6ddff"),10.0))
	arc.rotation.z = 0.5
	arc.hide()
	follow_wire(0.0,0.0,0.0)

func _link(bar: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var delta := b-a
	bar.transform = Transform3D(Basis(Quaternion(Vector3.BACK,delta.normalized()))*Basis.from_scale(Vector3(1,1,delta.length())),(a+b)*0.5)

func follow_wire(offset: float, distance: float, speed: float) -> void:
	var lateral := clampf(offset,-0.85,0.85)
	shoe.position = Vector3(lateral,6.26,0)
	for i in 2:
		var x := -0.37 if i == 0 else 0.37
		var elbow := Vector3(x+lateral*0.5,(base_y+6.26)*0.5,-1.12)
		_link(arms[i*2],Vector3(x,base_y,0.66),elbow)
		_link(arms[i*2+1],elbow,shoe.position+Vector3.RIGHT*x)
	# Distance-based brief flashes also freeze correctly when paused.
	var phase := fposmod(distance+seed_offset,187.0)
	arc.visible = speed > 11.0 and phase < 1.05
	if arc.visible:
		arc.position = shoe.position+Vector3(phase*0.11,0.095,0)
