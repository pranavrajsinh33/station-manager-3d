extends RefCounted

const SURFACES := preload("res://Scripts/Station/SurfaceLibrary.gd")

func build(site) -> void:
	_ridges(site)
	var river := MeshInstance3D.new()
	river.name = "Sabarmati"
	var plane := PlaneMesh.new()
	plane.size = Vector2(86,480)
	plane.subdivide_width = 80
	plane.subdivide_depth = 300
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://Shaders/River.gdshader")
	plane.material = mat
	river.mesh = plane
	river.position = Vector3(-138,0.28,0)
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	site.add_child(river)
	for bank in [-1,1]:
		site._part("park",Vector3(-138+bank*47.5,0.21,0),Vector3(9,0.5,480))
		site._part("brick",Vector3(-138+bank*43.1,0.3,0),Vector3(0.3,0.8,480))
	for i in range(-6,4):
		var x := -107.0-13.0*posmod(i,3)
		var z := i*48.0+68.0
		if z>220:
			continue
		var paint := "accent" if i%2 else "terracotta"
		site._part(paint,Vector3(x,0.45,z),Vector3(3,0.52,10))
		site._part("cockpit",Vector3(x,0.73,z),Vector3(2.83,0.09,9.6))
		for side in [-1,1]:
			site._part("wood",Vector3(x+side*1.44,0.91,z),Vector3(0.14,0.52,10))
			site._part("wood",Vector3(x,0.91,z+side*4.9),Vector3(2.8,0.52,0.18))
			site._part("wood",Vector3(x,1.05,z+side*3.2),Vector3(2.8,0.11,0.52))
			for end in [-1,1]:
				site._part("steel",Vector3(x+side*1.31,1.82,z+end*2),Vector3(0.09,1.92,0.09))
		site._part("cream",Vector3(x,2.83,z),Vector3(3.12,0.14,4.8))
		site._part(paint,Vector3(x,2.96,z),Vector3(3.18,0.15,4.84))

func _ridges(site) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 4883
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.008
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 6
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 288
	const ROWS := 28
	for row in ROWS+1:
		var u := float(row)/ROWS
		for i in STEPS+1:
			var angle := TAU*float(i%STEPS)/STEPS
			var v := Vector2(cos(angle),sin(angle))*(242.0+u*142.0)
			var ridge := clampf(0.52+noise.get_noise_2d(v.x,v.y)*0.54,0.0,1.0)
			var y := -3.0+pow(sin(PI*u) if row<ROWS else 0.0,0.85)*(24.0+ridge*94.0)
			if v.y<0:
				y = lerpf(-3.0,y,smoothstep(57.0,109.0,absf(v.x)))
			surface.add_vertex(Vector3(v.x,y,v.y))
			if row>0 and i>0:
				var b := row*(STEPS+1)+i
				var a := b-STEPS-1
				for index in [a-1,b-1,b,a-1,b,a]:
					surface.add_index(index)
	surface.generate_normals()
	var hills := MeshInstance3D.new()
	hills.name = "Horizon"
	hills.mesh = surface.commit()
	hills.material_override = SURFACES.surface("ridge",site.materials.ridge)
	hills.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	site.add_child(hills)
