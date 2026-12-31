class_name StaffAI
extends RefCounted

var role: String
var job := 0
var actor: Node3D
var remaining := 0.0
var home: Vector3

func _init(title: String, node: Node3D, base: Vector3) -> void:
	role = title
	actor = node
	home = base
	actor.position = base

func assign(issue: Dictionary) -> void:
	job = issue.id
	issue.assigned = true
	remaining = 4 if role=="Cleaner" else 6

func step(dt: float, director) -> void:
	var issue: Dictionary = director.find_issue(job)
	var target := home
	if not issue.is_empty():
		target = director.spot(issue) + Vector3(0,0,0.75)
	else:
		job = 0
	# Cross between platforms via the footbridge.
	var pos := actor.position
	var entry := RailLayout.stairs(pos.x)
	var exit_x := RailLayout.stairs(target.x)
	if pos.y>=8.62:
		if absf(pos.x-exit_x)>0.05:
			target = Vector3(exit_x,8.66,-39)
		else:
			target = Vector3(exit_x,1.4,-25)
	elif entry!=exit_x:
		var bottom := Vector3(entry,1.4,-25)
		target = Vector3(entry,8.66,-39) if pos.y>1.41 or pos.distance_to(bottom)<0.1 else bottom
	elif pos.y>1.41:
		target = Vector3(exit_x,1.4,-25)
	actor.position = pos.move_toward(target,dt*5.5)
	if job and actor.position.distance_to(director.spot(issue)) < 1:
		remaining -= dt
		actor.rotation.x = sin(remaining*6)*0.18
		if remaining<=0:
			director.resolve(job)
			job = 0
			actor.rotation.x = 0
