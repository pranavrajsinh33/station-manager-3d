extends RefCounted

# West of the station entrance, between the footpath and the river walk.
const GU := preload("res://Models/Station/Fonts/NotoSansGujarati.ttf")
const HI := preload("res://Models/Station/Fonts/NotoSansDevanagari.ttf")
const EN := preload("res://Assets/Fonts/ui_bold.ttf")
var site
var wheels: Array[Transform3D] = []

func box(key: String, x: float, y: float, z: float, w: float, h: float, d: float, tilt := 0.0) -> void:
	site._part(key,Vector3(x,y,z),Vector3(w,h,d),tilt)

func lettering(words: String, font: Font, x: float, y: float, z: float, width: float) -> void:
	var label := Label3D.new()
	label.text = words
	label.font = font
	label.font_size = 64
	label.pixel_size = minf(0.011,width/maxf(1.0,font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,64).x))
	label.position = Vector3(x,y,z)
	label.rotation.y = PI/2
	label.outline_size = 2
	label.modulate = Color("fff3c8")
	label.visibility_range_end = 105.0
	label.visibility_range_end_margin = 8.0
	site.add_child(label)

func build(station) -> void:
	site = station
	box("slab",-84.0,0.1,74,16,0.32,72)
	box("paving",-84.0,0.28,74,15.5,0.04,71.6)
	for i in 6:
		_shop(i,43.5+i*11.6)
	for i in 5:
		_rickshaw(57.5+i*3.65)
	# Painted crossing and a continuous path between the two kerbs.
	for i in 11:
		box("slab",-64.6-i*1.08,0.077,50,0.56,0.018,3.9)
	for z in [54.5,76.0]:
		box("frame",-75.75,1.79,z,0.085,3.3,0.085)
		box("taxi",-75.7,3.1,z,0.1,0.75,2.45)
		lettering("AUTO • GJ 01",EN,-75.63,3.1,z,2.25)
	for z in [61.0,84.5,99.0]:
		box("wood",-80.4,0.76,z,0.6,0.12,2.8)
		box("wood",-80.65,1.12,z,0.09,0.47,2.8)
		for dz in [-1,1]:
			box("frame",-80.4,0.51,z+dz,0.47,0.46,0.1)
	_wheels()

func _shop(i: int, z: float) -> void:
	var paint: String = ["ochre","mint","terracotta","cream","mint","ochre"][i]
	var trim: String = ["awning","taxi","frame","awning","frame","taxi"][i]
	var floors: int = [2,1,3,2,1,2][i]
	var roof := 4.3+3.1*floors
	box(paint,-86,roof/2.0,z,8,roof,11.2)
	box("cream",-86,roof,z,8.6,0.25,11.55)
	box("brick",-82.05,roof+0.42,z,0.22,0.8,11.2)
	box("rubber",-87,roof+0.92,z-3,1.8,1.7,2)
	for j in 3:
		box("frame",-87,roof+0.43+0.52*j,z-3,1.87,0.08,2.07)
	for level in floors:
		var y := 4.2+level*3.1
		box("cream",-81.46,y,z,1.35,0.15,10.75)
		for k in 4:
			var dz := z-3.9+2.6*k
			box("wood",-81.95,y+1.47,dz,0.18,2.43,1.94)
			box("lit" if (i+k+level)%4 == 0 else "frame",-81.84,y+1.48,dz,0.08,2.16,1.7)
			box("cream",-81.77,y+1.48,dz,0.07,2.17,0.06)
			for sign_x in [-1,1]:
				box(trim,-81.73,y+1.48,dz+sign_x*1.02,0.27,2.2,0.29)
		for k in 19:
			box("frame",-80.85,y+0.52,z-5.13+k*0.57,0.055,1.02,0.055)
		box("wood",-80.85,y+1.04,z,0.11,0.1,10.5)
		if (level+i)%2 == 0:
			for k in 4:
				box(["awning","mint","warning","cream"][k],-80.76,y+0.7,z+1.2+k*0.94,0.04,0.82-0.09*k,0.79)
	box("cockpit",-81.9,1.64,z,0.24,2.8,10.2)
	box(trim,-81.69,3.56,z,0.32,1.06,10.8)
	var names := ["અમદાવાદ ચા ઘર","काठियावाड़ी भोजनालय","KALUPUR  •  TRAVELS","તાજા ફળ અને રસ","पुस्तक भंडार","SABARMATI   LODGE"]
	lettering(names[i],[GU,HI,EN][i%3],-81.50,3.55,z,9.8)
	for k in 22:
		box(trim if k%2 else "cream",-80.91,2.85,z-5.25+k*0.5,2.04,0.09,0.50,-0.16)
		box(trim if k%2 else "cream",-79.92,2.59,z-5.25+k*0.5,0.06,0.24,0.50)
	box("lamp",-81.16,2.68,z,0.11,0.08,3.4)
	box("wood",-81.0,0.8,z-1.8,1.12,1.0,5.9)
	box("cream",-80.99,1.34,z-1.8,1.25,0.09,6.05)
	for k in 10:
		var height := 0.16+0.07*((k+i)%4)
		box(["terracotta","steel","warning","mint"][k%4],-80.81,1.39+height/2,z-4.15+0.5*k,0.31,height,0.31)
	for dz in [-5.1,1.9,5.1]:
		box("cream",-81.64,1.56,z+dz,0.38,2.65,0.28)

func _rickshaw(z: float) -> void:
	var x := -75.10
	box("rubber",x,0.4,z,1.24,0.15,2.24)
	box("taxi",x,0.67,z-0.48,1.36,0.48,1.38)
	box("taxi",x,0.76,z+0.84,1.23,0.62,0.47)
	box("warning",x,1.08,z+0.84,1.24,0.1,0.48)
	box("frame",x,1.37,z+0.82,1.15,0.54,0.045)
	box("rubber",x,0.96,z-0.65,1.18,0.16,0.53)
	box("cockpit",x,1.19,z-0.98,1.21,0.47,0.11)
	box("rubber",x,0.76,z+0.34,0.66,0.16,0.42)
	box("warning",x,1.72,z-0.14,1.42,0.2,2.18)
	box("warning",x,1.85,z-0.14,1.22,0.09,2.0)
	box("warning",x,1.34,z-1.13,1.36,0.86,0.13)
	box("frame",x,1.38,z-1.21,0.89,0.33,0.04)
	box("lamp",x,0.91,z+1.09,0.26,0.17,0.06)
	box("warning",x,0.58,z-1.19,0.41,0.14,0.04)
	for side in [-1,1]:
		for dz in [-0.89,0.8]:
			box("warning",x+side*0.62,1.32,z+dz,0.065,0.71,0.08)
		box("awning",x+side*0.54,0.68,z-1.19,0.12,0.21,0.05)
		box("rubber",x+side*0.73,1.32,z+0.8,0.13,0.14,0.07)
		_wheel(x+side*0.65,z-0.72)
	_wheel(x,z+1.05)

func _wheel(x: float,z: float) -> void:
	wheels.append(Transform3D(Basis(Vector3.BACK,PI/2),Vector3(x,0.30,z)))
	box("steel",x,0.30,z,0.19,0.17,0.17)

func _wheels() -> void:
	var tyre := CylinderMesh.new()
	tyre.top_radius = 0.24
	tyre.bottom_radius = 0.24
	tyre.height = 0.17
	tyre.radial_segments = 12
	tyre.material = site.materials.rubber
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = tyre
	batch.instance_count = wheels.size()
	for i in wheels.size():
		batch.set_instance_transform(i,wheels[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.visibility_range_end = 125.0
	site.add_child(node)
