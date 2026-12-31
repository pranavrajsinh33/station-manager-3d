class_name EconomyManager
extends RefCounted

signal balance_changed(amount: int)
const INCOME := [&"fares", &"retail", &"bonus", &"contracts"]
const EXPENSES := [&"wages", &"utilities", &"fines", &"construction", &"interest"]
var funds: int
var opening_balance: int
var ledger := {}

func _init(initial: int) -> void:
	funds = initial
	begin_shift()

func begin_shift() -> void:
	opening_balance = funds
	ledger.clear()
	for category in INCOME + EXPENSES:
		ledger[category] = 0

# Whole currency units. Mandatory bills can put the station in debt.
func post(category: StringName, amount: int) -> bool:
	if amount <= 0 or (category not in INCOME and category not in EXPENSES):
		return false
	if category == &"construction" and amount > funds:
		return false
	var delta := amount if category in INCOME else -amount
	ledger[category] += delta
	funds += delta
	balance_changed.emit(funds)
	return true

func settle(station: Dictionary) -> Dictionary:
	post(&"wages", int(station.daily_wages))
	post(&"utilities", int(station.daily_utilities))
	return {"ledger": ledger.duplicate(), "net": funds - opening_balance, "funds": funds}
