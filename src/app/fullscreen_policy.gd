## Regole pure dello schermo intero su PC: quando si può cambiare la finestra, in quale modalità
## e quale tasto lo chiede. Nessun accesso alla finestra: la applica Settings, il tasto lo legge Router.
class_name FullscreenPolicy
extends RefCounted

const TOGGLE_KEY := KEY_F11


## La finestra si tocca solo su PC con uno schermo vero. Le foto (--foto) vogliono una dimensione esatta.
static func can_apply(is_mobile: bool, display_name: String, user_args: PackedStringArray) -> bool:
	if is_mobile or display_name == "headless":
		return false
	for a: String in user_args:
		if a == "--foto" or a.begins_with("--foto="):
			return false
	return true


static func is_fullscreen(mode: DisplayServer.WindowMode) -> bool:
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


## Modalità da impostare. `before` è quella che la finestra aveva prima dello schermo intero:
## una finestra ingrandita torna ingrandita.
## Non esclusivo: Alt+Tab e le finestre di dialogo del sistema restano affidabili.
static func target_mode(on: bool, current: DisplayServer.WindowMode,
		before: DisplayServer.WindowMode) -> DisplayServer.WindowMode:
	if on:
		return current if is_fullscreen(current) else DisplayServer.WINDOW_MODE_FULLSCREEN
	if not is_fullscreen(current):
		return current
	return DisplayServer.WINDOW_MODE_MAXIMIZED if before == DisplayServer.WINDOW_MODE_MAXIMIZED \
			else DisplayServer.WINDOW_MODE_WINDOWED


## True se l'evento chiede il cambio. Tenere premuto conta una volta sola; se il giocatore ha
## assegnato il tasto a una colonna, vince la colonna.
static func is_toggle(event: InputEvent, lane_keys: PackedStringArray) -> bool:
	var k: InputEventKey = event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return false
	var code: Key = k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
	return code == TOGGLE_KEY and not lane_keys.has(OS.get_keycode_string(TOGGLE_KEY))
