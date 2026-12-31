extends Node3D

# The imported skins use a one-metre reference height and face local +Z.
const LEG := 0.237
const BONES := ["Pelvis","Chest","Head","ThighR","ShinR","FootR","ArmR","ForearmR",
	"ThighL","ShinL","FootL","ArmL","ForearmL"]
var rig: Skeleton3D
var joints := PackedInt32Array()
var stature: float
var style: int

func setup(asset: PackedScene, variant: int) -> void:
	style = variant
	var model := asset.instantiate() as Node3D
	preload("res://Scripts/Station/SurfaceLibrary.gd").paint_import(model)
	add_child(model)
	rig = model.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	for bone in BONES:
		joints.append(rig.find_bone(bone))
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.visibility_range_end = 95.0

func _rotate(index: int, angle: float) -> void:
	rig.set_bone_pose_rotation(joints[index],Quaternion(Vector3.RIGHT,angle))

# Alternate planted feet. Keep the ankle fixed in world space through the
# stance half of a stride, lifting the leading shoe above the door sill.
func pose(height_m: float, heading: float, time: float, phase: float, lean: float,
		left: Vector2, right: Vector2, motion: float) -> void:
	rotation.y = heading
	stature = height_m
	scale = Vector3.ONE*stature
	var swing := cos(phase*PI)*motion
	var breath := sin(time*2.25)*0.007
	var dip := 0.008+0.026*motion*pow(cos(phase*PI),2)
	var pelvis := Vector3(0.011*swing,0.522-dip,0)
	rig.set_bone_pose_position(joints[0],pelvis)
	rig.set_bone_pose_rotation(joints[1],Quaternion.from_euler(Vector3(lean+breath,0.085*swing,0.022*swing)))
	rig.set_bone_pose_rotation(joints[2],Quaternion.from_euler(Vector3(-lean*0.5,-0.055*swing+0.05*sin(time*1.6),0)))
	_leg(3,right,pelvis.y,swing,lean)
	_leg(8,left,pelvis.y,-swing,lean)

func _leg(index: int, foot: Vector2, hip: float, swing: float, lean: float) -> void:
	var forward := foot.x/stature
	var down := hip-0.048-foot.y/stature
	var bend := acos(clampf(Vector2(forward,down).length()/(2*LEG),0.15,1.0))
	var thigh := -atan2(forward,down)-bend
	_rotate(index,thigh)
	_rotate(index+1,2*bend)
	_rotate(index+2,-thigh-2*bend)
	# Respect folded hands and draped clothing in the original poses.
	if style != 0 and style != 6:
		var amplitude := 0.09 if style==4 else 0.28
		_rotate(index+3,amplitude*swing-lean*0.75)
		_rotate(index+4,-0.13-0.075*absf(swing)-lean*0.65)
