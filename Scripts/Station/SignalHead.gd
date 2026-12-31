extends Node3D

const ASSET := preload("res://Models/Traffic/signal.glb")
const SURFACES := preload("res://Scripts/Station/SurfaceLibrary.gd")
var stop := SURFACES.enamel(Color.BLACK)
var proceed := SURFACES.enamel(Color.BLACK)
var green := true

func setup(lane: int, outbound: bool, length_m: float, direction: int) -> void:
	var model := ASSET.instantiate() as Node3D
	preload("res://Scripts/Station/SurfaceLibrary.gd").paint_import(model)
	add_child(model)
	var off := SURFACES.enamel(Color("182028"))
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		var key := String(mesh.name).to_lower()
		if key.begins_with("lampred"):
			mesh.material_override = stop
		elif key.begins_with("lampgreen"):
			mesh.material_override = proceed
		elif key.begins_with("lampblue"):
			mesh.material_override = off
	position = Vector3(RailLayout.x(lane,5.35),0,direction*(length_m*0.5+3 if outbound else RailLayout.OUTER+2.0))
	rotation.y = PI if direction==1 else 0.0
	set_green(false)

func set_green(value: bool) -> void:
	if value == green:
		return
	green = value
	stop.set_shader_parameter("tint",Color("2e1011") if value else Color("ff0602"))
	proceed.set_shader_parameter("tint",Color("03ff12") if value else Color("0c2519"))
	stop.set_shader_parameter("glow",0.0 if value else 1.0)
	proceed.set_shader_parameter("glow",1.0 if value else 0.0)
