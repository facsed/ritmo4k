## Scena di gioco: collega Conductor, Renderer, Judge e Punteggio
## e gestisce l'input (tastiera su PC, multitouch su telefono).
extends Node2D

## Tasti su PC, da sinistra a destra.
const TASTI := [KEY_D, KEY_F, KEY_J, KEY_K]
## I tocchi sopra questa altezza (barra in alto) non contano come colonne.
const ALTEZZA_BARRA := 110.0

const COLORI_GIUDIZI := [Color("8fe3ff"), Color("8fff9e"), Color("ffd36e"), Color("ff6e6e")]

var mappa: Mappa
var conductor: Conductor
var judge: Judge
var punteggio: Punteggio
var renderer: Renderer

## Quante dita/tasti premono ogni colonna (più dita sulla stessa colonna).
var _pressioni: PackedInt32Array = [0, 0, 0, 0]
## Quale colonna ha toccato ogni dito: indice del dito -> colonna.
var _colonna_del_dito: Dictionary = {}
var _finita: bool = false
var _tempo_giudizio: float = 0.0

# Interfaccia (creata da codice in _crea_interfaccia)
var _ui: CanvasLayer
var _lbl_giudizio: Label
var _lbl_combo: Label
var _lbl_punteggio: Label
var _lbl_debug: Label
var _pannello: PanelContainer
var _lbl_pannello: Label
var _box_bottoni: HBoxContainer


func _ready() -> void:
	renderer = Renderer.new()
	add_child(renderer)
	conductor = Conductor.new()
	add_child(conductor)
	_crea_interfaccia()
	get_viewport().size_changed.connect(_su_ridimensiona)
	_su_ridimensiona()

	mappa = ParserOsu.carica_mappa(Globale.percorso_mappa)
	if mappa == null:
		_mostra_pannello("Impossibile caricare la mappa.\nGuarda l'output per il motivo.", false)
		return

	judge = Judge.new()
	judge.prepara(mappa)
	judge.giudicata.connect(_su_giudicata)
	judge.rilascio_anticipato.connect(_su_rilascio_anticipato)
	punteggio = Punteggio.new()

	renderer.mappa = mappa
	renderer.velocita = Globale.velocita
	conductor.offset_utente_ms = Globale.offset_ms

	var stream: AudioStream = Globale.carica_audio(mappa.percorso_audio())
	if stream == null:
		push_warning("Audio mancante: si gioca senza suono")
	conductor.avvia(stream)


func _process(_delta: float) -> void:
	if mappa == null:
		return
	var ora: float = conductor.tempo_attuale()
	judge.controlla_miss(ora)

	renderer.ora = ora
	renderer.queue_redraw()

	_lbl_punteggio.text = "%07d   %.2f%%" % [punteggio.punteggio(mappa.note.size()), punteggio.accuracy()]
	_lbl_combo.text = str(punteggio.combo) if punteggio.combo >= 2 else ""
	_lbl_debug.text = "%d ms   %d FPS   vel %.1f" % [ora, Engine.get_frames_per_second(), renderer.velocita]
	# Il giudizio sparisce piano piano
	_lbl_giudizio.modulate.a = clampf(1.0 - (ora - _tempo_giudizio) / 400.0, 0.0, 1.0)

	if _autoplay:
		_gioca_da_solo(ora)
	# Per i test: "--foto=percorso.png" salva una schermata a 20 secondi.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--foto=") and ora >= 20000.0 and not _foto_fatta:
			_foto_fatta = true
			get_viewport().get_texture().get_image().save_png(arg.trim_prefix("--foto="))

	if not _finita and judge.tutto_giudicato() and ora > mappa.fine_ultima_nota_ms() + 1500:
		_finita = true
		_mostra_risultati()


func _input(event: InputEvent) -> void:
	if mappa == null:
		return
	# --- Tastiera (PC) ---
	if event is InputEventKey and not event.echo:
		var c: int = TASTI.find(event.physical_keycode)
		if c >= 0:
			if event.pressed:
				_premi(c)
			else:
				_rilascia(c)
		elif event.pressed and event.physical_keycode == KEY_ESCAPE:
			_cambia_pausa()
		elif event.pressed and event.physical_keycode in [KEY_EQUAL, KEY_KP_ADD]:
			_cambia_velocita(0.1)
		elif event.pressed and event.physical_keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
			_cambia_velocita(-0.1)
	# --- Multitouch (telefono): ogni dito ha il suo "index" ---
	elif event is InputEventScreenTouch:
		if event.pressed:
			if event.position.y < ALTEZZA_BARRA:
				return
			var c: int = renderer.colonna_da_x(event.position.x)
			if c >= 0:
				_colonna_del_dito[event.index] = c
				_premi(c)
		elif _colonna_del_dito.has(event.index):
			_rilascia(_colonna_del_dito[event.index])
			_colonna_del_dito.erase(event.index)


func _premi(colonna: int) -> void:
	_pressioni[colonna] += 1
	renderer.premute[colonna] = true
	if conductor.in_pausa() or _finita:
		return
	# Il tempo si legge ADESSO, al momento del tocco, non al prossimo frame.
	judge.su_pressione(colonna, conductor.tempo_attuale())


func _rilascia(colonna: int) -> void:
	_pressioni[colonna] = maxi(0, _pressioni[colonna] - 1)
	if _pressioni[colonna] == 0:
		renderer.premute[colonna] = false
		if not conductor.in_pausa():
			judge.su_rilascio(colonna, conductor.tempo_attuale())


func _su_giudicata(_nota: Nota, giudizio: Judge.Giudizio, scarto_ms: float) -> void:
	punteggio.registra(giudizio, scarto_ms)
	_lbl_giudizio.text = Judge.nome(giudizio)
	if giudizio != Judge.Giudizio.MISS:
		# Mostro anche lo scarto: + = in ritardo, - = in anticipo
		_lbl_giudizio.text += "\n%+d ms" % roundi(scarto_ms)
	_lbl_giudizio.add_theme_color_override("font_color", COLORI_GIUDIZI[giudizio])
	_tempo_giudizio = conductor.tempo_attuale()


func _su_rilascio_anticipato(_nota: Nota) -> void:
	punteggio.rompi_combo()


func _cambia_velocita(d: float) -> void:
	renderer.velocita = clampf(renderer.velocita + d, 0.3, 4.0)
	Globale.velocita = renderer.velocita
	Globale.salva_impostazioni()


func _cambia_pausa() -> void:
	if _finita:
		return
	if conductor.in_pausa():
		conductor.riprendi()
		_pannello.hide()
	else:
		conductor.pausa()
		_mostra_pannello("Pausa", true)


func _mostra_risultati() -> void:
	var p := punteggio
	var testo := "Risultato\n\n"
	testo += "%s\n\n" % mappa.descrizione()
	testo += "Punteggio  %07d\n" % p.punteggio(mappa.note.size())
	testo += "Accuracy  %.2f%%\n" % p.accuracy()
	testo += "Combo massima  %d / %d\n\n" % [p.combo_massima, mappa.note.size()]
	testo += "300: %d    100: %d\n50: %d    MISS: %d\n\n" % [p.conteggi[0], p.conteggi[1], p.conteggi[2], p.conteggi[3]]
	testo += "Scarto medio: %+.1f ms\n" % p.scarto_medio()
	testo += "(positivo = tocchi in ritardo)"
	print(testo)
	_mostra_pannello(testo, false)
	if "--esci" in OS.get_cmdline_user_args():
		get_tree().quit()


## --- Autoplay (solo per i test) ---
## Lanciando il gioco con "-- --autoplay" le note si suonano da sole,
## esattamente in tempo: serve a controllare che una partita perfetta
## dia accuracy 100% e combo = numero di note.
var _autoplay: bool = "--autoplay" in OS.get_cmdline_user_args()
var _foto_fatta: bool = false
var _rilascio_auto: Array[float] = [INF, INF, INF, INF]

func _gioca_da_solo(ora: float) -> void:
	for c in 4:
		if ora >= _rilascio_auto[c]:
			_rilascia(c)
			_rilascio_auto[c] = INF
		var nota: Nota = judge.prima_nota_aperta(c)
		if nota != null and ora >= nota.tempo_ms and _rilascio_auto[c] == INF:
			_premi(c)
			_rilascio_auto[c] = (nota.fine_ms if nota.e_lunga() else ora + 60.0)


func _su_ridimensiona() -> void:
	renderer.aggiorna_layout(get_viewport_rect().size)


# ---------------------------------------------------------------------------
# Interfaccia costruita da codice (così è tutta leggibile in un posto solo)
# ---------------------------------------------------------------------------

func _crea_interfaccia() -> void:
	_ui = CanvasLayer.new()
	add_child(_ui)
	var radice := Control.new()
	radice.set_anchors_preset(Control.PRESET_FULL_RECT)
	radice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(radice)

	_lbl_debug = _crea_label(radice, 22, HORIZONTAL_ALIGNMENT_LEFT)
	_lbl_debug.position = Vector2(64, 22)

	_lbl_punteggio = _crea_label(radice, 30, HORIZONTAL_ALIGNMENT_CENTER)
	_larga_tutto_lo_schermo(_lbl_punteggio, 0.0, 60)
	_lbl_combo = _crea_label(radice, 64, HORIZONTAL_ALIGNMENT_CENTER)
	_larga_tutto_lo_schermo(_lbl_combo, 0.3, 0)
	_lbl_giudizio = _crea_label(radice, 48, HORIZONTAL_ALIGNMENT_CENTER)
	_larga_tutto_lo_schermo(_lbl_giudizio, 0.45, 0)

	var bottone_pausa := Button.new()
	bottone_pausa.text = " II "
	bottone_pausa.add_theme_font_size_override("font_size", 34)
	bottone_pausa.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	bottone_pausa.offset_left = -96; bottone_pausa.offset_top = 14
	bottone_pausa.offset_right = -14; bottone_pausa.offset_bottom = 90
	bottone_pausa.pressed.connect(_cambia_pausa)
	radice.add_child(bottone_pausa)

	# Pannello per pausa / risultati / errori
	_pannello = PanelContainer.new()
	radice.add_child(_pannello)
	_pannello.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_pannello.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pannello.grow_vertical = Control.GROW_DIRECTION_BOTH
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 24)
	_pannello.add_child(vbox)
	_lbl_pannello = _crea_label(vbox, 30, HORIZONTAL_ALIGNMENT_CENTER)
	_box_bottoni = HBoxContainer.new()
	_box_bottoni.alignment = BoxContainer.ALIGNMENT_CENTER
	_box_bottoni.add_theme_constant_override("separation", 24)
	vbox.add_child(_box_bottoni)
	_pannello.hide()


## Rende una label larga quanto lo schermo, a una certa altezza
## (altezza_relativa: 0 = in cima, 1 = in fondo) più uno spostamento in pixel.
func _larga_tutto_lo_schermo(l: Label, altezza_relativa: float, spostamento: float) -> void:
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.anchor_top = altezza_relativa
	l.anchor_bottom = altezza_relativa
	l.offset_left = 0.0
	l.offset_right = 0.0
	l.offset_top = spostamento
	l.offset_bottom = spostamento


func _crea_label(padre: Control, dimensione: int, allineamento: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", dimensione)
	l.horizontal_alignment = allineamento
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	padre.add_child(l)
	return l


func _mostra_pannello(testo: String, con_riprendi: bool) -> void:
	_lbl_pannello.text = testo
	for figlio in _box_bottoni.get_children():
		figlio.queue_free()
	if con_riprendi:
		_aggiungi_bottone("Riprendi", _cambia_pausa)
	if mappa != null:
		_aggiungi_bottone("Riprova", func() -> void: get_tree().reload_current_scene())
	_aggiungi_bottone("Menu", func() -> void: get_tree().change_scene_to_file("res://scene/menu.tscn"))
	_pannello.show()


func _aggiungi_bottone(testo: String, azione: Callable) -> void:
	var b := Button.new()
	b.text = "  %s  " % testo
	b.add_theme_font_size_override("font_size", 32)
	b.pressed.connect(azione)
	_box_bottoni.add_child(b)
