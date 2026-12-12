## Formattazione dei numeri e dei tempi per l'interfaccia (logica pura, testata).
## Convenzioni italiane: virgola decimale ("1,05×"), tempi "mm:ss".
class_name UiFormat
extends RefCounted

const RATE_STEP := 0.05


## Millisecondi → "mm:ss" (es. 83500 → "01:23"). I negativi hanno il segno davanti.
static func mm_ss(ms: float) -> String:
	var neg: bool = ms < 0.0
	var total_s: int = floori(absf(ms) / 1000.0)
	var s: String = "%02d:%02d" % [total_s / 60, total_s % 60]
	return "-" + s if neg else s


## Numero con `digits` decimali e la virgola come separatore (es. 3.14159, 2 → "3,14").
static func decimal(v: float, digits: int = 1) -> String:
	var fmt: String = "%." + str(digits) + "f"
	# Arrotondamento "metà lontano da zero" fatto da noi: il %f della libreria C arrotonda le metà
	# esatte (4,25) in modo diverso su Windows (4,3) e su Linux/Android (4,2).
	var p: float = pow(10.0, digits)
	var r: float = roundf(v * p) / p
	return (fmt % r).replace(".", ",")


## Rate con due decimali e il simbolo × (es. 1.05 → "1,05×").
static func rate(r: float) -> String:
	return decimal(r, 2) + "×"


## Millisecondi con segno esplicito (es. 4.25 → "+4,3 ms", -12 → "-12,0 ms").
static func signed_ms(ms: float, digits: int = 1) -> String:
	var s: String = decimal(absf(ms), digits)
	return ("-" if ms < 0.0 else "+") + s + " ms"


## Percentuale da 0..1 (es. 0.98765 → "98,77%").
static func percent(v01: float, digits: int = 2) -> String:
	return decimal(v01 * 100.0, digits) + "%"


## Punteggio con separatore delle migliaia (es. 1234567 → "1.234.567").
static func score(v: int) -> String:
	var digits: String = str(absi(v))
	var out: String = ""
	var count: int = 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "." + out
	return ("-" if v < 0 else "") + out


## Quante mappe hanno un offset personalizzato (diverso da 0), con il singolare giusto:
## "Nessuna mappa ha", "1 mappa ha", "3 mappe hanno". Le voci tornate a 0 (es. +5 e poi −5
## in pausa) non contano.
static func map_offsets_count(offsets: Dictionary) -> int:
	var n: int = 0
	for k in offsets:
		if absf(float(offsets[k])) > 0.0001:
			n += 1
	return n


static func map_offsets_phrase(n: int) -> String:
	if n <= 0:
		return "Nessuna mappa ha"
	return "1 mappa ha" if n == 1 else "%d mappe hanno" % n


## Prossimo valore di rate: passi da 0,05 tra ModSystem.RATE_MIN e RATE_MAX.
## `steps` può essere negativo. Il risultato è sempre arrotondato al passo (niente 1,0500001).
static func step_rate(current: float, steps: int) -> float:
	var v: float = snappedf(current, RATE_STEP) + steps * RATE_STEP
	return snappedf(clampf(v, ModSystem.RATE_MIN, ModSystem.RATE_MAX), RATE_STEP)
