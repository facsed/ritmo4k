# Prompt per Gemini Deep Research — Ritmo4K 0.6: rifiniture di skin, UI e gameplay

> Copia tutto il testo sotto la riga e incollalo in Gemini con Deep Research attivo.
> Se puoi, allega una delle skin che mostrano i "quadrati illuminati" (es. la tua `.osk`).

---

## Ruolo e obiettivo

Agisci come ingegnere senior di giochi ritmici (Godot 4.8 + GDScript, skin osu!mania, UX mobile/PC).
Il gioco **Ritmo4K** (4K e Tamburo, compatibile `.osu/.osz/.osk` e `.sm/.ssc`, target Android e PC) ha sei
problemi segnalati dall'utente. Per ciascuno produci: **causa più probabile** (verificando le ipotesi che ti do),
**regole o comportamento di riferimento** con fonti (sorgente ppy/osu, osu-wiki, documentazione Godot 4.8,
issue GitHub), **correzione concreta** in Godot 4.8 e **test** di regressione. Rispondi in **italiano**, in modo
sintetico: la correzione verrà fatta da 1–2 agenti di programmazione.

## Stato del codice (versione 0.5)

- Skin: import `.osk` → `skin.ini` + elementi in atlas. Ogni elemento ha una lista di nomi candidati, per
  esempio `lighting_n` = [`LightingN` dal `[Mania]`, poi `lightingN`]. Se nessun file viene trovato,
  l'elemento è `null`; il playfield 4K disegna LightingN solo se l'elemento esiste (additivo,
  80 ms in, 120 ms out). Esiste anche una grafica procedurale integrata (bagliori e scintille) per la skin di default.
- Valori come `LightingN: _blank` puntano a file che spesso **non esistono** nella skin (convenzione per "nessuna immagine").
- Hub, song select con lista di carte, schermata Importa (unica che riceve `get_window().files_dropped`).
- Colori dei giudizi in `Palette.judgement_color`: il giudizio massimo (che mostriamo come "MAX")
  è oro, il secondo è azzurro.
- Gameplay: nessun pulsante per saltare l'intro.
- Wizard offset in 3 fasi; nella fase 2 c'è la variante **"tocca a vista senza audio"** (musica muta,
  si tocca quando la nota arriva sulla linea, offset visivo calcolato per differenza con CalibrationStats).
- UI con tema procedurale, viewport 1280×720 `canvas_items`/`expand`, testi in Label/RichText dentro container.

## Problemi e richieste

### 1. "Quadrati illuminati" al colpo con alcune skin
Con la skin dell'utente (e altre), colpendo una nota compare un **quadrato luminoso** che ricorda le barre;
nel client di riferimento si illumina solo il contorno della freccia (il tasto premuto `KeyImage#D`).
Con skin che hanno animazioni di luce ben definite tutto è corretto.
- **Ipotesi da verificare:** quando `LightingN`/`LightingL` puntano a `_blank` (file assente) o mancano, da
  qualche parte ricadiamo su una luce di default (immagine `lightingN` predefinita, bagliore procedurale,
  oppure `mania-stage-light` / `StageLight` disegnato su tutta la colonna). Come si comporta il client di
  riferimento quando un nome immagine punta a un file inesistente: usa il default, o non disegna nulla?
  C'è differenza tra "chiave assente" e "chiave che punta a file mancante"? Vale anche per `StageHint`,
  `StageLight`, `Hit300g` impostati a `_blank`?
- Regole esatte di `mania-stage-light` (quando appare, durata, larghezza, `LightFramePerSecond`, `ColourLight#`).

### 2. Tag o titoli lunghi rompono la UI e lo schermo intero
Aggiungere a una mappa un tag tipo "-90OFFSET" (o titoli/tag molto lunghi) **spinge la UI** e rompe il fullscreen.
- Ipotesi: Label senza `clip_text`/`text_overrun_behavior`/`autowrap`, il cui `custom_minimum_size` fa crescere
  i container oltre il viewport (e con `expand` la finestra/viewport si allarga).
- Pattern Godot 4.8 robusti per testi variabili: `text_overrun_behavior = OVERRUN_TRIM_ELLIPSIS`, `clip_text`,
  `size_flags`, limiti di larghezza, scorrimento "marquee" per titoli lunghi; come testarlo (stringhe estreme,
  caratteri CJK, emoji) in tutte le schermate.

### 3. Trascinare `.osk`/`.osz` ovunque (es. nel song select)
L'utente vuole trascinare file mentre cerca chart, come nel client di riferimento, senza andare in Importa;
la schermata Importa deve diventare comoda per **importare molti file insieme**.
- Architettura: un gestore globale (autoload) di `files_dropped` con coda di import in background, notifiche
  non bloccanti (toast con avanzamento), selezione automatica della mappa appena importata, gestione della
  skin importata (proporre di attivarla). Su Android: equivalente (intent "apri con", condivisione, cartella
  Download) e cosa è fattibile senza plugin.
- Import di massa: coda, parallelismo sicuro, deduplica, riepilogo finale, ripresa dopo errore.

### 4. Colori dei giudizi invertiti
Secondo l'utente il giudizio massimo ("marvelous") dovrebbe essere **blu/azzurro-bianco** e il secondo
("perfect") **giallo/oro**, oggi è il contrario. Riporta le convenzioni cromatiche diffuse nei VSRG
(osu!mania default, Etterna/StepMania, Quaver) per tutti i giudizi, e proponi una palette originale coerente
con quella convenzione (leggibile anche per daltonici), da usare in HUD, barra errori, risultati e grafici.

### 5. Pulsante "Salta" durante la partita
- Regole del client di riferimento: quando appare (intro lunghe, pause lunghe/break), soglia minima, dove
  si salta (quanto prima della prima nota, lead-in), come interagisce con audio, offset, rate, pratica A-B, replay.
- UX mobile e PC: posizione (non sovrapposta a zone di tocco e classifica), tasto da tastiera, animazione.

### 6. Crash nel wizard: "tocca a vista senza audio"
Dopo poco che lo si usa, il gioco **crasha**. Proponi una strategia di diagnosi in Godot 4.8 (log, `--verbose`,
stack trace dello script, crash handler, riproduzione automatica con tocchi simulati) e le cause tipiche in
questo scenario: accesso ad array oltre i limiti con molti tocchi (più tocchi che note), divisione per zero o
NaN nella statistica con pochi campioni, stream audio muto/fermato mentre il SongClock continua, fine della
traccia di calibrazione durante la fase, segnali collegati due volte, nodi liberati mentre un timer/await è attivo.
Indica i test di robustezza da aggiungere (tocchi a raffica, nessun tocco, fase lasciata andare fino alla fine).

## Formato

1. Sintesi: per ognuno dei 6 punti, causa probabile e correzione in 2 righe.
2. Una sezione per punto: comportamento di riferimento (con fonti), correzione in Godot 4.8 (API per nome), test.
3. Ordine di lavoro consigliato (prima i bug: crash, quadrati, UI rotta, colori; poi drag & drop e Salta).

## Vincoli

Godot 4.8, GDScript con tipizzazione statica; nessun nome o asset di altri giochi nell'interfaccia;
Android come target principale, PC secondario; niente plugin nativi obbligatori.
