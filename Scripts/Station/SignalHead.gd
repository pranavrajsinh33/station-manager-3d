extends Node3D

const ASSET := preload("res://Models/Traffic/signal.glb")
var stop := StandardMaterial3D.new()
var proceed := StandardMaterial3D.new()
var green := true

func setup(lane: int, outbound: bool, length_m: float) -> void:
	var model := ASSET.instantiate() as Node3D
	add_child(model)
	var off := StandardMaterial3D.new()
	off.albedo_color = Color("182028")
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		var key := String(mesh.name).to_lower()
		if key.begins_with("lampred"):
			mesh.material_override = stop
		elif key.begins_with("lampgreen"):
			mesh.material_override = proceed
		elif key.begins_with("lampblue"):
			mesh.material_override = off
	for lamp in [stop,proceed]:
		lamp.emission_enabled = true
		lamp.emission_energy_multiplier = 1.0
	position = Vector3(RailLayout.x(lane,5.35),0,length_m*0.5+3 if outbound else -96.0)
	rotation.y = PI
	set_green(false)

func set_green(value: bool) -> void:
	if value == green:
		return
	green = value
	stop.albedo_color = Color("2e1011") if value else Color("ff0602")
	proceed.albedo_color = Color("03ff12") if value else Color("0c2519")
	stop.emission = Color.BLACK if value else stop.albedo_color
	proceed.emission = proceed.albedo_color if value else Color.BLACK
