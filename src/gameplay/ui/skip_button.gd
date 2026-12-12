## Pulsante "Salta »" della partita (v0.6, piano 3.5). Solo vista: quando e dove saltare lo
## decide SkipController (logica pura); la schermata chiama show_state() a ogni frame.
## - in basso a destra nell'area sicura, almeno 148×56 px (bersaglio comodo per il pollice);
## - sottile barra di avanzamento sul bordo inferiore e dissolvenza negli ultimi 500 ms;
## - va registrato come Control BLOCCANTE nel TouchInputRouter: un tocco qui non è un colpo;
## - su PC: Spazio (o Invio, se Spazio è un tasto di gioco), senza ripetizione automatica.
class_name SkipButton
extends Button

signal skip_requested

const SKIP_BUTTON_MIN_SIZE := Vector2(148.0, 56.0)
const SKIP_FADE_OUT_MS := 500.0

## Tasto della tastiera che salta (KEY_SPACE o KEY_ENTER).
var shortcut_key: Key = KEY_SPACE
var _progress: float = 0.0


func _init() -> void:
	text = "Salta  »"
	focus_mode = Control.FOCUS_NONE  # Spazio/Invio non devono "premerlo" via focus
	custom_minimum_size = SKIP_BUTTON_MIN_SIZE
	visible = false
	add_theme_font_size_override("font_size", 22)
	pressed.connect(func() -> void: skip_requested.emit())


## Sceglie la scorciatoia: Spazio, oppure Invio se Spazio è già un tasto delle corsie.
func choose_shortcut(lane_keys: PackedStringArray) -> void:
	shortcut_key = KEY_SPACE
	for k in lane_keys:
		if OS.find_keycode_from_string(k) == KEY_SPACE:
			shortcut_key = KEY_ENTER
			return


## Aggiorna visibilità, trasparenza e barra. rate: per convertire i ms di mappa in ms reali.
func show_state(s: SkipController.SkipState, rate: float) -> void:
	visible = s.visible
	if not s.visible:
		return
	var remaining_real: float = s.remaining_ms / maxf(0.05, rate)
	modulate.a = clampf(remaining_real / SKIP_FADE_OUT_MS, 0.0, 1.0)
	_progress = s.progress
	tooltip_text = "Salta (%s)" % OS.get_keycode_string(shortcut_key)
	queue_redraw()


func _draw() -> void:
	# barra di avanzamento sul bordo inferiore: quanto manca prima che il pulsante sparisca
	var h: float = 4.0
	draw_rect(Rect2(6.0, size.y - h - 3.0, (size.x - 12.0), h), Color(Palette.TEXT_MUTED, 0.25))
	draw_rect(Rect2(6.0, size.y - h - 3.0, (size.x - 12.0) * (1.0 - _progress), h), Palette.ACCENT_MANIA)


## Tastiera: arriva prima del router (il pulsante è aggiunto dopo, quindi riceve per primo).
func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and (k.keycode == shortcut_key or k.physical_keycode == shortcut_key):
		skip_requested.emit()
		get_viewport().set_input_as_handled()
