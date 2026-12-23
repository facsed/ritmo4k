## Selezione rapida delle mappe da importare dal PC.
extends TestCase


func _entry(kind: String, title: String, status: int, pending: int) -> Dictionary:
	return {"kind": kind, "title": title, "artist": "Artista", "name": title, "status": status, "pending": pending, "charts": 1}


func _selection() -> ImportSelection:
	var s := ImportSelection.new()
	s.replace_kind("osu", [_entry("osu", "Alba", 0, 10), _entry("osu", "Bosco", 1, 0),
			_entry("osu", "Alba due", 2, 5), _entry("osu", "Cielo", 0, 20)] as Array[Dictionary])
	s.replace_kind("sm", [_entry("sm", "Pack Alba", 0, 100)] as Array[Dictionary])
	return s


func _states(s: ImportSelection) -> Array:
	return range(s.items.size()).map(func(i: int) -> bool: return s.is_on(i))


func test_all_inizio_solo_i_nuovi() -> void:
	var s: ImportSelection = _selection()
	assert_eq(_states(s), [true, false, false, true, true])
	assert_eq(s.pending_bytes(), 130)
	assert_eq(s.chosen("osu").size(), 2)


func test_senza_audio_non_parte_selezionata() -> void:
	var broken: Dictionary = _entry("osu", "Guasta", 0, 0)
	broken["charts"] = 0
	var s := ImportSelection.new()
	s.replace_kind("osu", [broken] as Array[Dictionary])
	assert_eq(_states(s), [false])


func test_scelte_rapide_solo_sulle_voci_visibili() -> void:
	var s: ImportSelection = _selection()
	s.query = "ALBA artista"
	assert_eq(s.visible(), PackedInt32Array([0, 2, 4]))
	s.set_visible(true)
	assert_eq(_states(s), [true, false, true, true, true])
	s.only_new()
	assert_eq(_states(s), [true, false, false, true, true])
	s.set_visible(false, "osu")
	assert_eq(_states(s), [false, false, false, true, true])


func test_intervallo_in_entrambi_i_versi() -> void:
	var s: ImportSelection = _selection()
	s.set_range(0, 2)
	assert_eq(_states(s), [true, true, true, true, true])
	s.set_on(3, false)
	s.set_range(3, 1)
	assert_eq(_states(s), [true, false, false, false, true])


func test_cambiare_una_cartella_conserva_l_altra() -> void:
	var s: ImportSelection = _selection()
	s.set_on(4, false)
	s.replace_kind("osu", [_entry("osu", "Nuova", 0, 1)] as Array[Dictionary])
	assert_eq(s.items.size(), 2)
	assert_eq(_states(s), [false, true])
