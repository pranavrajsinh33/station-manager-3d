extends Node3D

# Lightweight 3D diegetic route strips and action beacons using unshaded
# translucent meshes (safe and fast on GL Compatibility / mobile).
const S := TrainController.State
const STRIP_Y := 0.43
const STRIP_LEN := 380.0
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
		var rail_x := RailLayout.rail(id)

		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.no_depth_test = false
		mat.albedo_color = Color(0.0, 0.659, 0.91, 0.0)

		var mesh := BoxMesh.new()
		mesh.size = Vector3(STRIP_WIDTH, 0.04, STRIP_LEN)
		mesh.material = mat

		var strip := MeshInstance3D.new()
		strip.mesh = mesh
		strip.position = Vector3(rail_x, STRIP_Y, 0.0)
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
		beacon.position = Vector3(rail_x, 7.6, 0.0)
		beacon.visible = false
		add_child(beacon)

		_beacons[id] = beacon
		_beacon_states[id] = {"color": TSWTheme.CYAN, "base_alpha": 0.25, "pulse_speed": 2.5, "base_z": 0.0, "base_y": 7.6}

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

		if occ == null and reserved.is_empty():
			strip.visible = false
			beacon.visible = false
			continue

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

		if delayed:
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
			label_text = "ENTRY • %s" % occ.id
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
		st.base_z = clampf(target_z, -145.0, 145.0)
		st.base_y = 7.4
		beacon.visible = show_beacon
		if show_beacon:
			beacon.text = label_text
			beacon.modulate = color
			beacon.position = Vector3(RailLayout.rail(id), st.base_y, st.base_z)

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
