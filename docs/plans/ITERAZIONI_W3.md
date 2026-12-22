# Iterazioni autonome · grafica e difetti

Sessione del 2026-12-21, branch `wave3/iterazioni`, base `0aaccbf`. Il Director ha chiesto iterazioni autonome per circa 5 ore. Ogni passo è descritto con il problema osservato, la prova di regressione, la correzione e la verifica.
Il registro non approva il design: le decisioni su numeri e meccaniche restano aperte in [GDD](../GDD.md) §12.

| # | Area | Problema osservato | Prova | Esito |
|---|---|---|---|---|
| 1 | Partita | Le mappe senza sfondo mostravano un fondo piatto | test_cover_placeholder, catture 4K e Tamburo | Ripiego sulla copertina del set (commit d18d42b) |
| 2 | Mod | Il pannello indicava Immortale ×0,50 in 4K Moderna e il totale ignorava la modalità di punteggio | test_mods | ModSystem.mod_multiplier condiviso (2ba9e1e) |
| 3 | Import | Un .osz con sole mappe standard o 7K risultava importato | test_library | Intestazioni controllate prima dell'estrazione (2e5ba8c) |
| 4 | Tema | La barra di scorrimento toccava valori, pulsanti «+» e «Avvia» nelle impostazioni e nei pannelli | test_ui_logic, catture impostazioni e mod | 12 px tra contenuto e barra (64db589) |
| 5 | Import | Dalla revisione di Codex: passavano mappe senza oggetti validi, mappe solo dietro percorsi rifiutati e sezioni in ordine insolito | test_library (3 casi) | Lettura completa e percorsi filtrati (da5ded3) |
| 6 | Libreria | Dopo una ricerca vuota il totale delle mod restava quello del brano precedente | Lettura del codice (Codex) | Totale aggiornato allo svuotamento (e226f56) |
| 7 | Prestazioni | `ModSystem.definition()` ricreava 18 dizionari a ogni giudizio in punteggio Moderno | test_mods | Indice statico in sola lettura (77f6751) |
| 8 | Calibrazione | Titolo 4K sopra la prima colonna, suggerimento dei tasti sul bordo della corsia del Tamburo | smoke del wizard, catture | Titolo adattato e suggerimento sotto la corsia (e63d34b) |
| 9 | Libreria | Nella vista lista le righe senza immagine lasciavano un buco di 48 px | Catture lista | Copertina procedurale anche nelle righe (826c0f5) |
| 10 | 4K | Una nota scaduta all'istante dell'input prendeva il colpo della successiva a seconda del frame | test_mania_ruleset | press() aggiorna prima al tempo dell'input (4e2c725) |
| 11 | Tamburo | Un rullo subito dopo una nota le rubava il colpo, anche in automatico | test_taiko_ruleset | Il tick in anticipo cede a una nota giudicabile (c6b65c3) |
| 12 | Tamburo | Una mappa di soli rulli dava 250.000 punti senza input | test_scoring | Combo a 0 senza colpi normali (156d2f3) |
| 13 | Tamburo | Effetti fuori tempo spostati con il rate applicato due volte | test_scroll_mapper | effect_dx() (6b91a5b) |
| 14 | Partita | Focus perso nel conto alla rovescia senza pausa; pratica che accumulava eventi | Lettura del codice | c7a5ed8, senza test unitario (autoload) |
| 15 | Rendering | Forme oltre la capacità del lotto SDF sparite per tutta la partita | test_render_logic | Crescita dopo un frame pieno (e86a5a9) |
| 16 | Automatico | Girandole fallite con frame lenti (3 colpi su 8) | test_autoplay_driver | AutoplayDriver aggiorna tra gli istanti (498c0d1) |
| 17 | Salute | Rigenerazione sulle note lunghe dipendente dalla cadenza | test_scoring, test_autoplay_driver | Salute all'istante dell'input (6c7066e) |
| 18 | Player | La card mostrava «osu!» o «Etterna» come origine del brano | test_nessun_nome_di_altri_giochi_nei_testi | Modalità del brano (f25077b) |
| 19 | Home | Pannello Accesso con un riquadro vuoto senza avatar | Catture `--azione=accesso` | Riquadro nascosto senza immagine (d6523fd) |
| 20 | 4K | Con Nascosto la copertura tagliava a metà i recettori | Catture Nascosto | Copertura fino al bordo superiore dei recettori (c7d688c) |
| 21 | Partita | Partita fallita: Riprova ed Esci con lo stesso peso e senza fuoco | Catture del fallimento 4K e Tamburo | Riprova principale, foto anche a partita fallita (fa542a3) |
| 22 | Import | Reimportare la cartella di un pack installato ne svuotava i file (Codex) | test_sm_pack_import | Lettura prima della scrittura, file già al loro posto saltati (0d2ce21) |
| 23 | Import | Righe vuote e minuscole nel registro delle attività | test_import_progress, cattura | ImportProgress.log_line() (de8c014) |
| 24 | Risultati | Legenda «Coda» nel Tamburo | Cattura `--modo=tamburo` | Voce solo in 4K (5712d55) |
| 25 | Libreria | Dopo una riscansione la partita usava la mappa vecchia dalla cache (Codex) | test_library_incremental | Cache LRU ripulita alla pubblicazione (88e97a6) |
| 26 | Calibrazione | Offset visivo oltre ±150 ridotto e risalvato senza toccarlo (Codex) | test_calibration_flow | Limite solo sulle modifiche (5c046e4) |
| 27 | Record | Punteggi 4K mostrati su una mappa Tamburo con lo stesso percorso (Codex) | test_score_storage | best_scores() per modalità (15f87ce) |
| 28 | Partita | Riprova dai Risultati perdeva la velocità cambiata in pausa; storici senza replay con UR 0 (Codex) | Lettura del codice | 336c99e, senza test unitario (autoload) |
| 29 | Tasti | Con layout diversi un tasto attivava la corsia di un altro (Codex) | test_key_lane_map | Prima il codice fisico (19fab2f) |
| 30 | Musica | Brano rimosso ancora nella card e in riproduzione (Codex) | astra_probe: 2 errori prima, 0 dopo | Riconciliazione all'ingresso nell'hub (b99d58c) |
| 31 | Skin | Reimport con lo stesso nome mescolava skin vecchia e nuova (Codex) | test_skin_pipeline | Estrazione in cartella temporanea (d3e8d46) |
| 32 | Skin | Dalla revisione di Codex: skin vecchia persa se lo spostamento falliva, estrazioni parziali installate, cartella temporanea in conflitto con un nome valido, skin in uso non ricaricata | test_skin_pipeline (2 casi), astra_probe | Copia di riserva, estrazione completa, cartella skins_import (57d5815) |
| 33 | Musica, tasti, calibrazione | Dalla revisione di Codex: caricamento del brano rimosso ancora applicato, audio sostituito non ricaricato, lettera logica che toccava la corsia di un altro tasto fisico, «+1» da +220 a +150 | test_key_lane_map, test_calibration_flow, astra_probe | 8f6506c |
| 34 | Risultati | In verticale voto a metà altezza e grafico alto come lo schermo | Catture 720×1280 e 1280×720 | Colonne impilate (f45f4ef) |
| 35 | Partita | Nota lunga ancora tenuta durante la pausa | Test di regressione | Rilascio al momento della pausa (9259b10) |
| 36 | Record | Nessun badge per l'HP personalizzato | Test di regressione | Badge HP e ambito «stesse mod» (85c283d) |
| 37 | Libreria, calibrazione | BPM fermo al cambio di rate; limiti diversi per l'offset visivo | Test di regressione | BPM al rate scelto, ±300 ms ovunque (0f7af28) |
| 38 | Hook | I comandi shell aggiravano la protezione dei file | Test degli hook | Controllo dei comandi e pre-commit git (61e307c, 6a1c63d) |
| 39 | Audio | Con «Mantieni l'intonazione» suono metallico; ritardo compensato solo per tre quarti | Accordo e colpi secchi registrati dal motore a 5 rate | FFT 2048 × 16 e latenza di una finestra intera (bbb2fdb) |
| 40 | Modalità | Tamburo tagliato dal Director | Gate e catture | Rimosso (c82dc51) |
| 41 | Home, libreria | Finestra verticale: metà schermo vuota e figura riflessa capovolta | Catture 720×1280 | Menu centrato sotto la figura, colonne impilate |
| 42 | Sonde | `etterna_probe` e `import_resume` instabili | 3 e 4 esecuzioni consecutive, 0 errori | Attese su eventi invece che a tempo |
| 43 | Menu | Pannelli, interruttori e pausa ancora in ciano; titolo e BPM troncati nell'anteprima | Catture 1280×720 | Palette unica dei menu, titolo a riga intera (a0b8aaf) |
| 44 | Pratica | Cambiare A, B o rate con un tasto tenuto dava MISS a tutte le note precedenti; durante il conto alla rovescia il numero restava sullo schermo | Smoke: 18 giudizi fantasma prima, 0 dopo | Rilascio verso le regole vecchie, conto e menu chiusi |
| 45 | Audio | Sotto 1,0× l'intonazione conservata aveva ancora artefatti (−10 dB a 0,75×) | Registrazioni dal motore, test_clock_smoother | Finestra 4096 sotto 1,0× (−43 dB) |
| 46 | GDD | H-03 diceva che i tentativi falliti vengono salvati | Lettura del codice | Voce corretta |
| 47 | Touch | Le zone seguivano le colonne al centro: fuori dal campo i tocchi andavano persi | Richiesta del Director; test_touch, smoke con tocchi negli angoli | Schermo intero in quattro zone, editor dei confini, luce sulla zona premuta |
| 48 | Home | La home seguiva una sola illustrazione | Richiesta del Director; test_home_composition (26 finestre), smoke su 7 formati per 2 temi | Due temi, Lacrima d'Ametista ed Eclissi Cremisi, con composizione adattata a ogni formato |
| 49 | Home | Lettore verticale con titolo tagliato; pannello di accesso minuscolo e blu; tendine con icone minuscole | Schermate a 720×1280, 768×1024, 900×1000 | Lettore su due righe sui telefoni, pannello e tendine nelle tinte e nella scala del tema |
| 50 | Home | Ruotando durante l'apertura il pannello finiva fuori posto; «Animazioni» si perdeva al riavvio; nickname tagliato a 12 caratteri | home_probe | Corretti |
| 51 | Home | Giunture visibili nelle zone ricostruite delle tavole | Confronto a 1920×1080 e 2400×1080 | Fuse con il disegno attorno |
| 52 | Temi | Solo la home seguiva il tema | Richiesta del Director; test_temi (contrasto), test_attivazione, portrait_probe | Libreria, impostazioni, importazione, calibrazione, risultati, pausa e pratica nelle tinte del tema |
| 53 | Verticale | Testi piccoli nei menu e pannello della calibrazione fuori dallo schermo | portrait_probe su 3 finestre per 2 temi | Larghezza logica ridotta, colonne impilate, pannello della calibrazione sopra i recettori |
| 54 | Home | Sagome visibili attorno ai comandi, ombra del lettore tagliata a rettangolo, barra sopra il pallino | Foto ingrandite; controllo nello smoke | Tavole pulite del Director raddoppiate a 2626 × 1472, aloni larghi e tenui, pallino sopra la barra |
| 55 | Giudizi | Richiesta del Director | test_colori_dei_giudizi | MAX bianco, 300 giallo in partita e nei risultati |
| 56 | Libreria | Un set usava una sola copertina per tutte le difficoltà | _phase_covers: sfondi diversi, file mancante | Ogni difficoltà mostra il proprio sfondo, con dissolvenza |
| 57 | Nitidezza | Copertine da 512 px ingrandite, icone rasterizzate a 1×, bordi a scaletta | Foto a 1920 × 1080; golden invariato | Copertine alla grandezza reale (fino a 1600 px), icone vettoriali, MSAA 2D (4× PC, 2× mobile), mipmap |
| 58 | Libreria | Scorrendo, un brano tornava allo sfondo della prima difficoltà | _phase_covers: scorrimento e scelta di un altro brano | Ogni brano tiene lo sfondo dell'ultima difficoltà scelta |
| 59 | Impostazioni | Volumi solo a passi di 5 | home_probe: 100 passi da 0 a 100 % | Passi di 1 %; tenendo premuto − o + il valore corre |
| 60 | Home | Poco movimento | home_probe: fermo da spento, area di tocco invariata | Tavola animata, profondità con mouse o inclinazione, luci sui bassi, particelle su più piani, entrata dei comandi. Si spegne con «Animazioni» |
| 61 | Home cremisi | La tavola unica limitava i movimenti | home_probe: livelli caricati e battito di ciglia; test: file presenti | Sei livelli forniti dal Director; testa, mani, capelli, catena, cristallo, fiore e palpebre si muovono separati |
| 62 | Home | Tema viola non più voluto | Richiesta del Director; gate e sonde | Resta solo Eclissi Cremisi; via scelta del tema, impostazione e shader della tavola unica. La pillola accende e spegne le animazioni |

## Rinviati al Director

Le voci precedenti sono chiuse dalle decisioni del 2026-12-22 (righe 35–40). La mascotte della home è un prototipo che il Director sostituirà. Restano:

- Audio del brano Tamburo in `songs/ritmo_tamburo_160/` e immagini di riferimento `tamburo_*`: sono file protetti, per cancellarli serve lo sblocco del Director.
- `worktrees/release` ha una modifica non committata di circa 6000 righe a `run_tests.ps1`.

## Sonde smoke fuori dal gate

Eseguite su profili isolati con i nomi di cartella richiesti dalle sonde.

- Passano: `corrections_probe`, `navigation_probe`, `skin_return_probe`, `difficulty_probe`, `astra_probe`, `qa_flusso_skin`.
- `etterna_probe` e `import_resume` erano instabili per le attese a tempo fisso; dal passo 42 aspettano gli eventi e passano.

## Verifiche

- Gate completo dopo il passo 7: 416 test unitari, smoke e golden senza problemi.
- Gate senza golden dopo il passo 8: 416 test unitari, smoke senza problemi.
