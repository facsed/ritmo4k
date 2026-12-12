## Stato della classifica durante la partita: punteggi dei rivali al tempo t (modalità "live")
## o finali ("final"), posizione del giocatore e righe da mostrare.
## Righe: al massimo VISIBLE_RIVALS rivali più la riga del giocatore. Se il giocatore è nei primi
## posti si vedono i primi; più in basso si vedono il #1 e i rivali attorno a lui (quelli da
## superare subito sopra, uno sotto).
## Nessuna allocazione in update(): array dimensionati in setup() e riordinati sul posto
## (insertion sort: pochi elementi e ordine quasi uguale tra un aggiornamento e l'altro).
class_name LiveLeaderboardState
extends RefCounted

const VISIBLE_RIVALS := 5

## entries[0..n-1] = rivali (ordinati per punteggio finale), entries[n] = giocatore.
var entries: Array[LeaderboardEntry] = []
## Punteggio e accuratezza correnti di ogni voce (stesso indice di entries).
var current_scores := PackedInt32Array()
var current_acc := PackedFloat32Array()
## Indici di entries in ordine di classifica (posizione 1 = order[0]).
var order := PackedInt32Array()
## Indici delle righe visibili, in ordine di classifica; visible_count quelle valide.
var visible := PackedInt32Array()
var visible_count: int = 0
## Posizione (1 = primo) del giocatore dopo l'ultimo update.
var player_rank: int = 1
## Posizioni guadagnate dal giocatore nell'ultimo update (> 0 = sorpasso).
var gained: int = 0
var live: bool = true

var _rank_of := PackedInt32Array()


## mode: "live" (confronto al tempo t) o "final" (contro i punteggi finali).
func setup(rivals: Array[LeaderboardEntry], player: LeaderboardEntry, mode: String = "live") -> void:
	entries = rivals.duplicate()
	player.is_player = true
	entries.append(player)
	live = mode != "final"
	var n: int = entries.size()
	current_scores.resize(n)
	current_acc.resize(n)
	order.resize(n)
	_rank_of.resize(n)
	visible.resize(VISIBLE_RIVALS + 1)
	for i in n:
		order[i] = i
		current_scores[i] = 0 if live else entries[i].score
		current_acc[i] = 1.0 if live else entries[i].accuracy
	player_rank = n
	_sort()
	_pick_visible()
	gained = 0


func player_index() -> int:
	return entries.size() - 1


func rival_count() -> int:
	return entries.size() - 1


## Posizione (1 = primo) della voce i.
func rank_of(i: int) -> int:
	return _rank_of[i] + 1


## Aggiorna punteggi, ordine e righe visibili. t_ms = tempo della mappa, progress = 0..1 del brano
## (fallback dei rivali senza replay), player_score/acc = valori dell'HUD.
func update(t_ms: float, progress: float, player_score: int, player_acc: float) -> void:
	var p: int = player_index()
	if live:
		for i in p:
			current_scores[i] = entries[i].score_at(t_ms, progress)
			current_acc[i] = entries[i].accuracy_at(t_ms)
	current_scores[p] = player_score
	current_acc[p] = player_acc
	var before: int = player_rank
	_sort()
	gained = maxi(0, before - player_rank)
	_pick_visible()


## A pari punteggio resta davanti chi c'era già (il rivale): il giocatore passa solo superando.
func _ahead(a: int, b: int) -> bool:
	var sa: int = current_scores[a]
	var sb: int = current_scores[b]
	if sa != sb:
		return sa > sb
	var p: int = player_index()
	if a == p:
		return false
	if b == p:
		return true
	return a < b  # rivali: vale l'ordine dei punteggi finali (a pari, il più vecchio)


func _sort() -> void:
	var n: int = order.size()
	for i in range(1, n):
		var v: int = order[i]
		var j: int = i - 1
		while j >= 0 and _ahead(v, order[j]):
			order[j + 1] = order[j]
			j -= 1
		order[j + 1] = v
	for r in n:
		_rank_of[order[r]] = r
	player_rank = _rank_of[player_index()] + 1


func _pick_visible() -> void:
	var n: int = order.size()
	visible_count = 0
	var pr: int = player_rank - 1  # posizione 0-based del giocatore
	if n <= VISIBLE_RIVALS + 1 or pr <= VISIBLE_RIVALS:
		# primi posti: le prime righe, giocatore compreso
		for r in mini(n, VISIBLE_RIVALS + 1):
			visible[visible_count] = order[r]
			visible_count += 1
		return
	# più in basso: il #1, poi i rivali subito sopra e uno sotto il giocatore
	visible[0] = order[0]
	visible_count = 1
	var below: int = 1 if pr + 1 < n else 0
	var above: int = VISIBLE_RIVALS - 1 - below
	for r in range(pr - above, pr + below + 1):
		visible[visible_count] = order[r]
		visible_count += 1
