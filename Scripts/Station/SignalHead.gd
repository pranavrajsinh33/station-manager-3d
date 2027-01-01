extends Node3D

const ASSET := preload("res://Models/Traffic/signal.glb")
const SURFACES := preload("res://Scripts/Station/SurfaceLibrary.gd")
var stop := SURFACES.enamel(Color.BLACK)
var proceed := SURFACES.enamel(Color.BLACK)
var green := true
var glint := MeshInstance3D.new()
var reflected := ShaderMaterial.new()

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
	# A narrow additive pool follows the actual lamp aspect on wet ballast.
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.75,9.0)
	reflected.shader = preload("res://Shaders/WetSignal.gdshader")
	plane.material = reflected
	glint.mesh = plane
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glint.visibility_range_end = 135.0
	add_child(glint)
	glint.position = transform.basis.inverse()*Vector3(RailLayout.rail(lane)-position.x+RailLayout.side(lane)*0.87,0.485,-direction*2.1)
	glint.hide()
	set_green(false)

func set_wetness(amount: float) -> void:
	glint.visible = amount>0.08
	reflected.set_shader_parameter("damp",amount)

func set_green(value: bool) -> void:
	if value == green:
		return
	green = value
	reflected.set_shader_parameter("clear_signal",value)
	stop.set_shader_parameter("tint",Color("2e1011") if value else Color("ff0602"))
	proceed.set_shader_parameter("tint",Color("03ff12") if value else Color("0c2519"))
	stop.set_shader_parameter("glow",0.0 if value else 1.0)
	proceed.set_shader_parameter("glow",1.0 if value else 0.0)
