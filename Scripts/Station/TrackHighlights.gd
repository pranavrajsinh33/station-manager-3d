extends Node3D

# Lightweight 3D diegetic route strips and action beacons using unshaded
# translucent meshes (safe and fast on GL Compatibility / mobile).
const S := TrainController.State
const STRIP_Y := 0.43
const STRIP_END := -RailLayout.OUTER
const STRIP_WIDTH := 1.45

var _strips := {}
var _strip_mats := {}
var _beacons := {}
var _beacon_states := {}
var _pulse := 0.0
var _active_lanes: Array[int] = []

func setup(platforms: Array) -> void:
	for p in platforms:
		var id := int(p.id)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.no_depth_test = false
		mat.albedo_color = Color(0.0, 0.659, 0.91, 0.0)

		var strip := MeshInstance3D.new()
		strip.material_override = mat
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strip.visible = false
		add_child(strip)

		_strips[id] = strip
		_strip_mats[id] = mat

		var beacon := Label3D.new()
		beacon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		beacon.no_depth_test = true
		beacon.shaded = false
		beacon.font_size = 42
		beacon.pixel_size = 0.022
		beacon.outline_size = 10
		beacon.outline_modulate = Color("080b0fe6")
		beacon.position = Vector3(RailLayout.rail(id), 7.6, 0.0)
		beacon.visible = false
		add_child(beacon)

		_beacons[id] = beacon
		_beacon_states[id] = {"color": TSWTheme.CYAN, "base_alpha": 0.25, "pulse_speed": 2.5, "base_z": 0.0, "base_y": 7.6}

# One ribbon per reserved berth. Change its geometry only when a route
# changes or the tail leaves the junction, never on a regular HUD refresh.
func _trace(strip: MeshInstance3D, lane: int, train: TrainController) -> void:
	var source := 0
	if train and (train.state == S.OUTER or train.occupies_junction()):
		source = train.approach_lane
	var direction := train.direction if train else 1
	var departure := train.exit_lane if train else 0
	var key := direction*(100+source*10+departure)
	if strip.get_meta("source",0)==key:
		return
	strip.set_meta("source",key)
	var points := PackedVector3Array()
	var x := RailLayout.rail(lane)
	if source>0:
		points.append(Vector3(RailLayout.rail(source),STRIP_Y,RailLayout.OUTER))
		if train.route_path:
			for i in train.route_path.point_count:
				points.append(train.route_path.get_point_position(i)+Vector3.UP*STRIP_Y)
		else:
			points.append(Vector3(x,STRIP_Y,RailLayout.SOUTH))
	else:
		points.append(Vector3(x,STRIP_Y,RailLayout.SOUTH))
	if train and train.model.exit_path:
		var path := train.model.exit_path
		for i in range(path.point_count-1,-1,-1):
			var p := path.get_point_position(i)
			points.append(Vector3(p.x,STRIP_Y,-p.z))
	if departure>0:
		points.append(Vector3(RailLayout.rail(departure),STRIP_Y,STRIP_END))
	else:
		points.append(Vector3(x,STRIP_Y,-RailLayout.SOUTH))
	if direction<0:
		for i in points.size():
			points[i] = Vector3(points[i].x,STRIP_Y,-points[i].z)
	var vertices := PackedVector3Array()
	for i in points.size():
		var tangent := points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]
		var offset := Vector3.UP.cross(tangent).normalized()*(STRIP_WIDTH*0.5)
		vertices.append(points[i]-offset)
		vertices.append(points[i]+offset)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var ribbon := ArrayMesh.new()
	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP,arrays)
	strip.mesh = ribbon

func sync(rail: TimetableManager) -> void:
	if not rail:
		return
	_active_lanes.clear()
	for raw_id in rail.tracks:
		var id := int(raw_id)
		if not _strips.has(id):
			continue
		var occ: TrainController = rail.occupant(id)
		var reserved: Dictionary = rail.reserved_for(id, 20.0)
		var strip: MeshInstance3D = _strips[id]
		var beacon: Label3D = _beacons[id]
		var st: Dictionary = _beacon_states[id]

		var closure := rail.incidents.closed_reason(id)
		if occ == null and reserved.is_empty() and closure.is_empty():
			strip.visible = false
			beacon.visible = false
			continue

		_trace(strip,id,occ)
		_active_lanes.append(id)
		strip.visible = true

		if occ == null:
			# Incoming through service requires keeping this lane clear.
			st.color = TSWTheme.AMBER
			st.base_alpha = 0.22
			st.pulse_speed = 2.8
			beacon.visible = true
			beacon.text = "KEEP CLEAR • %s" % String(reserved.get("id", ""))
			beacon.modulate = TSWTheme.AMBER
			if not closure.is_empty():
				st.color = TSWTheme.RED
				beacon.text = "P%d CLOSED • %s" % [id, closure]
				beacon.modulate = TSWTheme.RED
			st.base_z = 0.0
			st.base_y = 6.2
			beacon.position = Vector3(RailLayout.rail(id), st.base_y, st.base_z)
			continue

		var delayed := occ.is_delayed() or occ.blocked
		var target_z := occ.model.position.z if is_instance_valid(occ.model) else 0.0
		var show_beacon := false
		var label_text := ""
		var color := TSWTheme.CYAN
		var alpha := 0.24
		var speed := 2.4

		if rail.incidents.service == occ.id:
			color = TSWTheme.RED
			show_beacon = true
			label_text = "MEDICAL • " + occ.id if rail.incidents.kind == "medical" else "RESCUE • " + occ.id
		elif occ.held_for_pass and occ.state==S.READY:
			color = TSWTheme.AMBER
			show_beacon = true
			label_text = "HOLD • "+occ.id
		elif delayed:
			color = TSWTheme.RED
			alpha = 0.36
			speed = 5.2
			show_beacon = true
			label_text = "LATE • %s" % occ.id
		elif occ.can_clear_exit():
			color = TSWTheme.AMBER if occ.required else TSWTheme.GREEN
			alpha = 0.34
			speed = 4.2
			show_beacon = true
			label_text = "EXIT FIRST • %s" % occ.id if occ.required else "READY • EXIT"
		elif occ.can_clear_entry():
			color = TSWTheme.CYAN
			alpha = 0.30
			speed = 3.4
			show_beacon = true
			label_text = "%s • %s" % [occ.id,occ.inbound_label(true)]
		elif occ.state in [S.UNLOAD, S.BOARD]:
			color = TSWTheme.AMBER
			alpha = 0.16
			speed = 1.6
			show_beacon = false
		elif occ.state in [S.APPROACH, S.DEPART, S.THROUGH]:
			color = TSWTheme.GREEN
			alpha = 0.22
			speed = 2.2
			show_beacon = false
		elif occ.state == S.PA:
			color = TSWTheme.GREEN
			alpha = 0.26
			speed = 3.0
			show_beacon = false

		st.color = color
		st.base_alpha = alpha
		st.pulse_speed = speed
		if occ.state == S.OUTER and is_instance_valid(occ.model):
			target_z = occ.model.cab_position().z
		st.base_z = clampf(target_z, RailLayout.PORTAL, -RailLayout.PORTAL)
		st.base_y = 7.4
		beacon.visible = show_beacon
		if show_beacon:
			beacon.text = label_text
			beacon.modulate = color
			var beacon_x := RailLayout.rail(occ.approach_lane) if occ.state == S.OUTER else RailLayout.rail(id)
			beacon.position = Vector3(beacon_x, st.base_y, st.base_z)

func _process(delta: float) -> void:
	if _active_lanes.is_empty():
		return
	_pulse += delta
	for id in _active_lanes:
		var st: Dictionary = _beacon_states[id]
		var wave := 0.5 + 0.5 * sin(_pulse * float(st.pulse_speed))
		var col: Color = st.color
		var mat: StandardMaterial3D = _strip_mats[id]
		mat.albedo_color = Color(col.r, col.g, col.b, float(st.base_alpha) * (0.55 + 0.75 * wave))
		var beacon: Label3D = _beacons[id]
		if beacon.visible:
			beacon.position.y = float(st.base_y) + 0.35 * wave
			beacon.modulate = Color(col.r, col.g, col.b, 0.78 + 0.22 * wave)
