class_name GuestProfile
extends RefCounted

var active := false
var nickname := "Guest"
var manual := false
var base := 0
var anchor := 0


static func valid_name(value: String) -> bool:
	if value.strip_edges().is_empty() or value.length() > 24:
		return false
	for i in value.length():
		if value.unicode_at(i) < 32 or value.unicode_at(i) == 127:
			return false
	return true


func set_manual(value: String, now: int) -> bool:
	var check := RegEx.create_from_string("^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}(:[0-9]{2})?$")
	if check.search(value) == null or value.left(4).to_int() < 1:
		return false
	if value.length() == 16:
		value += ":00"
	var parts := value.replace("-", " ").replace(":", " ").split(" ")
	var year := int(parts[0])
	var month := int(parts[1])
	var leap := year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
	var days := [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	if month < 1 or month > 12 or int(parts[2]) < 1 or int(parts[2]) > days[month-1] or int(parts[3]) > 23 or int(parts[4]) > 59 or int(parts[5]) > 59:
		return false
	base = Time.get_unix_time_from_datetime_string(value.replace(" ", "T"))
	anchor = now
	manual = true
	return true


func display(now: int) -> String:
	return Time.get_datetime_string_from_unix_time(base + now - anchor, true) if manual else Time.get_datetime_string_from_system(false, true)


func stamp(result: PlayResult, now: int) -> void:
	result.timestamp = 0
	result.guest_name = nickname if active else ""
	result.guest_datetime = display(now) if active else ""
