# Prompt per Gemini Deep Research — Ritmo4K 0.5: fedeltà delle skin 4K (LN, barra vita, combo)

> Copia tutto il testo sotto la riga e incollalo in Gemini con Deep Research attivo.
> **Allega la tua skin `.osk`** (o il suo `skin.ini` + le immagini mania-*, scorebar-*, score-*/combo-*),
> così l'analisi parte da un caso reale.

---

## Ruolo e obiettivo

Agisci come esperto del **sistema di skin osu!mania (stable e lazer)** e di rendering 2D in Godot 4.8.
Devo rendere il gioco **Ritmo4K** (Godot 4.8 + GDScript, modalità 4K compatibile osu!mania) capace di
riprodurre fedelmente una skin `.osk` importata. Produci un **rapporto tecnico con specifiche precise e
piano d'implementazione**, citando il sorgente di **ppy/osu** (`osu.Game.Rulesets.Mania/Skinning/Legacy/*`,
`osu.Game/Skinning/Legacy*`, `LegacyManiaSkinConfiguration`, `LegacySkin`), la **osu-wiki (Skinning, skin.ini)**
e, dove utile, il comportamento di osu! stable. Riscrivi le regole in parole tue (niente codice copiato).
Rispondi in **italiano**. Se ho allegato una skin, usala come caso di studio: elenca quali file e chiavi usa
e come dovrebbero apparire.

## Stato attuale (versione 0.4)

- Import `.osk` → estrazione, parsing `skin.ini` (`[General]`, `[Colours]`, `[Fonts]`, `[Mania] Keys: 4`),
  atlas da 2048 px con mipmap e cache; per ogni frame salviamo regione, dimensione originale, offset del
  ritaglio trasparente e flag "vuoto". Le note lunghe (corpo) non vengono ritagliate.
- `ManiaLayout` calcola colonne, HitPosition, ScorePosition, ComboPosition, stage, luci; `ManiaPlayfield`
  disegna con `draw_texture_rect_region` in passate: corpi LN → teste/tap → effetti.
- **LN**: il corpo va dal centro della testa al centro della coda (NoteBodyStyle 0/1/2 gestiti); la coda
  `noteT` è disegnata se esiste e non è vuota; tinta diversa per in arrivo / tenuta / mancata.
  Non gestiti: `NoteFlipWhenUpsideDown` sulla coda, corpi "Percy" molto alti fuori atlas.
- **Recettori** (`KeyImage#`, `KeyImage#D`) disegnati nel rettangolo della colonna.
- **Combo**: se la skin ha le cifre `ComboPrefix`/`ScorePrefix` (tutte e 10) le usiamo, altrimenti font
  nostro; in entrambi i casi applichiamo la NOSTRA animazione (pop di scala al colpo, rottura animata).
- **Barra della vita**: la skin **non** viene usata (nessun `scorebar-bg` / `scorebar-colour` / `scorebar-marker`
  / `scorebar-ki*`); c'è solo l'HP interno, senza grafica dalla skin.

## Problemi riportati dall'utente (con la sua skin)

1. **Barra della vita non caricata** dalla skin.
2. **Combo non fedele**: forma/posizione/animazione diversa; nella skin originale è più statica.
3. **LN non rifinite**: con recettori e note di forme diverse (frecce, rombi, cerchi, forme custom) l'unione
   testa–corpo–coda non torna; **la fine della LN è un rettangolo piatto** invece di seguire l'immagine della
   coda della skin.

## Richieste di ricerca

### 1. Note lunghe: geometria esatta testa / corpo / coda
- Come stable e lazer posizionano e scalano **testa, corpo e coda** (ancore, origine, larghezza = colonna?
  altezza da rapporto d'aspetto o da `WidthForNoteHeightScale`?), dove **inizia e finisce il corpo** rispetto
  a testa e coda, **ordine di disegno**, comportamento con coda assente, vuota o 1×1, con `NoteImage#T`
  diversa dalla testa, e **ribaltamento della coda** (`NoteFlipWhenUpsideDown`, versioni < 2.5, downscroll vs
  upscroll). Come si comporta il corpo **mentre la nota è tenuta** (si accorcia dalla quota? la testa resta
  sulla quota?), dopo rilascio anticipato, dopo miss.
- Perché la **fine della LN** in skin reali appare arrotondata/sagomata: è la coda disegnata sopra la fine del
  corpo, è il corpo tagliato a metà coda, o è la parte trasparente del corpo (stile "Percy")? Regole precise
  per riprodurlo.
- Forme non rettangolari (frecce, rombi, cerchi, note "bar" sottili): come restano allineati i bordi del
  corpo con la sagoma di testa e coda; ruolo dei margini trasparenti nelle immagini; `NoteBodyStyle`.
- Elementi correlati: `LightingN/L`, `mania-stage-light`, `ColourHold`, `ColourLight#`, `KeysUnderNotes`,
  `JudgementLine`, `LightPosition`, `ColumnLineWidth`.

### 2. Recettori (KeyImage) di forme varie
- Scala e ancoraggio di `KeyImage#` / `KeyImage#D` (larghezza colonna, altezza in base al rapporto, posizione
  verticale rispetto a HitPosition e al fondo), differenze stable/lazer, `UpsideDown`, `KeyFlipWhenUpsideDown*`.
- Come gestire immagini più larghe/strette della colonna, frecce ruotate per colonna.

### 3. Barra della vita (HP) dalla skin in 4K
- Quali elementi usa la mania per l'HP (`scorebar-bg`, `scorebar-colour` animato `-0..n`, `scorebar-marker`,
  `scorebar-ki`, `scorebar-kidanger`, `scorebar-kidanger2`), dove e come vengono posizionati **in mania**
  (accanto allo stage, ruotati di 90°? posizione legata a `ColumnStart`/larghezza stage? `[Mania]
  HealthBar*`?), scala, ritaglio progressivo del riempimento, colori, versione della skin.
- Fallback quando mancano, e una barra integrata originale per la skin di default.

### 4. Combo e punteggio fedeli
- Font della combo in mania: quale prefisso si usa (`ComboPrefix`? `ScorePrefix`? `[Mania]` override?),
  `ComboOverlap`/`ScoreOverlap`, posizione (`ComboPosition`, centro stage), scala, colore (`ColourCombo`?)
  e soprattutto **animazione**: in stable/lazer mania la combo legacy si anima al colpo? (bounce, scala, durata)
  Cosa succede alla rottura. Elenca i valori esatti e se dipendono dalla versione della skin.
- Giudizi (`Hit0..Hit300g`): animazione legacy (scala, durata, frame multipli), posizione `ScorePosition`.
- Proposta: modalità "fedele alla skin" (nessuna nostra animazione) vs "Ritmo4K" per la skin integrata.

### 5. Test di fedeltà
- Come costruire un confronto **pixel per pixel** con la resa del client di riferimento usando screenshot
  forniti dall'utente: casi da coprire (LN corta/lunga, tenuta, rilascio, upscroll, forme varie), metriche e
  tolleranze. Come generare skin sintetiche di prova per ogni regola.

## Formato del rapporto

1. Sintesi (massimo 8 punti, le 3 correzioni più importanti).
2. Una sezione per ciascuna richiesta: regole esatte (con valori numerici), fonte, cosa cambiare nel nostro
   codice descritto sopra, test.
3. Tabella delle chiavi `skin.ini` e degli elementi grafici coinvolti, con default ed effetto.
4. Piano in 2–3 passi ordinati per impatto (pensato per 1–2 agenti di programmazione).
5. Bibliografia con link (file e righe di ppy/osu quando possibile).

## Vincoli

- Godot 4.8, GDScript tipizzato; nessun nome o asset di altri giochi nell'interfaccia; le skin le importa
  l'utente. Target Android e PC.
