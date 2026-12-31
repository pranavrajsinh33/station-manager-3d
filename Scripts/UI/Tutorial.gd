extends Control

# The overlay lets pointer events reach only the current live control.
# Reading steps and observation intervals keep the whole desk locked.
const ACCENT := Color("ffda59")
const CHAPTERS := ["The desk", "Your first route", "Interlocking", "Passing traffic", "Working both ends", "Freight loop", "Taking charge"]
var game
var hud
var desk
var console_panel
var card := PanelContainer.new()
var heading: Label
var title: Label
var body: Label
var next: Button
var voice_toggle: Button
var replay: Button
var voice_enabled := true
var clip: AudioStreamOggVorbis
var target: Control
var interactive := false
var chapter := 0
var cutout := Rect2()
var observing := false
var pulse := 0.0
var progress_marks: Array[ColorRect] = []

func begin(manager, interface) -> void:
	game = manager
	hud = interface
	desk = hud.desk
	console_panel = hud.console
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var skin := TSWTheme.box(Color("0b1725"), Color("3c5971"), 8, 1, 0, Color.TRANSPARENT, 3)
	skin.border_color = ACCENT
	skin.content_margin_left = 16
	skin.content_margin_right = 16
	skin.content_margin_top = 13
	skin.content_margin_bottom = 13
	card.add_theme_stylebox_override("panel", skin)
	add_child(card)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 7)
	card.add_child(stack)
	heading = hud._mono(stack, "", ACCENT, 11)
	var bar := HBoxContainer.new()
	stack.add_child(bar)
	for i in CHAPTERS.size():
		var mark := ColorRect.new()
		mark.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mark.custom_minimum_size.y = 3
		bar.add_child(mark)
		progress_marks.append(mark)
	title = hud._text(stack, "", TSWTheme.TEXT, 19, TSWTheme.ui_bold())
	body = hud._text(stack, "", Color("d0e2f3"), 15, TSWTheme.ui_regular())
	for label in [title, body]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	stack.add_child(actions)
	voice_enabled = bool(game.career.data.get("tutorial_voice", true))
	voice_toggle = hud._button(actions, "", _toggle_voice)
	replay = hud._button(actions, "REPLAY", _replay_voice)
	next = hud._button(actions, "CONTINUE", _acknowledge)
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for button in [voice_toggle, replay, next]:
		TSWTheme.apply_font(button, TSWTheme.ui_bold(), 11)
		button.custom_minimum_size.y = 32
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	next.add_theme_stylebox_override("normal", TSWTheme.box(ACCENT, ACCENT, 4, 1))
	next.add_theme_color_override("font_color", TSWTheme.INK)
	await _course()

signal acknowledged

func _acknowledge() -> void:
	acknowledged.emit()

func _load_voice(topic: String, message: String) -> void:
	# Match by text so inserting a lesson cannot shift other recordings.
	var key := (topic + "\n" + message).sha256_text().left(16)
	var path := "res://Audio/Tutorial/%s.ogg" % key
	clip = null
	if ResourceLoader.exists(path):
		clip = load(path) as AudioStreamOggVorbis
	voice_toggle.visible = clip != null
	replay.visible = clip != null
	_play_voice()

func _toggle_voice() -> void:
	voice_enabled = not voice_enabled
	game.career.data.tutorial_voice = voice_enabled
	_play_voice()

func _replay_voice() -> void:
	if not voice_enabled:
		_toggle_voice()
	else:
		_play_voice()

func _play_voice() -> void:
	voice_toggle.text = "MUTE" if voice_enabled else "UNMUTE"
	voice_toggle.tooltip_text = "Mute tutorial narration" if voice_enabled else "Enable tutorial narration"
	replay.tooltip_text = "Play this instruction from the beginning"
	game.audio.narrate(clip if voice_enabled else null)

func _has_point(point: Vector2) -> bool:
	if interactive and is_instance_valid(target) and target.is_visible_in_tree():
		return not target.get_global_rect().has_point(point)
	return true

func _process(delta: float) -> void:
	if not game:
		return
	pulse += delta
	var bounds: Rect2 = hud.column.get_global_rect() if hud.column.visible else console_panel.get_global_rect()
	bounds = bounds.intersection(Rect2(Vector2.ZERO, size)).grow(-10)
	cutout = Rect2()
	if is_instance_valid(target) and target.is_visible_in_tree():
		if console_panel.scroll.is_ancestor_of(target):
			console_panel.scroll.ensure_control_visible(target)
		cutout = target.get_global_rect().grow(4).intersection(Rect2(Vector2.ZERO, size))
	var width := minf(370.0, bounds.size.x * 0.46)
	if observing and console_panel.visible:
		width = minf(800.0, bounds.size.x)
	card.size = Vector2(width, card.get_combined_minimum_size().y)
	var pos := bounds.get_center() - card.size * 0.5
	if cutout.has_area():
		var center := cutout.get_center()
		if cutout.position.x - bounds.position.x > card.size.x + 14:
			pos.x = cutout.position.x - card.size.x - 14
		elif bounds.end.x - cutout.end.x > card.size.x + 14:
			pos.x = cutout.end.x + 14
		elif center.y > bounds.get_center().y:
			pos.y = bounds.position.y
		else:
			pos.y = bounds.end.y - card.size.y
	elif observing:
		pos.y = bounds.position.y
		if not console_panel.visible:
			pos.x = bounds.end.x - card.size.x
	card.position = pos.round()
	queue_redraw()

func _draw() -> void:
	var shade := Color(0.01, 0.035, 0.065, 0.67 if not observing else 0.12)
	if not cutout.has_area():
		draw_rect(Rect2(Vector2.ZERO, size), shade)
		return
	var a := cutout.position
	var b := cutout.end
	draw_rect(Rect2(0, 0, size.x, a.y), shade)
	draw_rect(Rect2(0, b.y, size.x, size.y - b.y), shade)
	draw_rect(Rect2(0, a.y, a.x, cutout.size.y), shade)
	draw_rect(Rect2(b.x, a.y, size.x - b.x, cutout.size.y), shade)
	draw_rect(cutout.grow(2), Color(1.0, 0.84, 0.3, 0.25 + 0.13 * sin(pulse * 5.0)), false, 6)
	draw_rect(cutout, ACCENT, false, 2)

func _show_step(control: Control, topic: String, message: String, action: String) -> void:
	target = control
	heading.text = "%02d / %02d   %s   •   %s" % [chapter + 1, CHAPTERS.size(), CHAPTERS[chapter].to_upper(), action]
	for i in progress_marks.size():
		progress_marks[i].color = ACCENT if i <= chapter else TSWTheme.BORDER_BRIGHT
	title.text = topic
	body.text = message
	_load_voice(topic, message)
	next.visible = action == "READ"
	next.text = "CONTINUE"
	card.reset_size()

func _read(control: Control, topic: String, message: String, button_text := "CONTINUE") -> void:
	_show_step(control, topic, message, "READ")
	next.text = button_text
	await acknowledged
	game.audio.narrate(null)
	next.hide()
	target = null
	await get_tree().process_frame

func _tap(button: Button, topic: String, message: String) -> void:
	_show_step(button, topic, message, "TAP GOLD OUTLINE")
	await get_tree().process_frame
	interactive = true
	await button.pressed
	game.audio.narrate(null)
	interactive = false
	target = null
	# Some buttons replace their entire panel. Let that layout settle first.
	await get_tree().process_frame
	await get_tree().process_frame

func _watch(until: float, message: String, rate := 6.0, speed := 1) -> void:
	observing = true
	_show_step(null, "Watch the movement", message, "LIVE")
	game.lesson_rate = rate
	game.lesson_until = until
	if game.speed == 0:
		game.set_speed(speed)
	# Never cut off a live explanation just because the simulation reached
	# its stop time. Muting still lets the demonstration finish normally.
	while game.speed != 0 or game.audio.narrator.playing:
		await get_tree().process_frame
	game.lesson_rate = 1.0
	observing = false
	if console_panel.visible:
		console_panel.previous_speed = 0
		console_panel.timetable_speed.text = "RUN 1×"
	await get_tree().process_frame

func _course() -> void:
	await _read(null, "Welcome to Ahmedabad", "You control eight platforms. In this practice session you’ll dispatch five trains and arrange two overtakes. Follow the gold outline. The clock waits while you read, and your own station stays untouched.", "BEGIN TRAINING")
	await _read(hud.clock, "The station clock", "Day 1 begins at 05:00. Trains run through midnight. The period below the clock tells you when to expect busier traffic.")
	await _read(hud.traffic_label, "Read the workload", "Active trains include those already moving. Watch for late trains and conflicts. A warning means you should inspect a route, not clear a signal blindly.")
	await _read(hud.score, "Judge your timing", "Your totals track completed services and punctuality. A stopping train is scored when it departs. A through train is scored as it passes the station.")
	await _tap(hud.speeds[1], "Start at normal speed", "Tap 1× to run the station. Watch L101 approach its red outer signal. Training pauses automatically after each demonstration.")
	await _watch(4.0, "L101 is arriving from the north. The red outer signal stops it before the switches.", 1.0)
	await _tap(hud.speeds[0], "Pause to plan", "Pause freezes all train movements. You can still inspect trains and set routes while paused. Tap Pause to keep the station stopped.")
	await _read(desk.train_number, "Train ID and priority", "L101 is a turquoise #5 MEMU. Smaller numbers have higher priority. The number after # is a rank, not a platform. Even the highest priority train must obey red signals.")
	await _read(desk.timing, "Time left", "This counts down to the service deadline. A late train stays under your control. Never send it into a conflicting route to save time.")
	await _read(hud.detail, "Read the control messages", "This strip reports signal changes, blocked routes and arriving trains. The Log keeps recent messages if one disappears before you finish reading.")
	await _read(desk.queue_scroll, "Your active queue", "Tap a train ID to work on it. The small buttons beside it offer platform choices or the next signal. CAM follows that train. The queue puts higher priority actions first.")
	await _read(hud.watch_panel, "Plan ahead", "Next arrivals show direction, priority, train ID and seconds until arrival. VB22 is a faster non-stop service. We’ll make room for it.")
	await _tap(hud.upcoming_btns[0], "Preview the next train", "Tap VB22 to inspect the suggested line before the train arrives. A preview moves the camera without reserving a platform.")
	await _tap(hud.navigation["Timetable"], "Inspect the timetable", "Open Timetable for destinations, train lengths, deadlines and upcoming services. You can also assign a platform from a train’s row.")
	await _read(console_panel.lesson_targets.timetable, "Compare length and platform", "L101 needs a berth at least as long as its train. A star suggests a route. It never forces you to use it. Timetable pauses live operations unless you choose Run.")
	await _tap(console_panel.close_button, "Back to dispatch", "Back closes the timetable. The main desk keeps the train you selected.")
	chapter = 1
	await _tap(hud.sign_button, "Check all eight platforms", "Tap the station sign to open Lines. It shows lengths, permitted train types, reservations and occupancy. This is also available from the Lines button.")
	await _read(console_panel.lesson_targets.platform_one, "Read a platform row", "P1 has room for this local. Route reserves a free platform. Move changes a reservation while Entry is red. CAM shows that platform in 3D.")
	await _tap(console_panel.close_button, "Return to L101", "Close Lines. We’ll reserve a platform from the main desk so you can see how the route changes.")
	await _read(desk.track_board, "Outer, platform and exit", "Outer P2 is where L101 waits. The middle is its assigned platform and the far end is its departure line. The outer number does not decide the platform.")
	await _tap(desk.platform_buttons[2], "Reserve Platform 2", "Tap P2. This reserves the platform for L101. The train stays behind the red signal until you clear Entry.")
	await _tap(desk.platform_buttons[1], "Change to Platform 1", "Tap P1 while Entry is red. P2 becomes free. L101 stays at Outer P2 and will cross over to P1 along the switches.")
	await _read(desk.status, "Check the new route", "Confirm the approach still reads Outer at Platform 2 and the destination is P1. Once Entry turns green, you cannot change this route.")
	await _tap(desk.view_button, "Follow the locomotive", "CAM follows the selected train and folds the desk for a wider view. The camera will follow the locomotive as it crosses the points.")
	await _tap(desk.fold, "Expand the desk", "Tap + to bring the platform and signal controls back. You can keep following the train with the controls open.")
	await _tap(desk.entry_button, "Clear Entry", "Tap Entry to authorize L101 to move to P1. Green locks the approach switches. Exit stays red because this train must stop for passengers.")
	await _tap(hud.speeds[2], "See the approach at 2×", "Double speed advances both train motion and deadlines. Use it when the routes are set. This demonstration pauses before the train reaches P1.")
	await _watch(12.0, "Watch the coaches follow the locomotive. The route stays locked until the last coach clears the switches.", 1.0, 2)
	await _tap(hud.unfollow_btn, "Return to free camera", "Free releases the train camera. In normal play you can drag to pan, pinch to zoom and twist to orbit. On desktop use WASD, the wheel and right drag.")
	await _read(hud.cam_panel, "Inspect the yard", "The preset button cycles views. + and − change zoom. Hold UP or DN to change height, or use R and F. Moving the camera manually releases train follow.")
	await _tap(hud.cam_preset_btn, "Try another angle", "Tap the preset name to jump to the next viewing position. Each tap cycles to another view of the station.")
	await _tap(hud.cam_zoom_in_btn, "Look closer", "Tap + on the camera panel to zoom in. Use this to inspect signal heads and the gaps between coaches.")
	await _tap(hud.cam_zoom_out_btn, "Widen the view", "Tap − to pull back. A wider view makes it easier to see where adjacent routes cross.")
	await _tap(hud.cam_reset_btn, "Restore the overview", "RST returns the camera to a wide view of the station. Use it whenever you lose sight of the platforms.")
	chapter = 2
	await _tap(hud.navigation["Interlocking"], "Open Interlocking", "This live diagram lets you choose approach, platform and departure routes. Unlike the timetable, it keeps the current speed when you open it.")
	var panel = console_panel.lesson_targets.diagram
	await _read(panel.priority_key, "Who goes first?", "Gold #1 Vande Bharat and Rajdhani lead, followed by Tejas, Gatimaan, Superfast, MEMU and freight. Priority helps you plan passes. It cannot override a locked route.")
	await _read(panel.endpoints[2], "Find the north side", "The north end is on the left. Even lines are outer signals for arriving trains. L101 entered from Outer P2 here. The arrow on its platform row points right, towards the south.")
	await _read(panel.endpoints[-1], "Find the south side", "The right side is south. Odd lines are exits. L101 will eventually use Exit line 1. Exit lines and platform numbers can be different.")
	await _read(panel.berths[1], "Read the diagram", "The middle column shows all eight platforms. Cyan marks the selected plan, green a locked path and amber the train’s position. Red signal dots mean stop. Tap a dot or use the toolbar to operate it.")
	await _tap(panel.hold, "Hold the slower train", "Hold keeps L101 at P1 after boarding. It can still finish its arrival. Holding a slower train gives a faster one time to pass on a separate platform.")
	await _watch(38.0, "Time is compressed for this arrival. Notice the green route releasing behind the last coach. L101 stops at P1 and opens its doors.")
	await _read(panel.berths[1], "Passengers first", "Passengers get off before boarding begins. A held train stays here even when boarding finishes. You must Release it before Exit becomes available.")
	await _watch(46.0, "L101 finishes boarding. VB22 reaches the north side at Outer P4. Its higher priority makes it a good candidate to pass.", 3.0)
	await _tap(panel.endpoints[4], "Select VB22", "Tap the north-side Outer P4 button to select the Vande Bharat. It is a non-stop service. In Interlocking you clear both of its signals manually.")
	await _tap(panel.berths[3], "Try a provisional route", "Tap P3 to plan a crossover. Only a reservation is made. Notice how the route runs from Outer P4 to a different platform.")
	await _tap(panel.cancel_button, "Cancel safely", "Cancel releases an uncommitted reservation. VB22 stays at its original outer signal. This gives you another chance to choose a clearer route.")
	await _tap(panel.berths[4], "Choose a straight approach", "P4 keeps VB22 on the same line through the entry switches. P1 stays occupied by L101. Never route a second train onto an occupied platform.")
	await _tap(panel.endpoints[-3], "Set the outbound line", "Tap Exit line 3 on the south side. This sets the departure points for VB22. Selecting a line alone does not turn the signal green.")
	await _tap(panel.departure, "Arm the through route", "Tap Exit first. A non-stop train needs a clear path out before it enters. Both ends are protected now, but VB22 is still behind a red Entry.")
	await _tap(panel.departure, "Return Exit to red", "Tap the green Exit again to withdraw clearance while Entry is still red. Once the train starts moving, the route is locked against changes.")
	await _tap(panel.departure, "Clear Exit again", "Rearm the through route. If an incompatible route were already in use, the interlocking would refuse the request.")
	await _tap(panel.entry, "Send VB22 through", "Clear Entry. Both signals now authorize the movement. VB22 will pass P4 without boarding, while L101 remains held at P1.")
	chapter = 3
	await _watch(80.0, "Watch the amber bar move past P4. The pass counts when the rear of VB22 clears the waiting local. Its exit remains protected beyond the platform.")
	await _read(console_panel.notice, "One successful overtake", "The pass counter records overtakes of trains waiting at a platform. A train queued outside does not count. Notice that VB22 still owns its route out.")
	await _tap(panel.endpoints[-6], "Meet opposing traffic", "Select EX12 at Outer P6 on the south side. This northbound Tejas will cross the station in the opposite direction.")
	await _tap(panel.berths[2], "Plan a conflicting route", "Try P2. The berth is free, but the approach from Outer P6 would cross VB22’s locked departure path. Reserving a berth is only the first step.")
	await _read(panel.entry, "Why Entry is unavailable", "The last coach of VB22 has not cleared the south switches. Entry stays red even though P2 is empty. You could wait, or choose a separate path.")
	await _tap(panel.berths[6], "Route around the conflict", "Switch EX12 to P6. Its approach is clear of the departure from P4 to Exit line 3. The old P2 reservation is released.")
	await _tap(panel.entry, "Admit EX12", "Clear Entry for the northbound Tejas. It can enter while VB22 is still leaving because their routes do not overlap.")
	await _tap(panel.berths[1], "Return to the local", "Tap occupied P1 to select L101. The platform button selects the train already there. It does not send EX12 to P1.")
	await _tap(panel.hold, "Release L101", "Release removes the hold. Listen for the ready chime. The top strip shows the platform and ID of each train that can now depart.")
	await _tap(panel.ready_button, "Find a ready train", "Tap the ready strip to select L101. With several departures, tap again to cycle through them. A train with a blocked exit waits until the route clears.")
	await _tap(panel.departure, "Authorize departure", "Exit starts the door warning and closing sequence. L101 then accelerates towards the south. Releasing a hold alone never starts a train.")
	chapter = 4
	await _watch(88.0, "L101 heads south while EX12 approaches from the south on a separate line. Both trains can move safely at the same time.", 3.0)
	await _tap(console_panel.close_button, "Watch from the station", "Back returns to the 3D desk. In normal play the simulation continues at the speed you chose. Training will pause at the next decision.")
	await _watch(115.0, "L101 clears the south end. EX12 reaches P6 and begins unloading. Watch the platform progress indicator.")
	await _read(desk.progress, "Wait for boarding", "The progress bar shows the boarding cycle. Exit is unavailable until the train is ready and the route ahead is free. Here the doors stay open for passengers.")
	await _watch(126.0, "EX12 finishes boarding. The desk’s Exit control becomes available.", 3.0)
	await _tap(desk.exit_button, "Dispatch from the main desk", "Clear Exit for EX12. It will leave to the north. You can use the main desk for ordinary stops without opening Interlocking.")
	await _watch(158.0, "The Tejas clears the station. G701, a northbound freight, arrives at the south outer signal.")
	chapter = 5
	await _tap(hud.navigation["Interlocking"], "Prepare a freight loop", "Freight normally runs straight through with manual signals. To let a faster service pass, bring the freight to a stop on a sufficiently long loop.")
	panel = console_panel.lesson_targets.diagram
	await _tap(panel.endpoints[-8], "Locate the freight", "Select G701 at Outer P8 on the south side. Gray #6 is the lowest priority. The freight is 144 metres long.")
	await _tap(panel.berths[5], "Reserve a long platform", "P5 is 144 metres long. P7 and P8 are only 112 metres each. A freight can pass through a short track, but it cannot stop there for a loop.")
	await _tap(panel.hold, "Convert the route to a loop", "Tap Loop before clearing Exit. This turns the through movement into a held stop. No passengers board a freight train.")
	await _tap(panel.entry, "Bring the freight in", "Clear Entry. G701 will stop on P5 and wait for your release. Keep Exit red while the faster train passes.")
	await _watch(197.0, "G701 comes to a stand on P5. VB28 approaches from the same side. This time we’ll give the faster train automatic clearance.")
	await _tap(console_panel.close_button, "Use automatic through routing", "Back takes you to the main desk. Non-stop passenger services assigned there need just one platform choice.")
	await _tap(desk.cycle_button, "Switch to VB28", "Next cycles through active trains. Select the gold #1 Vande Bharat waiting at Outer P2. G701 stays held on P5.")
	await _tap(desk.platform_buttons[2], "Send VB28 through P2", "Choose P2. The main desk checks both ends and clears the signals automatically when safe. If blocked, it waits at red and retries.")
	await _watch(241.0, "VB28 passes the freight without stopping. Wait for the last coach to clear. You have now arranged a second overtake.")
	await _tap(hud.navigation["Interlocking"], "Recover the loop", "Return to Interlocking to release the freight. A held service will never leave on its own.")
	panel = console_panel.lesson_targets.diagram
	await _tap(panel.berths[5], "Select G701 on P5", "Make sure the ID is G701 and the status is Hold. The fast train has cleared the route.")
	await _tap(panel.hold, "Release the freight", "Tap Release. The ready strip and chime confirm that the exit can now be cleared.")
	await _tap(panel.departure, "Complete the final movement", "Clear Exit for G701. Freight accelerates slowly. Keep its route protected until the last wagon is clear.")
	await _watch(274.0, "The last wagon leaves the station. The platform becomes available again and its exit signal returns to red.")
	chapter = 6
	await _tap(console_panel.close_button, "Return to the desk", "You have handled stopping trains, through trains and freight from both directions. Now review the results.")
	await _tap(hud.navigation["Log"], "Review your operations", "Open Log to see departures, route changes, delays and passes. Each message includes the station time.")
	await _read(console_panel.lesson_targets.results, "Five services, two passes", "The first line shows totals, punctual services, passes and peak traffic. Holding a train to let another pass can cost punctuality. Decide which train should take the delay.")
	await _tap(console_panel.close_button, "Close the log", "Back returns to the station. The log stays available during live operations.")
	await _tap(hud.navigation["Settings"], "Find the sound controls", "Open Settings to find the audio mix, graphics quality and effects. These preferences are separate from the simulation clock.")
	await _read(console_panel.lesson_targets.SFX, "Keep the chime audible", "SFX controls the ready chime, horns and door warnings. Master affects every sound. If you play muted, watch the ready strip in Interlocking.")
	await _read(console_panel.lesson_targets.quality, "Balance detail and speed", "Graphics presets adjust rendering cost. Low and Battery Saver limit the frame rate. Medium or High favor smoother movement on capable devices.")
	await _read(console_panel.lesson_targets.rain, "Weather and lighting", "Rain adds wet surfaces to the station. Shadows add depth under trains and roofs. If the frame rate drops, try turning these effects off first.")
	await _read(console_panel.lesson_targets.haptics, "Touch feedback", "On supported Android phones, haptics give a short vibration when you tap a button. Turning them off leaves the sound alerts unchanged.")
	await _tap(console_panel.close_button, "Finish the tour", "Close Settings. In live play you can adjust the optional first-day hints independently of this training level.")
	await _read(null, "Qualified for operations", "You’ve completed the Ahmedabad tutorial. Your practice trains and scores stay here. Return to the main menu to start or continue your own station. Choose Tutorial there any time to practise again.", "FINISH TUTORIAL")
	game.finish_tutorial()
