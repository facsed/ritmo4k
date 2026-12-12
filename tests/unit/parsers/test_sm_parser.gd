## Parser .sm/.ssc: note, suddivisioni, offset, timing per chart, file malformati.
extends TestCase

const DIR := "res://tests/data/stepmania/"


## Testo .sm minimo: 120 BPM, un chart dance-single con le misure date (righe separate da \n).
func _sm(measures: Array, extra_tags: String = "") -> String:
	return "#TITLE:T;\n#ARTIST:A;\n#BPMS:0=120;\n%s#NOTES:\n dance-single:\n :\n Hard:\n 7:\n 0,0,0,0,0:\n%s;\n" % [
			extra_tags, ",\n".join(measures)]


func _parse(text: String, ext_ssc: bool = false) -> BeatmapData:
	var all: Array[BeatmapData] = SmParser.parse_text_all(text, ext_ssc)
	return all[0] if not all.is_empty() else null


func _times(b: BeatmapData) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for o in b.hit_objects:
		out.append(o.time_ms)
	return out


func test_fixture_base() -> void:
	var b: BeatmapData = SmParser.parse_file(DIR + "ritmo_base.sm")
	assert_not_null(b)
	assert_eq(b.title, "Prova Base")
	assert_eq(b.artist, "Artista di Prova")
	assert_eq(b.creator, "Autore Prova")
	assert_eq(b.version, "Hard 9", "Difficulty + Meter")
	assert_eq(b.key_count(), 4)
	assert_eq(b.mode, BeatmapData.Mode.MANIA)
	assert_eq(b.source_format, "sm")
	assert_eq(b.preview_time_ms, 12500)
	assert_eq(b.background_filename, "", "sfondo dichiarato ma assente nella cartella: nessuno")
	var no_files: BeatmapData = _parse(FileAccess.get_file_as_string(DIR + "ritmo_base.sm"))
	assert_eq(no_files.background_filename, "sfondo.png", "senza controllo dei file resta il nome del tag")
	assert_eq(b.hit_objects.size(), 6, "4 tap + 1 hold + 1 roll; F, L e mina fuori")
	assert_eq(b.count_kind(HitObjectData.Kind.HOLD), 2)
	assert_eq(_times(b), PackedInt32Array([0, 500, 1000, 1500, 2500, 4000]))
	var hold: HitObjectData = b.hit_objects[2]
	assert_eq(hold.column, 2)
	assert_eq(hold.end_time_ms, 2000)
	var roll: HitObjectData = b.hit_objects[4]
	assert_eq(roll.column, 0)
	assert_eq(roll.end_time_ms, 3500, "roll = nota lunga")
	assert_eq(b.hit_objects[5].column, 0, "keysound 1[0] scartato")
	assert_eq(b.mines.size(), 1)
	assert_eq(b.mines[0], Vector2i(3000, 1))
	assert_false(b.mines_active, "mine spente se mines_enabled è falso")
	assert_true(b.content_hash.length() == 64)
	assert_eq(b.hit_objects[0].index, 0)
	assert_eq(b.timing_points.size(), 1)
	assert_almost(b.timing_points[0].bpm(), 120.0, 0.0001)


func test_mine_attive_con_impostazione() -> void:
	var all: Array[BeatmapData] = SmParser.parse_text_all("#BPMS:0=120;\n#NOTES:dance-single::Easy:1::0M00\n0000\n0000\n0000;", false, "", false, -1, "", 0.0, true)
	assert_true(all[0].mines_active)
	assert_eq(all[0].mines.size(), 1)


func test_suddivisioni_da_4_a_192() -> void:
	for n in [4, 8, 12, 16, 24, 32, 48, 64, 192]:
		var rows: PackedStringArray = PackedStringArray()
		for i in n:
			rows.append("1000" if i == n / 2 or i == 1 else "0000")
		var b: BeatmapData = _parse(_sm(["\n".join(rows)]))
		assert_eq(b.hit_objects.size(), 2, "righe %d" % n)
		# riga 1 = 4/n battiti = 2000/n ms; riga n/2 = battito 2 = 1000 ms
		assert_almost(b.hit_objects[0].time_ms, 2000.0 / n, 0.5, "riga 1 di %d" % n)
		assert_eq(b.hit_objects[1].time_ms, 1000, "metà misura di %d righe" % n)


func test_misure_vuote_contano_quattro_battiti() -> void:
	var b: BeatmapData = _parse(_sm(["0000\n0000\n0000\n0000", "", "1000\n0000\n0000\n0000"]))
	assert_eq(_times(b), PackedInt32Array([4000]), "misura 2 = battito 8")


func test_offset_positivo_e_negativo() -> void:
	var tap: String = "1000\n0000\n0000\n0000"
	var plain: BeatmapData = _parse(_sm([tap, tap]))
	assert_eq(_times(plain), PackedInt32Array([0, 2000]))
	var pos: BeatmapData = _parse(_sm([tap, tap], "#OFFSET:0.009;\n"))
	assert_eq(_times(pos), PackedInt32Array([1991]), "offset +0,009: -9 ms; la nota a -9 ms è prima dell'audio")
	assert_true(pos.warnings.size() > 0, "avviso per l'oggetto scartato")
	var neg: BeatmapData = _parse(_sm([tap, tap], "#OFFSET:-1.250;\n"))
	assert_eq(_times(neg), PackedInt32Array([1250, 3250]), "offset -1,25: +1250 ms")


func test_compensazione_utente() -> void:
	var tap: String = "1000\n0000\n0000\n0000"
	var all: Array[BeatmapData] = SmParser.parse_text_all(_sm([tap, tap], "#OFFSET:-0.100;\n"), false, "", false, -1, "P", 9.0)
	assert_eq(_times(all[0]), PackedInt32Array([109, 2109]), "-OFFSET×1000 + compensazione")
	assert_eq(all[0].pack_name, "P")


func test_bom_crlf_e_commenti() -> void:
	var text: String = char(0xFEFF) + _sm(["1000 // tap\n0000\n0000\n0000"]).replace("\n", "\r\n")
	var b: BeatmapData = _parse(text)
	assert_not_null(b)
	assert_eq(b.title, "T")
	assert_eq(_times(b), PackedInt32Array([0]))


func test_solo_dance_single() -> void:
	var text: String = "#BPMS:0=120;\n#NOTES:dance-double::Hard:8::10000000\n00000000\n00000000\n00000000;\n#NOTES:pump-single::Hard:8::10000\n00000\n00000\n00000;\n#NOTES:dance-single::Easy:2::0100\n0000\n0000\n0000;"
	var all: Array[BeatmapData] = SmParser.parse_text_all(text, false)
	assert_eq(all.size(), 1)
	assert_eq(all[0].version, "Easy 2")
	assert_eq(all[0].hit_objects[0].column, 1)


func test_ssc_timing_per_chart() -> void:
	var all: Array[BeatmapData] = SmParser.parse_file_all(DIR + "split_timing.ssc")
	assert_eq(all.size(), 2, "il dance-double si ignora")
	assert_eq(all[0].version, "Easy 3")
	assert_eq(_times(all[0]), PackedInt32Array([250, 2250]), "120 BPM, offset -0,25")
	assert_eq(all[1].version, "Challenge 12")
	assert_eq(all[1].source_format, "ssc")
	# 60 BPM, stop 1 s a battito 4, stop 0,5 s + warp 2 battiti a battito 8 (battiti 8 e 9 non giudicabili)
	assert_eq(_times(all[1]), PackedInt32Array([250, 4250, 6250, 9750]))
	assert_almost(all[0].timing_points[0].bpm(), 120.0, 0.0001)
	assert_almost(all[1].timing_points[0].bpm(), 60.0, 0.0001)
	assert_eq(all[1].osu_path, DIR + "split_timing.ssc#1")
	assert_true(all[0].content_hash != all[1].content_hash)
	# un solo chart per indice
	var only: BeatmapData = SmParser.parse_file(DIR + "split_timing.ssc#1")
	assert_eq(only.version, "Challenge 12")


func test_fakes_warp_e_scroll() -> void:
	var rows: String = "1000\n1000\n1000\n1000"
	var text: String = _sm([rows, rows], "#FAKES:2=1;\n#SCROLLS:0=1,4=0.5,6=-2;\n")
	var b: BeatmapData = _parse(text)
	assert_eq(_times(b), PackedInt32Array([0, 500, 1500, 2000, 2500, 3000, 3500]), "il battito 2 è fake")
	var svs: PackedFloat64Array = PackedFloat64Array()
	for tp in b.timing_points:
		if not tp.uninherited:
			svs.append(tp.sv)
	assert_eq(svs, PackedFloat64Array([1.0, 0.5, 0.0]), "scroll negativo limitato a 0")


func test_speeds_diventano_sv() -> void:
	var b: BeatmapData = _parse(_sm(["1000\n0000\n0000\n0000"], "#SPEEDS:0=2=0=0,4=0.5=0=0;\n"))
	var svs: PackedFloat64Array = PackedFloat64Array()
	for tp in b.timing_points:
		if not tp.uninherited:
			svs.append(tp.sv)
	assert_eq(svs, PackedFloat64Array([2.0, 0.5]))


func test_sv_riaffermato_dopo_cambio_bpm() -> void:
	var b: BeatmapData = _parse(_sm(["1000\n0000\n0000\n0000"], "#SCROLLS:0=0.5;\n").replace("#BPMS:0=120;", "#BPMS:0=120,4=180;"))
	# il punto rosso azzera l'SV nel modello: dopo il rosso a battito 4 serve un verde a 0,5
	var ok: bool = false
	for i in b.timing_points.size():
		var tp: TimingPointData = b.timing_points[i]
		if tp.uninherited and absf(tp.time_ms - 2000.0) < 0.5:
			var nxt: TimingPointData = b.timing_points[i + 1]
			ok = not nxt.uninherited and is_equal_approx(nxt.sv, 0.5)
	assert_true(ok)
	assert_almost(b.sv_at(2500.0), 0.5, 0.0001)


func test_hold_in_warp_o_con_fine_in_warp() -> void:
	# warp sui battiti [2,4): la nota a 2 sparisce; l'hold che parte a 0 e finisce a 3 (dentro il
	# warp) resta e finisce al tempo del battito 2 (1000 ms), perché il warp non consuma tempo.
	var rows: String = "0200\n0000\n1000\n0300"
	var b: BeatmapData = _parse(_sm([rows], "#WARPS:2=2;\n"))
	assert_eq(b.hit_objects.size(), 1)
	assert_eq(b.hit_objects[0].kind, HitObjectData.Kind.HOLD)
	assert_eq(b.hit_objects[0].column, 1)
	assert_eq(b.hit_objects[0].end_time_ms, 1000)
	# testa dentro il warp: l'hold intero non è giudicabile
	var c: BeatmapData = _parse(_sm(["0000\n0000\n0200\n0300"], "#WARPS:2=2;\n"))
	assert_eq(c.hit_objects.size(), 0)


func test_file_malformato() -> void:
	var b: BeatmapData = SmParser.parse_file(DIR + "malformato.sm")
	assert_not_null(b)
	assert_eq(b.title, "Rotto", "tag non chiuso: il successivo si legge lo stesso")
	assert_eq(b.artist, "X")
	assert_eq(b.version, "Beginner 1")
	assert_eq(_times(b), PackedInt32Array([0, 4000]), "hold senza fine = tap; la misura vuota vale 4 battiti")
	assert_eq(b.count_kind(HitObjectData.Kind.HOLD), 0)
	assert_true(b.warnings.size() >= 2, "avvisi per hold orfano e riga corta")
	assert_null(_parse("niente"))
	assert_null(_parse("#TITLE:x;\n#NOTES:dance-single:"))
	assert_null(SmParser.parse_file(DIR + "non_esiste.sm"))


func test_percorsi_chart() -> void:
	assert_eq(SmParser.file_of("a/b.ssc#3"), "a/b.ssc")
	assert_eq(SmParser.chart_index_of("a/b.ssc#3"), 3)
	assert_eq(SmParser.chart_index_of("a/b.ssc"), -1)
	assert_eq(SmParser.file_of("a/b#c.sm"), "a/b#c.sm")
	assert_true(SmParser.is_sm_file("a/B.SSC#1"))
	assert_false(SmParser.is_sm_file("a/b.osu"))
	assert_eq(SmParser.pack_from_path("user://songs/Pack Uno/Canzone/x.ssc#0"), "Pack Uno")
	assert_eq(SmParser.pack_from_path("user://songs/Canzone/x.ssc"), "")
	assert_eq(SmParser.pack_from_path("res://songs/x/y.ssc"), "")
