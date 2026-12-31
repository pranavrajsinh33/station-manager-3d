class_name DayCycleManager
extends RefCounted

signal minute_changed(minute: int)
signal period_changed(period: String)

const OPEN := 300
const DURATION := 3600.0
const SECONDS_PER_MINUTE := DURATION/1440.0
const PERIODS := {
	0:"Night freight", 300:"Early service", 480:"Morning rush",
	660:"Midday", 960:"Evening peak", 1200:"Late service"
}
var minute := OPEN
var period: String = PERIODS[OPEN]
var elapsed := 0.0
var day := 1

static func absolute_minute(seconds: float) -> int:
	return OPEN+floori(seconds/SECONDS_PER_MINUTE+0.000001)

static func time_at(seconds: float) -> String:
	var value := absolute_minute(seconds)%1440
	return "%02d:%02d" % [floori(value/60.0),value%60]

func restore(seconds: float) -> void:
	elapsed = seconds
	var value := absolute_minute(elapsed)
	minute = value%1440
	day = 1+floori(value/1440.0)
	for start in PERIODS:
		if minute>=start:
			period = PERIODS[start]

func advance(seconds: float) -> void:
	var previous := absolute_minute(elapsed)
	elapsed += seconds
	var target := absolute_minute(elapsed)
	while previous<target:
		previous += 1
		minute = previous%1440
		if minute==0:
			day += 1
		if PERIODS.has(minute):
			period = PERIODS[minute]
			period_changed.emit(period)
		minute_changed.emit(minute)

func clock_text() -> String:
	return time_at(elapsed)
