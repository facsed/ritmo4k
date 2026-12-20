# Resonance G7 · verifica del 13 dicembre 2026

**Rilascio sospeso.** Windows passa i controlli funzionali indicati sotto. I tempi sono diagnostici. Controllo applicazioni di Windows ha bloccato il template Release anche al secondo tentativo. Android 60 e 120 Hz non qualificati, nessun dispositivo elencato da ADB. Mancano misure fisiche di input e sincronia.

## Catalogo su Windows

Godot 4.8.stable.official.6b1d9928d, eseguibile console editor, Ryzen 5 5600. Cinque coppie A/B alternate dopo una prova preliminare. A riproduce SongListLogic e SongCatalog locali di G6 in uno script esterno, B usa gli script del progetto. Entrambe usano la stessa fixture. La baseline G0 su 505 mappe non è confrontabile.

Millisecondi, mediana / massimo su cinque avvii. Per n=5 p95 e p99 empirici a rango superiore coincidono con il massimo e non stimano bene la coda. Tempi di lavoro headless, compresa attesa del worker per le righe successive all'ordinamento isolato. Esclusi debounce, disco, pubblicazione UI e rendering.

| Operazione | 10k A | 10k B | 20k A | 20k B |
|---|---:|---:|---:|---:|
| Ordinamento titolo isolato | 165,8 / 172,8 | 63,5 / 64,2 | 397,6 / 415,6 | 140,5 / 142,7 |
| Prima vista completa | 285,2 / 293,6 | 168,4 / 176,0 | 627,5 / 663,4 | 356,8 / 375,0 |
| città 0000 | 2,55 / 2,66 | 2,55 / 2,58 | 4,85 / 5,24 | 4,89 / 5,05 |
| tamburri | 25,6 / 33,9 | 23,9 / 25,0 | 54,4 / 59,3 | 56,4 / 57,4 |
| autore 3 | 76,2 / 93,7 | 43,3 / 48,2 | 216,5 / 257,9 | 123,2 / 134,4 |
| v1 | 117,6 / 148,0 | 64,0 / 76,8 | 264,4 / 281,4 | 155,0 / 162,2 |
| Ritorno vista completa | 0,071 / 0,096 | 0,066 / 0,158 | 0,076 / 0,084 | 0,076 / 0,081 |

Il calcolo ripetuto delle minuscole nel comparatore è stato sostituito da un dizionario temporaneo solo per titolo. Restano gli spareggi per NPS e versione. A 20k le query ampie superano già da sole i 100 ms. La mediana del refuso a 20k sale di 2 ms con intervalli sovrapposti, senza miglioramento dimostrato. Non cambiano il motore fuzzy né il clock.

Corpus deterministico di metadati in tests/unit/perf/catalog_probe.gd e test_song_catalog.gd, 0/1/10000/20000 chart, due difficoltà per set, pack 80/20 per i cataloghi grandi, Unicode e modalità miste. Stessa sequenza di percorsi SHA-256 per tutte le 120 coppie di query. Eliminati 20 errori complessivi di FuzzySearch con limite nullo sul corpus vuoto. Nel workspace resonanceQA/g7-original.gd contiene A, g7-a1.log … g7-b5.log riportano tempi in µs e hash. Nessun contenuto audio o immagine nel corpus sintetico.

Memoria statica Godot a 20k rispetto ai metadati già allocati, 20 cicli v1 → vista completa. 34,56 MiB con filtro e 22,02 MiB al ritorno, stabili. Include gruppi e viste pack, non isola i 12 MiB di soli indici. Non misura picco temporaneo di ordinamento, RSS, texture o cache audio.

## Riproduzione

Dalla radice del progetto con APPDATA di prova Windows impostato su una cartella dedicata di nome res-g7. I test usano il binario console Godot 4.8.

```text
godot --headless --path . --script res://tests/unit/perf/catalog_probe.gd
godot --headless --path . --script res://tests/unit/perf/catalog_probe.gd -- --cycles
godot --path . res://tests/smoke/navigation_probe.tscn
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . res://tests/smoke/smoke_test.tscn
```

## Navigazione e regressioni

Windows, Radeon RX 7600, Vulkan 1.4.315 Forward Mobile, 1280×720, display riportato a 240 Hz. Una sessione editor con 30 s di riscaldamento e 30 s di selezioni dirette ogni 60 ms su sette chart incluse. 499 cambi effettivi su 500 richieste, che possono anche selezionare la chart corrente. Non è una misura dei tocchi. Smoke headless in parte concomitante.

| 7.201 campioni | p50 | p95 | p99 | max |
|---|---:|---:|---:|---:|
| Intervallo main loop ms | 4,161 | 4,450 | 4,536 | 9,374 |
| Draw call | 98 | 101 | 101 | 101 |

Texture totali a fine prova 22,47 MiB secondo RenderingServer. Nessuna deduzione su presentazione, GPU o latenza da questi intervalli. Nessuna baseline grafica equivalente a G0. 396 test unitari passati, smoke senza problemi rilevati, 12/12 righe di accuratezza, combo e grado identiche a G6. Resta l'avviso ObjectDB preesistente in uscita dallo smoke.

Per la qualifica seguire F di RESONANCE_PLAN.md. Mancano export Release comparabili, sessioni sostenute da 15 min, CPU/GPU e frame presentati, upload e audio, corpus fisico grande con import e skin, fling reale e almeno 100 contatti per profilo con riferimento esterno. Nessun verdetto positivo su timing, dropout, temperatura o pacing mobile.
