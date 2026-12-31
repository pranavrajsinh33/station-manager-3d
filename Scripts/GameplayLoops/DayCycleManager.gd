class_name DayCycleManager
extends RefCounted

signal minute_changed(minute: int)
signal period_changed(period: String)
signal closed

const OPEN := 300
const CLOSE := 1440
const DURATION := 480.0
const PERIODS := {
	300: "Opening", 450: "Morning rush", 600: "Midday",
	1020: "Evening peak", 1260: "Late service", 1440: "Closed"
}
var minute := OPEN
var period: String = PERIODS[OPEN]
var elapsed := 0.0
var day := 1

func advance(seconds: float) -> void:
	if minute == CLOSE:
		return
	elapsed = minf(elapsed + seconds, DURATION)
	var target := OPEN + floori((CLOSE - OPEN) * elapsed / DURATION + 0.000001)
	while minute < target:
		minute += 1
		if PERIODS.has(minute):
			period = PERIODS[minute]
			period_changed.emit(period)
		minute_changed.emit(minute)
	if minute == CLOSE:
		closed.emit()

func next_day() -> void:
	if minute != CLOSE:
		return
	day += 1
	elapsed = 0.0
	minute = OPEN
	period = PERIODS[OPEN]
	period_changed.emit(period)
	minute_changed.emit(minute)

func clock_text() -> String:
	return "%02d:%02d" % [floori(minute / 60.0) % 24, minute % 60]
