## Test del modello degli offset a 3 livelli (OffsetConfig).
extends TestCase


func test_profilo_attivo_e_offset_per_profilo() -> void:
	var c := OffsetConfig.new()
	assert_eq(c.active_profile, OffsetConfig.PROFILE_SPEAKERS)
	c.set_audio_offset_ms(12.0)
	c.set_audio_offset_ms(180.0, OffsetConfig.PROFILE_BLUETOOTH)
	assert_almost(c.audio_offset_ms(), 12.0)
	c.set_active_profile(OffsetConfig.PROFILE_BLUETOOTH)
	assert_almost(c.audio_offset_ms(), 180.0, 0.001, "ogni profilo ha il suo valore")
	c.set_active_profile("inventato")
	assert_eq(c.active_profile, OffsetConfig.PROFILE_BLUETOOTH, "profilo sconosciuto ignorato")
	assert_eq(OffsetConfig.profile_label(OffsetConfig.PROFILE_WIRED), "Cuffie con filo")


func test_dispositivo_associato_al_profilo() -> void:
	var c := OffsetConfig.new()
	assert_eq(c.select_for_device("Speakers (Realtek(R) Audio)"), OffsetConfig.PROFILE_SPEAKERS)
	assert_eq(c.select_for_device("Cuffie (WH-1000XM4 Stereo)"), OffsetConfig.PROFILE_BLUETOOTH, "ipotesi dal nome")
	assert_eq(c.select_for_device("Headphones (USB Audio)"), OffsetConfig.PROFILE_WIRED)
	# l'utente corregge l'associazione: da qui in poi vale quella memorizzata
	c.assign_device("Headphones (USB Audio)", OffsetConfig.PROFILE_CUSTOM)
	assert_eq(c.select_for_device("Headphones (USB Audio)"), OffsetConfig.PROFILE_CUSTOM)
	assert_eq(c.active_profile, OffsetConfig.PROFILE_CUSTOM)


func test_frequenza_dello_schermo() -> void:
	assert_eq(OffsetConfig.refresh_bucket(59.94), 60)
	assert_eq(OffsetConfig.refresh_bucket(143.9), 144)
	assert_eq(OffsetConfig.refresh_bucket(-1.0), 60, "sconosciuta = 60")
	assert_eq(OffsetConfig.refresh_bucket(85.0), 85, "frequenze insolite restano se stesse")
	var c := OffsetConfig.new()
	assert_almost(c.visual_offset_ms(60.0), 0.0, 0.001, "nessun valore: 0")
	c.set_visual_offset_ms(-15.0, 59.94)
	c.set_visual_offset_ms(-6.0, 144.0)
	assert_almost(c.visual_offset_ms(60.0), -15.0)
	assert_almost(c.visual_offset_ms(144.0), -6.0)
	assert_almost(c.visual_offset_ms(120.0), -6.0, 0.001, "120 Hz non calibrato: valore del più vicino (144)")
	assert_false(c.has_visual_offset_for(120.0))


func test_formule_di_giudizio_e_visiva() -> void:
	# rate 1: audio 1000, dispositivo +30, mappa +5 → giudizio 965
	assert_almost(OffsetConfig.judge_time_ms(1000.0, 30.0, 1.0, 5.0, false, 25.0), 965.0)
	# rate 1,5: il dispositivo scala (45), la mappa no (5), l'mp3 si aggiunge solo ai file mp3
	assert_almost(OffsetConfig.judge_time_ms(1000.0, 30.0, 1.5, 5.0, false, 25.0), 950.0)
	assert_almost(OffsetConfig.judge_time_ms(1000.0, 30.0, 1.5, 5.0, true, 25.0), 925.0)
	# visivo: positivo = note più tardi; scala col rate
	assert_almost(OffsetConfig.visual_time_ms(1000.0, 20.0, 1.0), 980.0)
	assert_almost(OffsetConfig.visual_time_ms(1000.0, -20.0, 1.5), 1030.0)


func test_applica_scarto_medio_converte_in_ms_di_brano() -> void:
	assert_almost(OffsetConfig.map_offset_after_mean(10.0, 8.0, 1.0), 18.0)
	# a 1,5× uno scarto di 8 ms reali = 12 ms di brano
	assert_almost(OffsetConfig.map_offset_after_mean(10.0, 8.0, 1.5), 22.0)


func test_tocchi_in_ritardo_si_correggono_aumentando_l_offset() -> void:
	# Convenzione: scarto medio +30 (tardi) → offset +30 → tocco a audio 1030 giudicato a 1000.
	assert_almost(OffsetConfig.judge_time_ms(1030.0, 30.0, 1.0, 0.0, false, 0.0), 1000.0)
	assert_almost(OffsetConfig.judge_time_ms(1030.0, 0.0, 1.0, 30.0, false, 0.0), 1000.0, 0.001, "anche con l'offset mappa")


func test_persistenza_andata_e_ritorno() -> void:
	var c := OffsetConfig.new()
	c.set_audio_offset_ms(40.0, OffsetConfig.PROFILE_WIRED)
	c.set_active_profile(OffsetConfig.PROFILE_WIRED)
	c.assign_device("USB DAC", OffsetConfig.PROFILE_WIRED)
	c.set_visual_offset_ms(-8.0, 120.0)
	c.mp3_offset_ms = 23.0
	var d: Dictionary = c.to_dict()
	assert_eq(int(d["version"]), OffsetConfig.VERSION)
	var back: OffsetConfig = OffsetConfig.from_dict(JSON.parse_string(JSON.stringify(d)))  # anche via JSON (chiavi stringa)
	assert_eq(back.active_profile, OffsetConfig.PROFILE_WIRED)
	assert_almost(back.audio_offset_ms(), 40.0)
	assert_eq(back.profile_for_device("USB DAC"), OffsetConfig.PROFILE_WIRED)
	assert_almost(back.visual_offset_ms(120.0), -8.0)
	assert_almost(back.mp3_offset_ms, 23.0)
	var bad: OffsetConfig = OffsetConfig.from_dict({"active_profile": "xyz", "profile_offsets": "rotto"})
	assert_eq(bad.active_profile, OffsetConfig.DEFAULT_PROFILE, "dati rovinati: valori di default")


func test_migrazione_dai_vecchi_offset() -> void:
	var c: OffsetConfig = OffsetConfig.migrated_from_legacy(25.0, -12.0, 144.0)
	assert_eq(c.active_profile, OffsetConfig.DEFAULT_PROFILE)
	assert_almost(c.audio_offset_ms(), 25.0, 0.001, "vecchio offset audio nel profilo attivo")
	assert_almost(c.visual_offset_ms(144.0), -12.0, 0.001, "vecchio offset visivo alla frequenza attuale")
	assert_almost(c.visual_offset_ms(60.0), -12.0, 0.001, "e per vicinanza alle altre")
	assert_almost(c.audio_offset_ms(OffsetConfig.PROFILE_BLUETOOTH), 0.0)
