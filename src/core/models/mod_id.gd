## Identificatori dei modificatori (mod). Le regole (moltiplicatori, incompatibilità,
## effetti) stanno in src/core/rulesets/mod_system.gd. CONTRATTO CONGELATO.
## Nell'interfaccia si usano i nomi italiani di ModSystem, non sigle di altri giochi.
class_name ModId
extends RefCounted

enum Id {
	EASY,            ## finestre più larghe / OD ridotto
	NO_FAIL,         ## non si perde mai
	HALF_TIME,       ## rate 0.75
	HARD,            ## finestre più strette / OD aumentato
	SUDDEN_DEATH,    ## un MISS = fallito
	PERFECT_ONLY,    ## qualsiasi giudizio non massimo = fallito
	DOUBLE_TIME,     ## rate 1.5
	NIGHTCORE,       ## rate 1.5 con pitch alzato
	DAYCORE,         ## rate 0.75 con pitch abbassato
	HIDDEN,          ## note che spariscono vicino alla linea
	FADE_IN,         ## note che appaiono tardi (copertura dall'alto 20%→70%)
	FLASHLIGHT,      ## visibilità limitata
	MIRROR,          ## 4K: colonne invertite 0↔3, 1↔2
	RANDOM,          ## 4K: permutazione casuale delle colonne (seed in PlaySettings)
	HOLD_OFF,        ## 4K: le note lunghe diventano note singole
	INVERT,          ## 4K: i vuoti diventano note lunghe e viceversa
	CONSTANT_SPEED,  ## ignora i cambi di velocità (SV)
	AUTOPLAY,        ## gioca da solo, punteggio non salvato
}
