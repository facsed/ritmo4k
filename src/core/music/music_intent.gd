## Cosa vuole ascoltare la schermata corrente (v0.7). Ogni schermata, quando si apre, dichiara il
## suo intento con MusicService.apply_intent(): così il servizio non deve ricordarsi chi c'era
## prima (era la causa del brano vecchio nei Risultati della v0.6). Logica pura, testabile.
class_name MusicIntent
extends RefCounted

enum Source {
	NONE,          ## silenzio (partita, calibrazione)
	PLAYLIST,      ## hub: brano corrente o il primo della playlist
	EXTERNAL,      ## Song Select: suona il suo SongClock, il servizio sfuma e tace
	JUST_PLAYED,   ## Risultati: la mappa appena giocata
	KEEP_CURRENT,  ## Impostazioni, Importa: continua quello che c'è, se c'è
}

enum EndMode {
	LOOP,          ## a fine brano si riparte (dal PreviewTime per JUST_PLAYED, da 0 altrimenti)
	ADVANCE,       ## a fine brano si passa al successivo della playlist (con dissolvenza anticipata)
}

var screen_id: StringName = &""
var source: Source = Source.NONE
var end_mode: EndMode = EndMode.LOOP
## Attenuazione in dB rispetto al volume della musica (0 = piena; Risultati -3, Impostazioni -6).
var ducking_db: float = 0.0


static func make(p_screen: StringName, p_source: Source, p_end: EndMode, p_duck: float) -> MusicIntent:
	var i := MusicIntent.new()
	i.screen_id = p_screen
	i.source = p_source
	i.end_mode = p_end
	i.ducking_db = p_duck
	return i


# Factory esplicite: le schermate non combinano flag a mano (niente combinazioni incoerenti).
static func hub() -> MusicIntent:
	return make(&"hub", Source.PLAYLIST, EndMode.ADVANCE, 0.0)


static func song_select() -> MusicIntent:
	return make(&"song_select", Source.EXTERNAL, EndMode.LOOP, 0.0)


static func results() -> MusicIntent:
	return make(&"results", Source.JUST_PLAYED, EndMode.LOOP, -3.0)


static func settings() -> MusicIntent:
	return make(&"settings", Source.KEEP_CURRENT, EndMode.ADVANCE, -6.0)


## Schermate di servizio (Importa): continua quello che c'è, a volume pieno.
static func keep(p_screen: StringName) -> MusicIntent:
	return make(p_screen, Source.KEEP_CURRENT, EndMode.ADVANCE, 0.0)


static func silent(p_screen: StringName) -> MusicIntent:
	return make(p_screen, Source.NONE, EndMode.LOOP, 0.0)


## True se con questo intento i deck del servizio possono suonare.
func wants_sound() -> bool:
	return source != Source.NONE and source != Source.EXTERNAL


## Volume lineare (0..1) dell'attenuazione.
func duck_linear() -> float:
	return db_to_linear(ducking_db)
