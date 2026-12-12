# Ritmo4K — prototipo

Gioco ritmico a 4 colonne fatto con Godot 4.8 e GDScript. Legge le mappe
`.osu` di osu!mania a 4 tasti. Questo prototipo copre le fasi 0–4 del piano:
parser, Conductor, renderer, input e giudizi.

## Come si avvia

- **Giocare:** doppio clic su `gioca.bat`
- **Aprire l'editor:** doppio clic su `apri_editor.bat` (poi F5 per avviare)

Su PC i tasti sono **D F J K**, **Esc** mette in pausa, **+ / −** cambiano la
velocità. Sul telefono si toccano le colonne (multitouch).

In alto a sinistra ci sono il quadrato che lampeggia su ogni beat, il tempo
in ms e gli FPS: servono per i test della Fase 2 e 3.

## Le tue mappe

Copia la cartella di una mappa mania 4K (il `.osu` più il suo file audio)
dentro la cartella mostrata in fondo al menu. Su PC è:

`%APPDATA%\Godot\app_userdata\Ritmo4K\maps\`

I file `.osz` sono degli zip: rinominali in `.zip` ed estraili lì. Le mappe
che non sono mania a 4 tasti vengono scartate, con il motivo stampato
nell'output.

## Struttura

| File | Cosa fa | Fase |
|---|---|---|
| `scripts/nota.gd`, `scripts/mappa.gd` | Il "contratto": Nota e Mappa | 1 |
| `scripts/parser_osu.gd` | Legge il `.osu`, `verifica()` controlla le regole | 1 |
| `scripts/conductor.gd` | L'orologio del gioco, sincronizzato con l'audio | 2 |
| `scripts/renderer.gd` | Disegna colonne e note: `y = linea − (tempo − ora) × velocità` | 3 |
| `scripts/judge.gd` | Decide 300 / 100 / 50 / MISS | 4 |
| `scripts/punteggio.gd` | Punteggio, combo, accuracy, scarto medio | 4–5 |
| `scripts/gioco.gd` | Collega tutto e legge tastiera e tocchi | 4 |
| `scripts/menu.gd` | Elenco mappe, velocità, offset | 7 (minimo) |
| `scripts/globale.gd` | Impostazioni salvate e caricamento audio | 6 (minimo) |

## Strumenti per i test

Dalla cartella del progetto, in PowerShell:

```powershell
$godot = "..\strumenti\godot\Godot_v4.8-stable_win64_console.exe"

# Test del parser (tabella "File di prova" della Fase 1)
& $godot --headless --path . --script res://tools/test_parser.gd

# Rigenerare la mappa di prova con l'audio sintetizzato
& $godot --headless --path . --script res://tools/genera_mappa_test.gd

# Partita automatica perfetta: deve dare 100% e combo = numero di note
& $godot --path . -- --mappa=res://maps/test/prova_120bpm_normale.osu --autoplay --esci
```

## Cosa manca (fasi successive)

- Fase 5: giudizio sulla coda delle note lunghe (ora conta solo la testa;
  se rilasci troppo presto la combo si rompe).
- Fase 6: schermata di calibrazione dell'offset, finestre di giudizio più strette.
- Fase 7: menu vero, lettura diretta degli `.osz`, grafica, APK firmato in release.

## APK per Android

Doppio clic su `esporta_apk.bat`: crea `build\ritmo4k-debug.apk` e, se c'è un
telefono collegato via USB con il debug USB attivo, lo installa da solo.
Altrimenti copia l'APK sul telefono e aprilo (Android chiederà di permettere
l'installazione da origini sconosciute). L'APK è firmato con una chiave di
**debug**: va bene per provare, non per pubblicare (Fase 7).

## Strumenti installati

Tutto in `..\strumenti` (accanto a questa cartella), senza permessi di amministratore:

- `godot\` Godot 4.8 in modalità "self-contained" (il file `._sc_` fa sì che
  impostazioni dell'editor e template Android stiano in `godot\editor_data\`)
- `jdk17\` Java 17 (Temurin), `android-sdk\` (platform-tools, build-tools 36.1, Android 36)
- `git\` Git portatile: da PowerShell `..\strumenti\git\cmd\git.exe status`
  (oppure apri `..\strumenti\git\git-bash.exe`)
- `debug.keystore` chiave di debug per firmare gli APK di prova

Prima di fare commit, mettete i vostri nomi nel repo:

```powershell
..\strumenti\git\cmd\git.exe config user.name "Il tuo nome"
..\strumenti\git\cmd\git.exe config user.email "tua@email"
```

## Versione 0.2 (eseguibile Windows)
- Avvio: doppio clic su `build\windows\Ritmo4K.exe` (tieni `Ritmo4K.pck` nella stessa cartella).
  L'exe è quello firmato di Godot, così Windows non lo blocca; il gioco vero è nel `.pck`.
- Ricostruire l'eseguibile: `powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1`.
- Test: `powershell -ExecutionPolicy Bypass -File scripts\run_tests.ps1`.
- Tasti: 4K D F J K; Tamburo D F J K (bordo, centro, centro, bordo). Esc = pausa / indietro.
- Mappe: importa file .osz dalla schermata Importa o trascinandoli sulla finestra.
- Prova dei controlli touch su PC: Impostazioni → Gioco → "usa il mouse come un dito".

## Versione 0.3
- Calibrazione nuova: Impostazioni → Offset → "Calibrazione guidata" (oppure dall'hub). Tre fasi sul gioco vero:
  1) tocca a tempo col click a occhi chiusi (offset audio), 2) allinea le note al click con lo slider
  (offset visivo), 3) verifica con 16 note e salva sul profilo (Altoparlanti, Cuffie, Bluetooth...).
- Offset su tre livelli: per dispositivo audio, visivo per frequenza dello schermo, per mappa.
  L'orologio di gioco non anticipa più di qualche millisecondo come nella 0.2.
- Skin .osk: import in background con barra, molto più fedeli (posizioni, animazioni, stili delle
  note lunghe, Tamburo completo). La seconda apertura arriva dalla cache.
- Grafica integrata con shader; Impostazioni → Gioco → Grafica: vsync, limite fps, prestazioni a schermo.
- Su Windows il profilo audio non distingue cuffie e altoparlanti se il dispositivo d'uscita è "Default":
  scegli il profilo a mano nella scheda Offset quando cambi uscita.

## Versione 0.4
- Note lunghe: con le skin a note rotonde il corpo non esce più dai lati della testa; la skin integrata ha un corpo a capsula.
- Combo e numeri con font nuovi (Rubik e Barlow Condensed, licenza OFL in assets/fonts/licenses).
- Anteprima del chart nel song select in autoplay: colpi, combo e giudizi.
- Wizard dell'offset riparato (i pulsanti ora rispondono).
- Chart StepMania/Etterna: Importa → trascina un pack .zip o una cartella con file .sm/.ssc
  (.rar/.7z: estraili prima). Le mine sono spente di default.
- Pratica: pannello verticale a destra, riducibile a linguetta.
- Classifica dei punteggi locali a sinistra durante la partita (confronto al tempo t con i tuoi replay).
- Hub: "Continua" è ora un player con l'ultima canzone giocata (play/pausa, precedente/successiva).

## Versione 0.5
- Skin 4K più fedeli: fine delle note lunghe con la coda della skin (anche a punta/sagomata), note e tasti di forme varie, corpi Percy.
- Barra della vita presa dalla skin (anche animata), ruotata accanto allo stage.
- Combo e giudizi con cifre, posizione e animazione della skin; le animazioni di Ritmo4K restano sulla skin integrata.
- Tasti premuti, luci e barline secondo le regole della skin.

## Versione 0.6
- Skin con immagini `_blank`: luci dello stage, lampi e giudizi soppressi davvero (niente più quadrati illuminati).
- Testi e tag lunghi non allargano più le schermate: titoli che scorrono, tag a pillola con "+N".
- Trascinamento di mappe, skin, pack e cartelle da qualsiasi schermata, coda in background con avviso
  ("Attiva skin", "Apri in selezione"); in partita i file aspettano la fine. Su Android selettore di sistema.
- Giudizi con una palette nuova e leggibile (MAX azzurro-bianco, 300 oro, 200 verde, 100 blu, 50 rosa, mancato rosso).
- Pulsante "Salta" su intro e pause lunghe (anche con Spazio).
- Calibrazione: la prova "tocca a vista" senza audio non si blocca più; gli errori finiscono in `logs/crash_trace.log`.

## Versione 0.7
- Musica dei menu riscritta: a fine partita, nei Risultati, si sente la canzone appena giocata
  (non più quella vecchia dell'hub); cambiando in fretta difficoltà la musica non resta più
  "incastrata" su un brano vecchio.
- Playlist dell'hub con tutta la libreria (anche i pack Etterna mai giocati): una voce per canzone,
  le giocate di recente in testa, a fine brano passa al successivo con una dissolvenza.
- Lista brani a gruppi richiudibili, chiusi all'apertura: un pack Etterna (es. "Grape Cola 2") è un
  solo gruppo con tutte le sue chart; i set osu con canzoni diverse (es. "Jumpstream 2A") sono
  riconosciuti come pack. Pulsante "Piatta" per la lista senza gruppi.
- Nuovi ordinamenti: Giocate di recente, Difficoltà (NPS), Autore, Titolo (più BPM e Durata).
- OD e HP modificabili nell'anteprima (tocca la riga "OD · HP"): valgono per la mappa scelta e
  tornano quelli della mappa al cambio. Nei punteggi compare il tag "OD 8,5" quando l'OD è stato
  cambiato (l'HP non ha tag); la classifica in partita confronta solo punteggi con lo stesso OD.
- Import dei pack più robusto: una cartella in più (es. "Grape Cola/Grape Cola 2/...") o "Songs/"
  nello zip non spezza più il pack; banner del pack conservato; file di sistema (__MACOSX) ignorati.
