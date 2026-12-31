extends RefCounted

const HALL := preload("res://Models/Station/indian-railway-station.glb")
const GUJARATI := preload("res://Models/Station/Fonts/NotoSansGujarati.ttf")
const HINDI := preload("res://Models/Station/Fonts/NotoSansDevanagari.ttf")
const INK := Color("141b20")
const HALL_CENTER := Vector3(-55.25,3.84,50.0)

func populate(site) -> void:
	# Separate batches keep the existing lightmapped platform shells intact.
	site._material("adi_enamel","ffc72e",0.06,0.41)
	site._material("adi_ink","16212a",0.28,0.46)
	site._material("adi_ivory","f4e8ce",0.12,0.5)
	site._material("adi_red","ae422e",0.06,0.7)
	site._material("adi_trim","25677a",0.46,0.38)
	site._material("adi_ribs","81a5b0",0.55,0.42)
	site._material("adi_tactile","fbb728")
	site.materials.adi_enamel.emission_enabled = true
	site.materials.adi_enamel.emission = Color("ffbf27")
	site.materials.adi_enamel.emission_energy_multiplier = 0.28
	_hall(site)
	for platform in site.location.platforms:
		var lane := int(platform.id)
		var length_m := float(platform.length_m)
		_edge(site,lane,length_m)
		_shelter(site,lane)
		_nameboard(site,lane,length_m*0.5-5.0)

func _hall(site) -> void:
	# Mint's mesh faces +Z. Its platform apron is just below the existing
	# walking surface. The stair and truss remain behind the track clearance.
	var hall := HALL.instantiate() as Node3D
	preload("res://Scripts/Station/SurfaceLibrary.gd").paint_import(hall,true)
	hall.name = "AhmedabadPlatformHall"
	hall.rotation.y = PI/2
	hall.scale = Vector3(13.8,9.6,7.15)
	hall.position = HALL_CENTER
	site.add_child(hall)
	site._part("adi_red",Vector3(-59.0,0.68,51.4),Vector3(6.5,1.36,24.1))
	site._part("adi_ivory",Vector3(-59.0,1.37,51.4),Vector3(6.5,0.05,24.1))
	# A low enamel fascia along the imported shelter, facing the trains.
	var panel := Vector3(-51.14,5.22,51.4)
	site._part("adi_ink",panel,Vector3(0.14,0.83,9.0))
	site._part("adi_enamel",panel+Vector3(0.078,0,0),Vector3(0.035,0.72,8.87))
	_letter(site,"AHMEDABAD   JN.    •    PF  1",panel+Vector3(0.11,0,0),PI/2,0.50)
	for dz in [-4.15,4.15]:
		site._part("adi_ink",panel+Vector3(-0.06,0.59,dz),Vector3(0.07,0.58,0.065))
	# Let the existing platform picker work when a tap lands on the hall.
	var body := StaticBody3D.new()
	body.position = Vector3(-59.0,3.62,51.4)
	body.set_meta("platform_id",1)
	body.set_meta("description","Ahmedabad Junction • Platform 1")
	var shape := BoxShape3D.new()
	shape.size = Vector3(6.15,6.35,22.9)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	site.add_child(body)

func _edge(site,lane: int,length_m: float) -> void:
	# The textured cap sits just above the original painted safety line.
	site._part("adi_tactile",Vector3(RailLayout.x(lane,5.1),1.41,0),Vector3(0.37,0.016,length_m))
	var x := RailLayout.x(lane,4.255)
	for i in range(0,int(length_m),2):
		var z := float(i)-length_m*0.5+1.0
		var paint := "adi_red" if i%4==0 else "adi_ivory"
		site._part(paint,Vector3(x,1.135,z),Vector3(0.062,0.235,1.988))
	site._part("adi_ivory",Vector3(x,1.29,0),Vector3(0.073,0.065,length_m))

func _shelter(site,lane: int) -> void:
	var center := RailLayout.x(lane,9.1)
	var side := RailLayout.side(lane)
	for wing in [-1,1]:
		var rim: float = center+wing*4.07
		site._part("adi_trim",Vector3(rim,6.44,0),Vector3(0.15,0.41,68.1))
		site._part("adi_ivory",Vector3(rim+wing*0.083,6.49,0),Vector3(0.028,0.063,68.1))
		# Longitudinal standing seams leave the central glazing open.
		site._part("adi_ribs",Vector3(center+wing*3.34,6.65,0),Vector3(1.42,0.052,68),wing*0.09)
		for rib in 5:
			var span := 2.68+rib*0.32
			site._part("adi_trim",Vector3(center+wing*span,6.39+span*0.09,0),Vector3(0.035,0.052,68))
		for z in [-34.0,34.0]:
			site._part("adi_trim",Vector3(center+wing*2.02,6.32,z),Vector3(4.14,0.32,0.1),wing*0.09)
	for z in range(-32,33,8):
		site._part("adi_trim",Vector3(center,1.77,z),Vector3(0.38,0.78,0.38))
		site._part("adi_ivory",Vector3(center,2.19,z),Vector3(0.36,0.085,0.36))
		# Backrests face the train, aligned with the existing slatted seats.
		for level in 3:
			site._part("adi_red",Vector3(center+side*(1.77+level*0.024),2.06+level*0.14,z+2),Vector3(0.08,0.11,2.58),-side*0.15)
		for dz in [1,3]:
			site._part("adi_ink",Vector3(center+side*1.85,2.02,z+dz),Vector3(0.065,0.84,0.06),-side*0.15)

func _nameboard(site,lane: int,z: float) -> void:
	var base := Vector3(RailLayout.x(lane,10.6),3.48,z)
	for dx in [-2.24,2.24]:
		site._part("adi_ink",base+Vector3(dx,-0.79,0),Vector3(0.115,2.64,0.115))
		site._part("adi_ivory",base+Vector3(dx,-1.94,0),Vector3(0.33,0.32,0.32))
	site._part("adi_ink",base,Vector3(5.12,1.91,0.13))
	site._part("adi_enamel",base,Vector3(5.0,1.79,0.155))
	for face in [-1,1]:
		var angle := 0.0 if face>0 else PI
		var front := base+Vector3(0,0,face*0.09)
		_letter(site,"અમદાવાદ",front+Vector3.UP*0.53,angle,0.58,GUJARATI)
		_letter(site,"अहमदाबाद",front,angle,0.54,HINDI)
		_letter(site,"AHMEDABAD",front+Vector3.DOWN*0.55,angle,0.48)

func _letter(site,value: String,pos: Vector3,angle: float,height: float,font: Font=null) -> void:
	var label := Label3D.new()
	if font:
		label.font = font
	label.text = value
	label.font_size = 72
	label.pixel_size = height/72.0
	label.modulate = INK
	label.outline_modulate = INK
	label.outline_size = 2
	label.position = pos
	label.rotation.y = angle
	label.double_sided = false
	label.visibility_range_end = 82
	label.visibility_range_end_margin = 8
	site.add_child(label)
