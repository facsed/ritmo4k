## Orientamento dello schermo su telefono e tablet: la partita segue «Orientamento in partita»,
## ogni altra schermata «Orientamento dei menu». Regola pura: la applica Router.
class_name OrientationPolicy
extends RefCounted


## I menu seguono il sensore nei due versi. La partita in verticale resta bloccata: capovolgersi
## a metà brano scambierebbe le colonne sotto le dita.
static func target(in_game: bool, menu_orientation: String, game_layout: String) -> DisplayServer.ScreenOrientation:
	if in_game:
		return DisplayServer.SCREEN_PORTRAIT if game_layout == "portrait" else DisplayServer.SCREEN_SENSOR_LANDSCAPE
	return DisplayServer.SCREEN_SENSOR_PORTRAIT if menu_orientation == "portrait" else DisplayServer.SCREEN_SENSOR_LANDSCAPE
