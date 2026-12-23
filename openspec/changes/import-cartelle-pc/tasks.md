# Tasks

## 1. Importatore dei set .osu

- [x] 1.1 Aggiungere `src/runtime/osu_folder_importer.gd` con `find_sets` (4K, sottocartelle, stato, dimensioni, nomi in conflitto) e verificare con test su cartelle sintetiche in `tests/unit/runtime/test_osu_folder_importer.gd`
- [x] 1.2 Aggiungere `import_set` (copia a blocchi, `.part`, chart per ultime) e verificare con test: altre modalità e video esclusi, maiuscole diverse, audio mancante, percorso fuori dal set, interruzione, origine invariata, seconda importazione senza riscritture
- [x] 1.3 Documentare le firme in `docs/CONTRATTI.md` e la voce nella tabella Formati di `docs/GDD.md`, verificando che coincidano con il codice

## 2. Coda e pack

- [x] 2.1 Scrivere il test che riproduce il rifiuto di una cartella .osu, poi instradare le cartelle in `Imports._extract` e verificare che passi per set singolo, `Songs` intera e cartella mista
- [x] 2.2 Aggiungere `Imports.submit_osu_sets` con avanzamento, arresto tra set e nuovo tentativo; verificare con un test che un set guasto su dieci lasci importare gli altri nove
- [x] 2.3 Saltare i file identici in `PackImporter._import_folder` e verificare con un test che la data dei file non cambi e che i test esistenti dei pack restino verdi

## 3. Sorgenti e impostazioni

- [x] 3.1 Aggiungere `src/runtime/song_sources.gd` e verificare con test su radici simulate: posizione predefinita, `BeatmapDirectory`, cartella assente, libreria di Ritmo4K rifiutata
- [x] 3.2 Salvare le due cartelle scelte in `UserSettings` e verificare con un test che si ricarichino e che una cartella sparita venga ignorata

## 4. Schermata

- [x] 4.1 Aggiungere `src/ui/logic/import_selection.gd` e verificare con test: selezione iniziale, filtro, intervallo, solo nuovi, totali
- [x] 4.2 Creare la schermata con elenco, ricerca, comandi rapidi, riepilogo dello spazio e conferma, più il percorso in `Router`; verificare con uno smoke che la conferma porti le mappe in libreria
- [x] 4.3 Aggiungere il comando nella schermata di importazione solo su PC e verificare con uno smoke che manchi in modalità telefono
- [x] 4.4 Verificare con screenshot a 1280×720 e 1920×1080 elenco pieno, elenco vuoto e copia in corso
- [x] 4.5 Aggiornare `CHANGELOG.md`, `LEGGIMI.md` e `docs/ARCHITECTURE.md` e verificare i nomi citati

## 5. Integrazione

- [x] 5.1 Misurare lettura e copia con 5.000 set sintetici, controllare che la finestra risponda e riportare i tempi in `docs/PERFORMANCE.md`
- [x] 5.2 Eseguire la suite completa e `git diff --check`, riportando errori e prove saltate
- [ ] 5.3 Provare sul PC del Director con le cartelle reali: individuazione, selezione parziale, una partita per formato, seconda importazione
