extends VBoxContainer

const ACCENTS := ["82b7c5","dc9966","bed3e8","ffc24c","74dfbf","74dcff"]
var panel
var career
var rail: TimetableManager
var confirm_stop := false

func setup(owner_panel) -> void:
	panel = owner_panel
	career = panel.game.progression
	rail = panel.game.rail
	add_theme_constant_override("separation",9)
	_rank_card()
	if career.active != "":
		_active_card()
	elif career.last_result != "":
		panel.hud._mono(self,career.last_result,TSWTheme.CYAN_SOFT,12)
	var ladder := HBoxContainer.new()
	add_child(ladder)
	for i in career.TITLES.size():
		var step := VBoxContainer.new()
		step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ladder.add_child(step)
		var achieved: bool = i <= career.rank()
		var tint := Color(ACCENTS[i]) if achieved else TSWTheme.TEXT_DIM
		_bar(step,1.0 if achieved else 0.0,tint)
		var rank_label: Label = panel.hud._mono(step,"LV %d" % [i+1],tint,11)
		rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var role := _note(step,career.TITLES[i])
		role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var threshold: Label = panel.hud._mono(step,"%d XP" % career.LEVELS[i],tint,10)
		threshold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var heading := HBoxContainer.new()
	add_child(heading)
	var label: Label = panel.hud._mono(heading,"CHALLENGES   /   %d OF %d MEDALS" % [career.medals.size(),career.CHALLENGES.size()],TSWTheme.CYAN_SOFT,12)
	panel.hud._stretch(label)
	panel._button(heading,"STATION MANAGEMENT",panel.open.bind("Manage"))
	var columns := GridContainer.new()
	columns.columns = 2 if panel.size.x >= 830.0 else 1
	columns.add_theme_constant_override("h_separation",8)
	columns.add_theme_constant_override("v_separation",8)
	add_child(columns)
	for key in career.CHALLENGES:
		if key != career.active:
			_challenge(columns,key)
	_note(self,"Earn 5 XP per service, 10 more for punctuality and 5 per overtake. On-time priority 1 trains and recovered late arrivals each earn an extra 5 XP. Repeat wins award 25% of the original bonus.")

func _card(parent: Control, accent: Color) -> VBoxContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := TSWTheme.box(TSWTheme.BG_CARD,TSWTheme.BORDER,3,1,3,accent)
	style.content_margin_left = 13
	style.content_margin_right = 11
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	card.add_theme_stylebox_override("panel",style)
	parent.add_child(card)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",6)
	card.add_child(body)
	return body

func _note(parent: Control, words: String) -> Label:
	var note: Label = panel.hud._text(parent,words,TSWTheme.TEXT_MUTED,13,TSWTheme.ui_regular())
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return note

func _bar(parent: Control, ratio: float, accent: Color) -> void:
	var meter := ProgressBar.new()
	meter.show_percentage = false
	meter.custom_minimum_size.y = 6
	meter.value = clampf(ratio,0,1)*100.0
	meter.add_theme_stylebox_override("background",TSWTheme.bar_bg())
	meter.add_theme_stylebox_override("fill",TSWTheme.bar_fill(accent))
	parent.add_child(meter)

func _rank_card() -> void:
	var rank: int = career.rank()
	var accent := Color(ACCENTS[rank])
	var body := _card(self,accent)
	var line := HBoxContainer.new()
	body.add_child(line)
	var badge: Label = panel.hud._mono(line,"LEVEL %02d   /   %s" % [rank+1,String(career.BADGES[rank]).to_upper()],accent,12)
	panel.hud._stretch(badge)
	panel.hud._mono(line,"%d XP" % career.xp,accent,15)
	panel.hud._text(body,career.title(),TSWTheme.TEXT,21,TSWTheme.ui_bold())
	if rank+1 < career.LEVELS.size():
		var base := int(career.LEVELS[rank])
		var next := int(career.LEVELS[rank+1])
		_bar(body,float(career.xp-base)/(next-base),accent)
		_note(body,"%d XP to %s   •   %d services   •   %d on time   •   %d overtakes" % [next-career.xp,career.TITLES[rank+1],rail.total,rail.punctual,rail.overtakes])
	else:
		_bar(body,1.0,accent)
		_note(body,"Highest rank reached • %d services • %d on time • %d overtakes" % [rail.total,rail.punctual,rail.overtakes])

func _active_card() -> void:
	var info: Dictionary = career.CHALLENGES[career.active]
	var body := _card(self,TSWTheme.AMBER)
	var line := HBoxContainer.new()
	body.add_child(line)
	var label: Label = panel.hud._mono(line,career.summary(rail),TSWTheme.AMBER,13)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.hud._stretch(label)
	panel._button(line,"RESUME",panel.close)
	panel._button(line,"STOP",_stop.bind(line))
	var ratio: float = float(career.progress)/int(info.goal)
	if career.active == "perfect":
		ratio = 1.0-(career.deadline-rail.elapsed)/DayCycleManager.DURATION
	_bar(body,ratio,TSWTheme.AMBER)
	_note(body,"%s  •  +%d XP" % [info.rule,career.reward(career.active)])

func _stop(line: HBoxContainer) -> void:
	if confirm_stop:
		career.cancel(rail)
		_commit()
		return
	confirm_stop = true
	var button := line.get_child(-1) as Button
	button.text = "CONFIRM STOP"
	_note(line.get_parent(),"Lose this attempt’s progress? Existing incidents and crowded trains remain in service.")

func _challenge(parent: Control, key: String) -> void:
	var info: Dictionary = career.CHALLENGES[key]
	var wins := int(career.medals.get(key,0))
	var reason: String = career.blocked_reason(rail,key)
	var accent: Color = TSWTheme.GOLD if wins else (TSWTheme.CYAN if reason == "" else TSWTheme.TEXT_DIM)
	var body := _card(parent,accent)
	var header := HBoxContainer.new()
	body.add_child(header)
	var name_label: Label = panel.hud._text(header,("★ " if wins else "")+String(info.title),accent,15,TSWTheme.ui_bold())
	panel.hud._stretch(name_label)
	panel.hud._mono(header,"+%d XP" % career.reward(key),TSWTheme.TEXT,12)
	var description := _note(body,info.rule)
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var footer := HBoxContainer.new()
	body.add_child(footer)
	var status: Label = panel.hud._mono(footer,"%d WINS" % wins if wins else "LV %d" % info.level,TSWTheme.TEXT_MUTED,11)
	panel.hud._stretch(status)
	var action := "REPLAY" if wins else "START"
	panel._button(footer,action if reason == "" else reason.to_upper(),_begin.bind(key),reason == "",TSWTheme.BG_MODAL,accent)

func _begin(key: String) -> void:
	career.begin(rail,key)
	_commit()

func _commit() -> void:
	panel.game.save()
	panel.refresh()
	panel.scroll.scroll_vertical = 0
