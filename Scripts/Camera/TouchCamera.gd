extends Node

signal office_changed(inside: bool, channel: int)
var office

signal height_changed(metres: int)

signal tapped(position: Vector2)
signal follow_changed(active: bool, target: Node3D)
signal preset_changed(preset_name: String)

const MIN_DISTANCE := 7.5
const MAX_DISTANCE := 142.0
const MIN_TILT_CLOSE := 0.20
const MIN_TILT_FAR := 0.44
const MAX_TILT := 1.34
const TAP_MAX_MS := 350
const TAP_RADIUS_MOUSE := 8.0
const TAP_RADIUS_TOUCH := 14.0
const FOLLOW_BLEND_SPEED := 4.2
const POSE_SMOOTH := 16.0
const ZOOM_SMOOTH := 16.0
const PAN_DAMPING := 9.5
const MAX_INERTIA_SPEED := 190.0
const PRESETS := ["overview", "hall", "top", "approach", "south", "panorama", "river"]

var tracking: Node3D
var nose := 0.0
var following := false
var view: Camera3D
var bounds := Vector2(60.0, 94.0)
var focus := Vector3.ZERO
var yaw := 0.0
var tilt := 0.0
var distance := 0.0
var input_enabled := true

const FLOOR_HEIGHT := 1.85
const CEILING_HEIGHT := 165.0
const FOLLOW_MAX_Z := 357.0
var _lift_input := 0
var _free_height := false
var _height_offset := 0.0
var _target_offset := 0.0
var _last_height := -1

var _target_focus := Vector3.ZERO
var _target_yaw := 0.0
var _target_tilt := 0.0
var _target_distance := 0.0
var _synced_focus := Vector3.ZERO
var _synced_yaw := 0.0
var _synced_tilt := 0.0
var _synced_distance := 0.0

var _follow_start_focus := Vector3.ZERO
var _follow_blend := 1.0
var _preset_name := "overview"
var _out_of_bounds_grace := false

var _pan_velocity := Vector3.ZERO
var _last_drag_msec := 0

var fingers := {}
var origin := Vector2.ZERO
var pressed_at := 0
var can_tap := false
var mouse_button: MouseButton = MOUSE_BUTTON_NONE
var _mouse_orbiting := false
var pending := false
var tap_point := Vector2.ZERO

func configure(camera: Camera3D, limits: Array) -> void:
	view = camera
	if limits.size() >= 2:
		bounds = Vector2(float(limits[0]), float(limits[1]))
	reset(true)

func in_office() -> bool:
	return is_instance_valid(office) and bool(office.active)

func toggle_office() -> void:
	if in_office():
		leave_office()
		return
	var game = get_parent()
	if game.training or _is_world_input_blocked():
		return
	if not office:
		office = preload("res://Scripts/Station/StationOffice.gd").new()
		view.get_parent().add_child(office)
		office.setup(game)
	cancel()
	if is_following():
		reset(true)
	office.enter(view)
	office_changed.emit(true,0)

func leave_office() -> void:
	if in_office():
		cancel()
		office.leave(view)
		_apply_pose()
		office_changed.emit(false,0)

func office_desk() -> void:
	if in_office():
		cancel()
		office.pan = Vector2.ZERO
		office.show_desk(view)
		office_changed.emit(true,0)

func cctv(lane: int) -> void:
	if in_office():
		cancel()
		office.set_channel(view,lane)
		office_changed.emit(true,office.channel)

func _office_key(code: int) -> void:
	match code:
		KEY_ESCAPE, KEY_V:
			if office.expanded:
				office_desk()
			else:
				leave_office()
		KEY_LEFT:
			cctv(office.channel-1)
		KEY_RIGHT:
			cctv(office.channel+1)
		KEY_HOME, KEY_0:
			leave_office()
			reset(true)
		_:
			if code >= KEY_1 and code <= KEY_8:
				cctv(code-KEY_1+1)

func save_view() -> Dictionary:
	if following:
		return {}
	return {"x":focus.x,"y":focus.y,"z":focus.z,"lift":_height_offset,"free_height":_free_height,
		"yaw":yaw,"tilt":tilt,"distance":distance,"preset":_preset_name}

func restore_view(saved: Dictionary) -> void:
	leave_office()
	if saved.is_empty():
		reset()
		return
	_clear_follow()
	cancel()
	_target_focus = _clamp_focus_to_bounds(Vector3(saved.x,saved.y,saved.z))
	_free_height = bool(saved.get("free_height",false))
	_target_distance = clampf(saved.distance,MIN_DISTANCE,MAX_DISTANCE)
	_target_tilt = clampf(saved.tilt,_min_tilt_for(_target_distance),MAX_TILT)
	_target_yaw = wrapf(saved.yaw,-PI,PI)
	_target_offset = clampf(saved.lift,-MAX_DISTANCE,CEILING_HEIGHT)
	_set_preset_state(str(saved.get("preset","custom")))
	_snap_to_target()

func reset(immediate := false) -> void:
	set_preset("overview", immediate)

func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	if not enabled:
		cancel()

func lift(direction: int) -> void:
	_lift_input = clampi(direction,-1,1)

func _reset_lift() -> void:
	_free_height = false
	_lift_input = 0
	_target_offset = 0.0

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel()

func cancel() -> void:
	_lift_input = 0
	fingers.clear()
	mouse_button = MOUSE_BUTTON_NONE
	_mouse_orbiting = false
	can_tap = false
	pending = false
	_pan_velocity = Vector3.ZERO
	_last_drag_msec = 0

func is_following() -> bool:
	return following and is_instance_valid(tracking)

func get_preset() -> String:
	return _preset_name

func set_preset(preset_name: String, immediate := false) -> void:
	leave_office()
	_clear_follow()
	_reset_lift()
	_pan_velocity = Vector3.ZERO
	_out_of_bounds_grace = absf(focus.z) > bounds.y
	var key := preset_name.to_lower()
	match key:
		"hall":
			_target_focus = Vector3(-55.5,3.7,55.6)
			_target_yaw = 1.16
			_target_tilt = 0.37
			_target_distance = 41.0
		"top":
			_target_focus = Vector3(0.0, 1.0, 0.0)
			_target_yaw = 0.0
			_target_tilt = 1.26
			_target_distance = 116.0
		"approach":
			_target_focus = Vector3(0.0, 1.5, -178.0)
			_target_yaw = 0.0
			_target_tilt = 0.68
			_target_distance = 122.0
		"south":
			_target_focus = Vector3(0.0,1.5,178.0)
			_target_yaw = PI
			_target_tilt = 0.68
			_target_distance = 122.0
		"river":
			_target_focus = Vector3(-109.0,3.5,68.0)
			_target_yaw = 1.42
			_target_tilt = 0.23
			_target_distance = 31.0
		"panorama":
			_target_focus = Vector3(0.0, 2.0, 8.0)
			_target_yaw = 0.56
			_target_tilt = 0.48
			_target_distance = 82.0
		_:
			key = "overview"
			_target_focus = Vector3(0.0, 1.0, 2.0)
			_target_yaw = 0.06
			_target_tilt = 0.94
			_target_distance = 98.0
	_target_focus = _clamp_focus_to_bounds(_target_focus)
	_target_distance = clampf(_target_distance, MIN_DISTANCE, MAX_DISTANCE)
	_target_tilt = clampf(_target_tilt, _min_tilt_for(_target_distance), MAX_TILT)
	_set_preset_state(key)
	if immediate:
		_snap_to_target()

func cycle_preset() -> String:
	var idx := PRESETS.find(_preset_name)
	var next: String = str(PRESETS[(idx + 1) % PRESETS.size()])
	set_preset(next, false)
	return next

func _set_preset_state(new_name: String) -> void:
	if _preset_name != new_name:
		_preset_name = new_name
		preset_changed.emit(_preset_name)

func _mark_custom_if_preset() -> void:
	if not following and _preset_name != "custom":
		_set_preset_state("custom")

func _min_tilt_for(dist: float) -> float:
	if _free_height:
		return -0.35
	return lerpf(MIN_TILT_CLOSE, MIN_TILT_FAR, smoothstep(30.0, 130.0, dist))

func _clamp_focus_to_bounds(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, -bounds.x, bounds.x), clampf(p.y, 0.5, 10.0), clampf(p.z, -bounds.y, bounds.y))

func _snap_to_target() -> void:
	_height_offset = _target_offset
	focus = _target_focus
	yaw = _target_yaw
	tilt = _target_tilt
	distance = _target_distance
	_out_of_bounds_grace = false
	_apply_pose()

func _pose() -> void:
	_target_focus = _clamp_focus_to_bounds(focus) if not is_instance_valid(tracking) and not _out_of_bounds_grace else focus
	_target_yaw = wrapf(yaw, -PI, PI)
	_target_distance = clampf(distance, MIN_DISTANCE, MAX_DISTANCE)
	_target_tilt = clampf(tilt, _min_tilt_for(_target_distance), MAX_TILT)
	focus = _target_focus
	yaw = _target_yaw
	distance = _target_distance
	tilt = _target_tilt
	_apply_pose()

func _apply_pose() -> void:
	if not is_instance_valid(view):
		return
	distance = clampf(distance, MIN_DISTANCE, MAX_DISTANCE)
	tilt = clampf(tilt, _min_tilt_for(distance), MAX_TILT)
	focus.x = clampf(focus.x, -bounds.x, bounds.x)
	focus.y = clampf(focus.y, 0.5, 10.0)
	if not is_instance_valid(tracking) and not _out_of_bounds_grace:
		focus.z = clampf(focus.z, -bounds.y, bounds.y)
	elif absf(focus.z) <= bounds.y:
		_out_of_bounds_grace = false
	view.rotation = Vector3(-tilt, yaw, 0.0)
	var eye := focus + view.basis.z * distance
	eye.y = clampf(eye.y+_height_offset,FLOOR_HEIGHT,CEILING_HEIGHT)
	view.position = eye
	if roundi(eye.y)!=_last_height:
		_last_height = roundi(eye.y)
		height_changed.emit(_last_height)
	_synced_focus = focus
	_synced_yaw = yaw
	_synced_tilt = tilt
	_synced_distance = distance

func _clear_follow() -> void:
	var was := following or is_instance_valid(tracking)
	tracking = null
	following = false
	_follow_blend = 1.0
	if was:
		follow_changed.emit(false, null)

func _break_follow() -> void:
	if not following and not is_instance_valid(tracking):
		return
	_out_of_bounds_grace = absf(focus.z) > bounds.y
	_clear_follow()
	_target_focus = _clamp_focus_to_bounds(focus)
	_set_preset_state("custom")

func unfollow(return_to_overview := false) -> void:
	if return_to_overview:
		reset(false)
		return
	_break_follow()

func follow(train: Node3D, length_m: float = 100.0) -> void:
	leave_office()
	if not is_instance_valid(train):
		return
	var changed_target := tracking != train or not following
	_reset_lift()
	tracking = train
	following = true
	nose = length_m * 0.5 - 4.0
	_follow_start_focus = focus
	_follow_blend = 0.0
	_pan_velocity = Vector3.ZERO
	_out_of_bounds_grace = false
	var lane_val = train.get_meta("lane", 1)
	var lane := int(lane_val) if lane_val != null else 1
	_target_distance = clampf(14.5 + length_m * 0.035, 16.0, 22.0)
	_target_tilt = 0.34
	_target_yaw = -0.59 * RailLayout.side(lane) + (PI if int(train.get_meta("direction",1))<0 else 0.0)
	_set_preset_state("follow")
	if changed_target:
		follow_changed.emit(true, tracking)

func focus_line(lane: int, immediate := false) -> void:
	leave_office()
	var clamped_lane := clampi(lane, 1, RailLayout.COUNT)
	_clear_follow()
	_reset_lift()
	_pan_velocity = Vector3.ZERO
	_out_of_bounds_grace = absf(focus.z) > bounds.y
	_target_focus = _clamp_focus_to_bounds(Vector3(RailLayout.x(clamped_lane, 5.5), 1.6, 2.0))
	_target_yaw = -0.38 * RailLayout.side(clamped_lane)
	_target_tilt = 0.72
	_target_distance = 36.0
	_set_preset_state("line")
	if immediate:
		_snap_to_target()

func focus_point(world_pos: Vector3, target_distance := 34.0, target_tilt := 0.68, target_yaw := NAN, immediate := false) -> void:
	leave_office()
	_clear_follow()
	_reset_lift()
	_pan_velocity = Vector3.ZERO
	_out_of_bounds_grace = absf(focus.z) > bounds.y
	_target_focus = _clamp_focus_to_bounds(world_pos)
	_target_distance = clampf(target_distance, MIN_DISTANCE, MAX_DISTANCE)
	_target_tilt = clampf(target_tilt, _min_tilt_for(_target_distance), MAX_TILT)
	if not is_nan(target_yaw):
		_target_yaw = wrapf(target_yaw, -PI, PI)
	_set_preset_state("custom")
	if immediate:
		_snap_to_target()

func focus_train(train_controller) -> void:
	if not (is_instance_valid(train_controller)):
		return
	if train_controller is Node3D:
		follow(train_controller)
		return
	var model = train_controller.get("model")
	if is_instance_valid(model) and model is Node3D:
		var len_val = train_controller.get("length_m")
		var len_m := float(len_val) if len_val != null else 100.0
		follow(model as Node3D, len_m)
		return
	var plat_val = train_controller.get("platform")
	var plat := int(plat_val) if plat_val != null else 0
	if plat > 0:
		focus_line(plat)
		return
	var req_val = train_controller.get("required")
	var req := int(req_val) if req_val != null else 0
	if req > 0:
		var clamped_req := clampi(req, 1, RailLayout.COUNT)
		focus_point(
			Vector3(RailLayout.x(clamped_req, 4.0), 1.6, -52.0),
			42.0,
			0.66,
			-0.38 * RailLayout.side(clamped_req)
		)
		return
	set_preset("approach")

func zoom_by(factor: float) -> void:
	_target_distance = clampf(_target_distance * factor, MIN_DISTANCE, MAX_DISTANCE)
	_target_tilt = clampf(_target_tilt, _min_tilt_for(_target_distance), MAX_TILT)
	_mark_custom_if_preset()

func _screen_to_world_pan(motion: Vector2) -> Vector3:
	if not is_instance_valid(view):
		return Vector3.ZERO
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.y <= 0.0:
		return Vector3.ZERO
	var world_per_px := 2.0 * _target_distance * tan(deg_to_rad(view.fov) * 0.5) / vp_size.y
	var forward := Vector3(sin(_target_yaw), 0.0, cos(_target_yaw))
	var right := Vector3(cos(_target_yaw), 0.0, -sin(_target_yaw))
	var tilt_factor := maxf(sin(_target_tilt), 0.34)
	return -(right * motion.x + forward * (motion.y / tilt_factor)) * world_per_px

func _apply_drag_pan(motion: Vector2) -> void:
	if motion == Vector2.ZERO:
		return
	var world_delta := _screen_to_world_pan(motion)
	if world_delta == Vector3.ZERO:
		return
	_target_focus = _clamp_focus_to_bounds(_target_focus + world_delta)
	_mark_custom_if_preset()
	var now := Time.get_ticks_msec()
	if _last_drag_msec > 0:
		var dt := clampf((now - _last_drag_msec) * 0.001, 0.006, 0.08)
		var inst := world_delta / dt
		var speed := inst.length()
		if speed > MAX_INERTIA_SPEED:
			inst *= MAX_INERTIA_SPEED / speed
		_pan_velocity = _pan_velocity.lerp(inst, 0.45)
	_last_drag_msec = now

func _ground_point_at(screen_point: Vector2, plane_y: float) -> Dictionary:
	if not is_instance_valid(view):
		return {"has_hit": false}
	var root_size := get_viewport().get_visible_rect().size
	var cam_vp := view.get_viewport()
	if not is_instance_valid(cam_vp) or root_size.x <= 0.0 or root_size.y <= 0.0:
		return {"has_hit": false}
	var vp_size: Vector2 = Vector2((cam_vp as SubViewport).size) if cam_vp is SubViewport else cam_vp.get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return {"has_hit": false}
	var pixel := screen_point * vp_size / root_size
	var ray_origin := view.project_ray_origin(pixel)
	var ray_dir := view.project_ray_normal(pixel)
	if ray_dir.y >= -0.08:
		return {"has_hit": false}
	var t := (plane_y - ray_origin.y) / ray_dir.y
	if t <= 0.0 or t > 400.0:
		return {"has_hit": false}
	return {"has_hit": true, "point": ray_origin + ray_dir * t}

func _zoom_at(factor: float, screen_point: Vector2) -> void:
	if not is_instance_valid(view):
		return
	var old_dist := _target_distance
	var new_dist := clampf(old_dist * factor, MIN_DISTANCE, MAX_DISTANCE)
	if is_equal_approx(new_dist, old_dist):
		return
	_target_distance = new_dist
	_target_tilt = clampf(_target_tilt, _min_tilt_for(_target_distance), MAX_TILT)
	if following and is_instance_valid(tracking):
		return
	var hit := _ground_point_at(screen_point, minf(_target_focus.y,view.position.y-0.3))
	if bool(hit.get("has_hit", false)):
		var ratio := 1.0 - (new_dist / old_dist)
		var hit_point: Vector3 = hit["point"]
		var offset: Vector3 = hit_point - _target_focus
		offset.y = 0.0
		var max_offset := old_dist * 1.15
		if offset.length() > max_offset:
			offset = offset.normalized() * max_offset
		if new_dist > old_dist:
			ratio *= 0.5
		_target_focus = _clamp_focus_to_bounds(_target_focus + offset * ratio)
	_mark_custom_if_preset()

func _begin(point: Vector2, release_ui_focus := true) -> void:
	origin = point
	pressed_at = Time.get_ticks_msec()
	can_tap = true
	_pan_velocity = Vector3.ZERO
	_last_drag_msec = 0
	if release_ui_focus:
		var vp := get_viewport()
		if vp:
			var focused := vp.gui_get_focus_owner()
			if is_instance_valid(focused) and not (focused is LineEdit or focused is TextEdit):
				focused.release_focus()

func _end(point: Vector2, is_touch: bool) -> void:
	var radius := TAP_RADIUS_TOUCH if is_touch else TAP_RADIUS_MOUSE
	if can_tap and point.distance_to(origin) < radius and Time.get_ticks_msec() - pressed_at < TAP_MAX_MS:
		pending = true
		tap_point = point
	can_tap = false

func _is_world_input_blocked() -> bool:
	if not input_enabled or not is_instance_valid(view):
		return true
	var parent := get_parent()
	if parent and parent.get("started") is bool and not bool(parent.get("started")):
		return true
	var safe_area := get_node_or_null("../SafeArea")
	if safe_area:
		var console_node = safe_area.get("console")
		if is_instance_valid(console_node) and console_node is Control and (console_node as Control).visible:
			return true
	return false

func _can_accept_keyboard() -> bool:
	if _is_world_input_blocked():
		return false
	var vp := get_viewport()
	if not vp:
		return false
	var focused := vp.gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit:
		return false
	return true

func _sync_external_changes() -> void:
	if not focus.is_equal_approx(_synced_focus):
		_target_focus = focus
	if not is_equal_approx(yaw, _synced_yaw):
		_target_yaw = wrapf(yaw, -PI, PI)
		yaw = _target_yaw
	if not is_equal_approx(tilt, _synced_tilt):
		_target_tilt = tilt
	if not is_equal_approx(distance, _synced_distance):
		_target_distance = distance

# The parent samples train poses first, so the camera follows the same frame.
func _process(delta: float) -> void:
	if not is_instance_valid(view):
		return
	if in_office():
		office.tick(delta)
		return
	_sync_external_changes()
	if mouse_button != MOUSE_BUTTON_NONE and not Input.is_mouse_button_pressed(mouse_button):
		mouse_button = MOUSE_BUTTON_NONE
		_mouse_orbiting = false
		can_tap = false
	var dt := minf(delta, 0.1)
	if dt <= 0.0:
		return
	if _can_accept_keyboard() and not Input.is_key_pressed(KEY_CTRL) and not Input.is_key_pressed(KEY_ALT) and not Input.is_key_pressed(KEY_META):
		var allow_arrows := get_viewport().gui_get_focus_owner() == null
		var move := Vector2.ZERO
		if Input.is_key_pressed(KEY_A) or (allow_arrows and Input.is_key_pressed(KEY_LEFT)):
			move.x -= 1.0
		if Input.is_key_pressed(KEY_D) or (allow_arrows and Input.is_key_pressed(KEY_RIGHT)):
			move.x += 1.0
		if Input.is_key_pressed(KEY_W) or (allow_arrows and Input.is_key_pressed(KEY_UP)):
			move.y -= 1.0
		if Input.is_key_pressed(KEY_S) or (allow_arrows and Input.is_key_pressed(KEY_DOWN)):
			move.y += 1.0
		var boost := 1.75 if Input.is_key_pressed(KEY_SHIFT) else 1.0
		var vertical := _lift_input
		if Input.is_key_pressed(KEY_R) or Input.is_key_pressed(KEY_PAGEUP):
			vertical += 1
		if Input.is_key_pressed(KEY_F) or Input.is_key_pressed(KEY_PAGEDOWN):
			vertical -= 1
		if vertical!=0:
			_break_follow()
			_mark_custom_if_preset()
			_free_height = true
			var rate := clampf(view.position.y*0.72,4.5,42.0)
			_target_offset += signi(vertical)*rate*boost*dt
		if move != Vector2.ZERO:
			_break_follow()
			_pan_velocity = Vector3.ZERO
			var forward := Vector3(sin(_target_yaw), 0.0, cos(_target_yaw))
			var right := Vector3(cos(_target_yaw), 0.0, -sin(_target_yaw))
			var pan_speed := clampf(_target_distance * 0.9, 14.0, 96.0) * boost
			var dir := (right * move.x + forward * move.y).normalized()
			_target_focus = _clamp_focus_to_bounds(_target_focus + dir * pan_speed * dt)
			_mark_custom_if_preset()
		var yaw_dir := (1.0 if Input.is_key_pressed(KEY_Q) else 0.0) - (1.0 if Input.is_key_pressed(KEY_E) else 0.0)
		if yaw_dir != 0.0:
			_target_yaw = wrapf(_target_yaw + yaw_dir * 1.45 * boost * dt, -PI, PI)
			_mark_custom_if_preset()
		var tilt_dir := (1.0 if Input.is_key_pressed(KEY_Z) else 0.0) - (1.0 if Input.is_key_pressed(KEY_X) else 0.0)
		if tilt_dir != 0.0:
			_target_tilt = clampf(_target_tilt + tilt_dir * 1.15 * dt, _min_tilt_for(_target_distance), MAX_TILT)
			_mark_custom_if_preset()

	var is_dragging := not fingers.is_empty() or mouse_button != MOUSE_BUTTON_NONE
	if not is_dragging and not following and _pan_velocity.length_squared() > 0.04:
		var next_focus := _target_focus + _pan_velocity * dt
		if absf(next_focus.x) > bounds.x:
			_pan_velocity.x = 0.0
		if absf(next_focus.z) > bounds.y:
			_pan_velocity.z = 0.0
		_target_focus = _clamp_focus_to_bounds(next_focus)
		_pan_velocity *= exp(-PAN_DAMPING * dt)
	elif not is_dragging and _pan_velocity.length_squared() <= 0.04:
		_pan_velocity = Vector3.ZERO

	if following:
		if not is_instance_valid(tracking):
			_out_of_bounds_grace = false
			reset(false)
		elif tracking.position.z*int(tracking.get_meta("direction",1))-nose > 328.0:
			# Train has entered the exit tunnel; smoothly return to station overview
			# so the camera never leaves the playable area.
			_out_of_bounds_grace = false
			reset(false)
		else:
			var desired := tracking.position + Vector3(0.0, 2.6, nose)
			if tracking is IndianTrain:
				desired = (tracking as IndianTrain).cab_position()
			desired.x = clampf(desired.x, -bounds.x, bounds.x)
			desired.z = clampf(desired.z, RailLayout.PORTAL-8.0, FOLLOW_MAX_Z)
			_target_focus = desired
			if _follow_blend < 1.0:
				_follow_blend = minf(1.0, _follow_blend + dt * FOLLOW_BLEND_SPEED)
				focus = _follow_start_focus.lerp(desired, smoothstep(0.0, 1.0, _follow_blend))
			else:
				focus = desired

	var pos_w := 1.0 - exp(-POSE_SMOOTH * dt)
	var zoom_w := 1.0 - exp(-ZOOM_SMOOTH * dt)
	if not following:
		focus = focus.lerp(_target_focus, pos_w)
	yaw = wrapf(lerp_angle(yaw, _target_yaw, pos_w), -PI, PI)
	var old_tilt := tilt
	tilt = lerpf(tilt, _target_tilt, pos_w)
	if _free_height:
		# Orbit pitch can reach the horizon without lifting the eye off the platform.
		var correction := distance*(sin(old_tilt)-sin(tilt))
		_height_offset += correction
		_target_offset += correction
	distance = lerpf(distance, _target_distance, zoom_w)
	var base_height := focus.y+distance*sin(tilt)
	_target_offset = clampf(_target_offset,FLOOR_HEIGHT-base_height,CEILING_HEIGHT-base_height)
	_height_offset = lerpf(_height_offset,_target_offset,pos_w)
	_apply_pose()

func _physics_process(_delta: float) -> void:
	if pending:
		pending = false
		tapped.emit(tap_point)

# Only start gestures outside GUI controls. Keep tracking through HUD crossings.
func _unhandled_input(event: InputEvent) -> void:
	if _is_world_input_blocked():
		return
	if event is InputEventKey and event.pressed and not event.echo and not event.ctrl_pressed and not event.meta_pressed and not event.alt_pressed:
		if event.keycode == KEY_O and not get_parent().get("training"):
			toggle_office()
			get_viewport().set_input_as_handled()
			return
		if in_office():
			_office_key(event.keycode)
			get_viewport().set_input_as_handled()
			return
	if in_office() and not (event is InputEventScreenTouch or event is InputEventMouseButton):
		return
	if in_office() and event is InputEventMouseButton and event.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		return
	if event is InputEventScreenTouch and event.pressed:
		if fingers.size() >= 2:
			return
		fingers[event.index] = event.position
		if fingers.size() == 1:
			_begin(event.position, true)
		else:
			can_tap = false
			_pan_velocity = Vector3.ZERO
			_last_drag_msec = 0
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if mouse_button == MOUSE_BUTTON_NONE:
					mouse_button = MOUSE_BUTTON_LEFT
					_mouse_orbiting = event.shift_pressed
					_begin(event.position, true)
					if _mouse_orbiting:
						can_tap = false
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				if mouse_button == MOUSE_BUTTON_NONE:
					mouse_button = event.button_index
					_mouse_orbiting = true
					_begin(event.position, true)
					can_tap = false
			MOUSE_BUTTON_WHEEL_UP:
				var strength := clampf(event.factor if event.factor > 0.0 else 1.0, 0.25, 2.5)
				_zoom_at(pow(0.88, strength), event.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				var strength := clampf(event.factor if event.factor > 0.0 else 1.0, 0.25, 2.5)
				_zoom_at(pow(1.0 / 0.88, strength), event.position)
	elif event is InputEventMagnifyGesture:
		var factor := clampf(event.factor, 0.5, 2.0)
		if factor > 0.0:
			_zoom_at(1.0 / factor, event.position)
	elif event is InputEventPanGesture:
		if event.alt_pressed or event.shift_pressed:
			_target_yaw = wrapf(_target_yaw - event.delta.x * 0.025, -PI, PI)
			_target_tilt = clampf(_target_tilt + event.delta.y * 0.02, _min_tilt_for(_target_distance), MAX_TILT)
			_mark_custom_if_preset()
		else:
			_break_follow()
			_pan_velocity = Vector3.ZERO
			_target_focus = _clamp_focus_to_bounds(_target_focus + _screen_to_world_pan(-event.delta * 18.0))
			_mark_custom_if_preset()
	elif event is InputEventKey and event.pressed and not event.echo:
		if not _can_accept_keyboard() or event.ctrl_pressed or event.meta_pressed or event.alt_pressed:
			return
		var vp := get_viewport()
		match event.keycode:
			KEY_0, KEY_HOME:
				reset(false)
				vp.set_input_as_handled()
			KEY_V:
				cycle_preset()
				vp.set_input_as_handled()
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				zoom_by(0.84)
				vp.set_input_as_handled()
			KEY_MINUS, KEY_KP_SUBTRACT:
				zoom_by(1.0 / 0.84)
				vp.set_input_as_handled()
			KEY_ESCAPE:
				if is_following():
					unfollow(false)
					vp.set_input_as_handled()
			_:
				if event.keycode >= KEY_1 and event.keycode <= KEY_8:
					focus_line(int(event.keycode) - int(KEY_1) + 1)
					vp.set_input_as_handled()

func _input(event: InputEvent) -> void:
	if in_office():
		if event is InputEventScreenDrag and fingers.has(event.index):
			if event.position.distance_to(origin) > TAP_RADIUS_TOUCH:
				can_tap = false
			if not can_tap and fingers.size() == 1:
				office.look(view,event.relative)
			return
		if event is InputEventMouseMotion and mouse_button != MOUSE_BUTTON_NONE:
			if event.position.distance_to(origin) > TAP_RADIUS_MOUSE:
				can_tap = false
			if not can_tap:
				office.look(view,event.relative)
			return
	if event is InputEventScreenTouch and not event.pressed and fingers.has(event.index):
		fingers.erase(event.index)
		if event.canceled:
			cancel()
		elif fingers.is_empty():
			if can_tap:
				_end(event.position, true)
			elif Time.get_ticks_msec() - _last_drag_msec > 65:
				_pan_velocity = Vector3.ZERO
			can_tap = false
		else:
			can_tap = false
			_pan_velocity = Vector3.ZERO
			_last_drag_msec = 0
	elif event is InputEventScreenDrag and fingers.has(event.index):
		var old: Vector2 = fingers[event.index]
		fingers[event.index] = event.position
		if fingers.size() == 1:
			if can_tap and origin.distance_to(event.position) > TAP_RADIUS_TOUCH:
				can_tap = false
			if not can_tap:
				_break_follow()
				_apply_drag_pan(event.position - old)
		else:
			can_tap = false
			for id in fingers:
				if id == event.index:
					continue
				var other: Vector2 = fingers[id]
				var a := old - other
				var b: Vector2 = event.position - other
				if minf(a.length(), b.length()) > 22.0:
					var ratio := clampf(a.length() / b.length(), 0.78, 1.28)
					var mid: Vector2 = (event.position + other) * 0.5
					_zoom_at(ratio, mid)
					var twist := clampf(a.angle_to(b), -0.35, 0.35)
					_target_yaw = wrapf(_target_yaw - twist, -PI, PI)
				var mid_dy: float = 0.5 * (event.position.y - old.y)
				_target_tilt = clampf(_target_tilt + mid_dy * 0.0042, _min_tilt_for(_target_distance), MAX_TILT)
				_mark_custom_if_preset()
	elif event is InputEventMouseMotion and mouse_button != MOUSE_BUTTON_NONE:
		if not _mouse_orbiting:
			if can_tap and origin.distance_to(event.position) > TAP_RADIUS_MOUSE:
				can_tap = false
			if not can_tap:
				_break_follow()
				_apply_drag_pan(event.relative)
		else:
			can_tap = false
			_target_yaw = wrapf(_target_yaw - event.relative.x * 0.0055, -PI, PI)
			_target_tilt = clampf(_target_tilt + event.relative.y * 0.0045, _min_tilt_for(_target_distance), MAX_TILT)
			_mark_custom_if_preset()
	elif event is InputEventMouseButton and not event.pressed and event.button_index == mouse_button:
		if mouse_button == MOUSE_BUTTON_LEFT and not _mouse_orbiting:
			if can_tap:
				_end(event.position, false)
			elif Time.get_ticks_msec() - _last_drag_msec > 65:
				_pan_velocity = Vector3.ZERO
		mouse_button = MOUSE_BUTTON_NONE
		_mouse_orbiting = false
		can_tap = false
