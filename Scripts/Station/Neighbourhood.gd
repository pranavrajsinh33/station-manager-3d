extends RefCounted

var site
var rng := RandomNumberGenerator.new()
var foliage := []
var shift := 0.0

func part(key: String, x: float,y: float,z: float,w: float,h: float,d: float,angle := 0.0) -> void:
	site._part(key,Vector3(x+shift,y,z),Vector3(w,h,d),angle)

func signboard(text: String,x: float,y: float,z: float,side: int,scale_m: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = Vector3(x+shift,y,z)
	label.rotation.y = side*PI/2
	label.modulate = Color("1a2428")
	label.pixel_size = scale_m
	label.font_size = 54
	label.outline_size = 0
	label.visibility_range_end = 90
	site.add_child(label)

func populate(station) -> void:
	site = station
	rng.seed = int(site.location.seed)
	var palette := {
		"terracotta":"c66342","cream":"dcb473","mint":"529b92","ochre":"dd913f",
		"asphalt":"414649","taxi":"247455","rubber":"191e22","awning":"9f3833",
		"brick":"935643","lit":"ffdb9a","bark":"675442"
	}
	for key in palette:
		site._material(key,palette[key])
	site.materials.lit.emission_enabled = true
	site.materials.lit.emission = Color("fcbd72")
	var style: String = site.location.style
	site._material("water","077eab",0.13,0.2)
	site._material("park","427d44")
	for side in [-1,1]:
		shift = side*RailLayout.EDGE
		part("asphalt",side*28,0.01,0,12,0.06,374)
		for z in range(-180,181,6):
			part("slab",side*28,0.055,z,0.14,0.015,3)
			part("paving",side*21,0.12,z,2,0.28,6)
			part("paving",side*35,0.12,z,2,0.28,6)
			for k in 6:
				part("warning" if k%2 else "rubber",side*22,0.15,z+k,0.18,0.28,1)
			var hall_opening: bool = site.location.code=="ADI" and side==-1 and z>=36 and z<=66
			if abs(z)>12 and not hall_opening:
				part("brick",side*18,0.96,z,0.32,1.95,6)
				part("cream",side*18,2,z,0.46,0.12,6)
				part("cream",side*18,1.05,z-3,0.55,2.14,0.55)
		for z in range(-160,161,16):
			part("steel",side*21,3.6,z,0.13,7.2,0.13)
			part("steel",side*22,7.15,z,2.1,0.1,0.14)
			part("lamp",side*23,7.08,z,0.96,0.12,0.42)
			if abs(z)>10:
				# Move trees across the road at the hall without changing the city seed.
				var near_hall: bool = site.location.code=="ADI" and side==-1 and z+5>=33 and z+5<=67
				_tree(side*36.0 if near_hall else side*19.8,z+5)
			_tree(side*35,z-2)
		if side == -1 and style in ["river","coast","garden","hills"]:
			_landscape(style)
			continue
		for z in range(-165,166,15):
			if side == -1 and abs(z) <= 30 and style in ["clock","arches","fort","palace"]:
				continue
			if abs(z)>10 and rng.randf()<0.19:
				_tree(side*42,z)
				continue
			_block(side,z)
		for z in range(-180,181,24):
			var h := rng.randf_range(19,58)
			part("paving",side*72,h/2,z,23,h,21)
			for level in range(4,int(h),4):
				part("frame",side*60.4,level,z,0.3,1.5,19)
		for j in 3:
			var z := (j-1)*5
			part("cream",side*17,1.54,z,3.5,3.1,4.8)
			part("frame",side*15.2,1.55,z,0.14,2,4.1)
			part("wood",side*14.94,1.04,z,0.72,0.14,4.2)
			part("warning",side*15.1,2.84,z,0.16,0.72,4.75)
			signboard(["CHAI  •  COFFEE","TICKETS","BOOK STALL"][j],side*15,2.84,z,-side,0.008)
			for n in 10:
				part("awning" if n%2 else "cream",side*14.68,2.41,z-2.16+n*0.48,1.25,0.085,0.48,side*0.21)
			part("terracotta",side*17,3.23,z,4.1,0.19,5)
		for z in [-27,27]:
			part("warning",side*12.9,3.05,z,0.16,1.18,5.8)
			for dz in [-2.57,2.57]:
				part("rubber",side*12.9,2.28,z+dz,0.11,2,0.11)
			signboard(site.location.name.to_upper(),side*12.79,3.05,z,-side,0.009)
	site.add_child(site.traffic)
	if style in ["clock","arches","fort","palace"]:
		shift = -RailLayout.EDGE
		_facade(style)
	shift = 0.0
	_bridge()
	_tunnel_portals()
	for z in [-1,1]:
		for i in range(-7,8):
			var h := rng.randf_range(9,38)
			part("cream",i*18,h/2,z*228,16,h,16)
			for level in range(3,int(h),3):
				part("frame",i*18,level,z*219.9,14,1.3,0.2)
	_canopies()

func _tunnel_portals() -> void:
	# Multi-track cut-and-cover portals at both corridor ends so trains emerge
	# from and disappear into real dark tunnels instead of popping in/out of void.
	for dir in [-1, 1]:
		var face_z: float = float(dir) * 192.0
		var deep_z: float = float(dir) * 224.0
		# Retaining wall piers between and outside the 4 track pairs.
		for pier_x in [-61.0, -28.0, 0.0, 28.0, 61.0]:
			var pier_w := 28.4 if absf(pier_x) > 50.0 else 18.4
			part("paving", pier_x, 4.9, face_z + dir * 2.0, pier_w, 9.8, 4.0)
			part("jct_frame", pier_x, 9.9, face_z + dir * 2.0, pier_w + 0.4, 0.6, 4.5)
		# Continuous concrete lintel / deck across the entire corridor above the portals.
		part("paving", 0.0, 8.9, face_z + dir * 16.0, 155.0, 2.2, 32.0)
		part("jct_cream", 0.0, 10.1, face_z + dir * 0.4, 155.6, 0.45, 0.9)
		part("jct_frame", 0.0, 10.6, face_z + dir * 0.6, 155.0, 0.9, 0.35)
		# Dark recessed tunnel chamber for each pair of running lines.
		for pair in range(1, RailLayout.COUNT + 1, 2):
			var base := RailLayout.origin(pair)
			# Yellow/black railway hazard stripe on portal lintel.
			part("jct_warning", base, 7.65, face_z - dir * 0.08, 9.8, 0.42, 0.18)
			for side in [-1, 1]:
				part("rubber", base + side * 4.8, 3.9, face_z + dir * 16.0, 0.6, 7.8, 32.0)
			# Dark ceiling and back baffle wall inside the tunnel so nothing peeks through.
			part("rubber", base, 7.7, face_z + dir * 16.0, 10.2, 0.5, 32.0)
			part("rubber", base, 3.9, deep_z + dir * 16.0, 10.2, 7.8, 1.2)
			# Inner shadow skirt right past the portal lip.
			part("rubber", base, 3.9, face_z + dir * 1.4, 9.6, 7.6, 0.6)

func _block(side: int,z: float) -> void:
	var floors := rng.randi_range(2,8)
	var finish: String = ["cream","terracotta","mint","ochre"][rng.randi_range(0,3)]
	var h := floors*3.15
	part(finish,side*45,h/2,z,16,h,14)
	part("slab",side*45,h,z,16.8,0.32,14.8)
	part("rubber",side*41,h+1.1,z-3,2.1,2.2,2.1)
	part("steel",side*44,h+2,z+3,0.06,4,0.06)
	for floor_index in floors:
		var y := floor_index*3.15
		for dz in [-5,-2,2,5]:
			part("lit" if rng.randf()<0.16 else "frame",side*36.94,y+1.62,z+dz,0.16,1.76,1.63)
		if floor_index>0:
			part("slab",side*36.3,y,z,1.55,0.2,7)
			part(finish,side*35.6,y+0.49,z,0.14,0.85,7)
			part("steel",side*35.6,y+1.1,z,0.07,0.07,7)
			part("slab",side*36.7,y+0.82,z+5,0.58,0.67,1.04)

func _tree(x: float,z: float) -> void:
	var h := rng.randf_range(4.3,7.4)
	part("bark",x,h*0.43,z,0.32,h*0.86,0.32)
	for i in 6:
		var angle := i*TAU/5
		var r := rng.randf_range(1.3,2.35)
		var pos := Vector3(x+cos(angle)*1.35,h+rng.randf_range(-1,1),z+sin(angle)*1.35)
		if i == 5:
			pos = Vector3(x,h+1.3,z)
		pos.x += shift
		foliage.append(Transform3D(Basis.from_scale(Vector3(r,r*1.17,r)),pos))

func _canopies() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1
	sphere.height = 2
	sphere.radial_segments = 10
	sphere.rings = 5
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	sphere.material = mat
	var mesh := MultiMesh.new()
	mesh.mesh = sphere
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	mesh.instance_count = foliage.size()
	for i in foliage.size():
		mesh.set_instance_transform(i,foliage[i])
		mesh.set_instance_color(i,Color("304f36").lerp(Color("809447"),rng.randf()))
	var trees := MultiMeshInstance3D.new()
	trees.multimesh = mesh
	site.add_child(trees)

func _bridge() -> void:
	part("frame",0,8.4,-39,112,0.54,3.4)
	part("accent",0,11.68,-39,112,0.2,3.9)
	for x in range(-56,57,2):
		for dz in [-1.6,1.6]:
			part("steel",x,10,-39+dz,0.12,3.35,0.12)
			part("steel",x,10,-39+dz,0.085,3.57,0.085,0.56 if x%4 else -0.56)
	for s in [-1,1]:
		part("steel",0,9.76,-39+s*1.6,112,0.09,0.11)
	for stair in RailLayout.STAIRS:
		part("frame",stair,4.8,-39,0.48,7.2,2.6)
		part("slab",stair,1.21,-23.65,2.6,0.34,3)
		for i in 40:
			var h := 7.28*(40-i)/40
			part("slab",stair,1.38+h/2,-37.15+i*0.31,2.2,h,0.31)
			for dx in [-1,1]:
				part("steel",stair+dx,1.88+h,-37.15+i*0.31,0.06,1,0.06)
				part("frame",stair+dx,2.38+h,-37.15+i*0.31,0.09,0.09,0.36)

func _landscape(style: String) -> void:
	if style in ["river","coast"]:
		part("water",-133,0.035,0,192,0.08,390)
		part("steel",-36,0.89,0,0.13,0.11,370)
		for z in range(-184,185,4):
			part("frame",-36,0.42,z,0.1,0.85,0.1)
		for z in range(-140,140,36):
			var x := rng.randf_range(-90,-54)
			part("sign",x,0.44,z,3,0.84,10)
			part("slab",x,1.3,z,2.57,1.01,5)
			part("accent",x,1.94,z,2.82,0.32,5.55)
			part("frame",x,3.1,z,0.12,2.5,0.12)
		if style == "river":
			part("frame",-96,7,-52,120,0.94,10)
			for x in range(-150,-36,6):
				var h := 9+12*sin((x+150)*PI/114)
				for z in [-56, -48]:
					part("steel",x,7+h/2,z,0.3,h,0.3)
					part("steel",x,7+h,z,6.5,0.55,0.48)
					part("steel",x+3,7+h/2,z,0.3,sqrt(h*h+36),0.3,atan2(6,h))
		else:
			for z in range(-120,121,14):
				_tree(-38,z)
		return
	part("park",-94,0.035,0,115,0.08,362)
	for z in range(-155,156,8):
		_tree(rng.randf_range(-57,-38),z)
		_tree(rng.randf_range(-71,-58),z+4)
		if style == "garden":
			part("awning",-42,0.46,z,2,0.84,4)
			part("warning",-46,0.46,z,2,0.84,4)
		else:
			var hill := MeshInstance3D.new()
			var dome := SphereMesh.new()
			dome.radius = 1
			dome.height = 2
			dome.radial_segments = 16
			dome.rings = 8
			dome.material = site.materials.park
			hill.mesh = dome
			hill.position = Vector3(rng.randf_range(-139,-101),-4,z)
			hill.scale = Vector3(49,rng.randf_range(21,55),32)
			site.add_child(hill)

func _facade(style: String) -> void:
	part("accent",-45,5.6,0,14,11.2,72)
	part("cream",-44.8,11.3,0,14.9,0.5,72.4)
	for z in range(-33,34,6):
		part("sign",-37.85,3.36,z,0.4,6.74,4.2)
		part("cream",-37.76,7.1,z,0.6,0.47,5.97)
		part("frame",-37.8,9.05,z,0.5,2.6,2.4)
		for side in [-1,1]:
			part("cream",-37.56,3.43,z+side*2.18,0.55,6.86,0.32)
		for i in 13:
			var theta := i*PI/12
			part("cream",-37.49,5.05+1.68*sin(theta),z+2*cos(theta),0.41,0.42,0.54)
	for z in [-30,0,30]:
		var h := 25 if z == 0 and style=="clock" else 16
		part("accent",-39,h*0.5,z,7,h,7)
		part("cream",-39,h,z,7.7,0.5,7.7)
		if style == "fort":
			for i in range(-3,4,2):
				part("accent",-35.5,h+0.8,z+i,0.8,1.4,1)
		else:
			var roof := MeshInstance3D.new()
			var dome := SphereMesh.new()
			dome.radius = 3.58
			dome.height = 7.16
			dome.material = site.materials.ochre
			roof.mesh = dome
			roof.position = Vector3(-39+shift,h,z)
			site.add_child(roof)
		if h==25:
			part("cream",-35.4,20,z,0.3,4.6,4.6)
			part("rubber",-35.2,20.75,z,0.16,1.6,0.13)
			part("rubber",-35.2,20,z+0.55,0.16,0.13,1.24)
