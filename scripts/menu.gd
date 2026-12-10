## Menu iniziale: elenco delle mappe, velocità e offset.
## Cerca i .osu in res://maps (dentro il gioco) e in user://maps (le tue).
extends Control

var _lista: VBoxContainer
var _lbl_velocita: Label
var _lbl_offset: Label


func _ready() -> void:
	# Per i test: "-- --mappa=res://..." salta il menu e apre subito la mappa.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mappa="):
			Globale.percorso_mappa = arg.trim_prefix("--mappa=")
			get_tree().change_scene_to_file.call_deferred("res://scene/gioco.tscn")
			return

	set_anchors_preset(Control.PRESET_FULL_RECT)
	var margini := MarginContainer.new()
	margini.set_anchors_preset(Control.PRESET_FULL_RECT)
	for lato in ["left", "right", "top", "bottom"]:
		margini.add_theme_constant_override("margin_" + lato, 36)
	add_child(margini)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	margini.add_child(vbox)

	_aggiungi_label(vbox, "Ritmo4K", 56)
	_aggiungi_label(vbox, "prototipo - fasi 1-4", 24)

	# Velocità
	var riga_vel := HBoxContainer.new()
	vbox.add_child(riga_vel)
	_lbl_velocita = _aggiungi_label(riga_vel, "", 30)
	_lbl_velocita.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aggiungi_bottone(riga_vel, " - ", func() -> void: _cambia(-0.1, 0))
	_aggiungi_bottone(riga_vel, " + ", func() -> void: _cambia(0.1, 0))

	# Offset
	var riga_off := HBoxContainer.new()
	vbox.add_child(riga_off)
	_lbl_offset = _aggiungi_label(riga_off, "", 30)
	_lbl_offset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aggiungi_bottone(riga_off, " -5 ", func() -> void: _cambia(0, -5))
	_aggiungi_bottone(riga_off, " +5 ", func() -> void: _cambia(0, 5))
	_aggiorna_impostazioni()

	_aggiungi_label(vbox, "Mappe", 36)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)
	_lista = VBoxContainer.new()
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lista.add_theme_constant_override("separation", 12)
	scroll.add_child(_lista)

	var aiuto := _aggiungi_label(vbox,
			"PC: tasti D F J K, Esc = pausa, +/- = velocità.\n"
			+ "Le tue mappe .osu (mania 4K, con il loro audio) vanno in:\n"
			+ ProjectSettings.globalize_path(Globale.CARTELLA_MAPPE_UTENTE), 20)
	aiuto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_riempi_lista()

	# Per i test: "--foto-menu=percorso.png" salva una schermata del menu ed esce.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--foto-menu="):
			await get_tree().create_timer(1.0).timeout
			get_viewport().get_texture().get_image().save_png(arg.trim_prefix("--foto-menu="))
			get_tree().quit()


func _riempi_lista() -> void:
	var trovate: int = 0
	for percorso in _cerca_osu("res://maps") + _cerca_osu(Globale.CARTELLA_MAPPE_UTENTE):
		var mappa: Mappa = ParserOsu.carica_mappa(percorso)
		if mappa == null:
			continue  # il motivo è già stampato dal parser
		trovate += 1
		var b := _aggiungi_bottone(_lista, "%s\n%d note" % [mappa.descrizione(), mappa.note.size()],
				func() -> void:
					Globale.percorso_mappa = percorso
					get_tree().change_scene_to_file("res://scene/gioco.tscn"))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if trovate == 0:
		_aggiungi_label(_lista, "Nessuna mappa 4K trovata.", 26)


## Cerca i file .osu in una cartella e nelle sue sottocartelle.
func _cerca_osu(cartella: String) -> PackedStringArray:
	var risultato: PackedStringArray = []
	if not DirAccess.dir_exists_absolute(cartella):
		return risultato
	for f in DirAccess.get_files_at(cartella):
		if f.get_extension().to_lower() == "osu":
			risultato.append(cartella.path_join(f))
	for d in DirAccess.get_directories_at(cartella):
		risultato.append_array(_cerca_osu(cartella.path_join(d)))
	return risultato


func _cambia(d_velocita: float, d_offset: float) -> void:
	Globale.velocita = clampf(Globale.velocita + d_velocita, 0.3, 4.0)
	Globale.offset_ms += d_offset
	Globale.salva_impostazioni()
	_aggiorna_impostazioni()


func _aggiorna_impostazioni() -> void:
	_lbl_velocita.text = "Velocità: %.1f" % Globale.velocita
	_lbl_offset.text = "Offset: %+d ms" % roundi(Globale.offset_ms)


func _aggiungi_label(padre: Control, testo: String, dimensione: int) -> Label:
	var l := Label.new()
	l.text = testo
	l.add_theme_font_size_override("font_size", dimensione)
	padre.add_child(l)
	return l


func _aggiungi_bottone(padre: Control, testo: String, azione: Callable) -> Button:
	var b := Button.new()
	b.text = testo
	b.add_theme_font_size_override("font_size", 28)
	b.custom_minimum_size = Vector2(80, 72)
	b.pressed.connect(azione)
	padre.add_child(b)
	return b
