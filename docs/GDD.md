# Ritmo4K · Game Design Document

**Stato del documento**: bozza, revisione 2026-12-21. Ogni voce descrive il **comportamento osservato nel codice** del branch `wave3/iterazioni`. Nessuna voce è ancora **design approvato**: il Director approva, corregge o taglia ogni ID.
Gli ID sono stabili: una voce tagliata resta nell'elenco con lo stato «tagliata». Le unità sono esplicite: i ms sono ms di mappa a rate 1,0, salvo l'indicazione «ms reali».

Riferimenti: [architettura](ARCHITECTURE.md), [contratti](CONTRATTI.md), [decisioni](DECISIONS.md).

## 1. Identità

| ID | Voce | Osservato |
|---|---|---|
| G-01 | Modalità | 4K a colonne verticali e Tamburo a corsia orizzontale (centro e bordo) |
| G-02 | Piattaforme | PC Windows e Android, renderer Mobile, viewport base 1280×720 |
| G-03 | Lingua | Solo italiano. L'impostazione `language` esiste ma non viene usata |
| G-04 | Grafica e suoni | Effetti procedurali originali; illustrazioni Resonance e Void generate per il progetto |

## 2. Formati

| ID | Voce | Osservato |
|---|---|---|
| F-01 | .osu | Versione 14, le precedenti (+24 ms se v<5) e lazer v128. Solo Mania a 4 tasti o Taiko; le altre modalità vengono rifiutate con un messaggio in italiano |
| F-02 | .osz | Zip con almeno un .osu, protezione zip-slip, suffisso « (2)» per le cartelle già esistenti. Un .osz che contiene solo modalità non supportate risulta comunque «importato» |
| F-03 | .sm / .ssc | Solo dance-single. Note: 1 = tap; 2 = hold; 4 = roll, trattato come hold; M = mina, letta ma non giocata. WARPS e FAKES vengono scartati, SCROLLS e SPEEDS diventano SV. Il .ssc prevale sul .sm. OD predefinito 7 |
| F-04 | Pack | .zip o cartella Pack/Brano/*.sm. .rar e .7z vengono rifiutati |
| F-05 | .osk | Skin osu! a 4 tasti e Tamburo, compilata in atlante con cache |

## 3. Giudizi e finestre

| ID | Voce | Osservato |
|---|---|---|
| J-01 | Giudizi 4K | MAX, 300, 200, 100, 50, MISS |
| J-02 | Finestre 4K, semilarghezza in ms | MAX: 16 in Classica, `DR(OD, 22.4, 19.4, 13.9)` in Moderna. 300: 64−3·OD. 200: 97−3·OD. 100: 127−3·OD. 50: 151−3·OD. MISS: 188−3·OD. Ogni valore è `floor(base × rate / difficoltà) + 0,5`, quindi in ms reali la finestra non cambia con il rate |
| J-03 | Limite tardivo 4K | Finestra 100 in Classica, 50 in Moderna. Un input più anticipato di MISS viene ignorato senza penalità |
| J-04 | Giudizi Tamburo | OTTIMO, BUONO, MANCATO |
| J-05 | Finestre Tamburo in ms | OTTIMO `floor(DR(OD,50,35,20))−0,5`; BUONO `floor(DR(OD,120,80,50))−0,5`; MISS `floor(DR(OD,135,95,70))∓0,5`. **Non scalate per il rate** |
| J-06 | Modifica OD/HP | Nel pannello della chart, passo 0,1 tra 0 e 10, valida solo per la sessione |

`DR(d, min, mid, max)` interpola in modo lineare a tratti con d = 0, 5 e 10.

## 4. Note lunghe (4K)

| ID | Voce | Osservato |
|---|---|---|
| L-01 | Note-lock | L'input va alla nota pendente più vecchia della colonna, finché non inizia la successiva |
| L-02 | Moderna | Testa e coda hanno giudizi separati; la coda usa finestre × 1,5. Un rilascio anticipato rompe la combo e limita la coda a 50. Il re-grab è consentito fino a `fine + 50 × 1,5`. Tenere oltre quel limite dà MISS |
| L-03 | Classica | Giudizio unico combinato da testa H e somma H+T (soglie MAX 1,2/2,4; 300 1,1/2,2; 200 1/2; 100 1/2). Mai migliore del giudizio della testa. Tenere oltre `fine + 100` conta come rilascio |
| L-04 | Recupero HP in tenuta | Ogni LN tenuta recupera l'equivalente di un MAX al secondo. Non esiste in lazer |
| L-05 | Taglio visivo della coda | `ln_visual_cut_ms` da 0 a 300 ms. Modifica solo il disegno |

## 5. Tamburo

| ID | Voce | Osservato |
|---|---|---|
| T-01 | Corsie | Bordo sinistro, centro sinistro, centro destro, bordo destro |
| T-02 | Nota grande | Secondo colpo dello stesso colore sull'altra corsia entro 30 ms |
| T-03 | Centro e bordo insieme | Entro 3 ms il colpo vale MISS |
| T-04 | Rullo | Tick ogni 1/4 di battuta (1/3 se tick rate = 3); ±mezzo intervallo per colpirlo. Nessun giudizio sul rullo nel suo insieme |
| T-05 | Girandola | Colpi richiesti `max(1, durata_s × DR(OD,3,5,7.5) × 1,65)`, con colori alternati e pausa di 30 ms dopo un colore ripetuto |
| T-06 | Suoni delle note grandi | `don_big` e `kat_big` vengono sintetizzati ma non riprodotti |

## 6. Punteggio, accuratezza, voto

| ID | Voce | Osservato |
|---|---|---|
| S-01 | Modalità | Classica (ScoreV1) o Moderna (lazer, predefinita) |
| S-02 | 4K Moderna | `150000 × progresso_combo + 850000 × acc^(2+2·acc) × progresso_acc`, × moltiplicatore delle mod. Pesi di accuratezza 305/300/200/100/50 |
| S-03 | 4K Classica | Massimo 1.000.000 con tabella HitValue/Bonus. Pesi di accuratezza 300/300/200/100/50 |
| S-04 | Tamburo | Accuratezza `(OTTIMO + 0,5·BUONO)/N`. Moderna: `250000 combo + 750000 acc^3,6 + bonus`. Classica senza tetto |
| S-05 | Voto 4K | SS = 100%, S > 95%, A > 90%, B > 80%, C > 70%, altrimenti D. In Moderna è SS anche con soli MAX e 300 |
| S-06 | Voto Tamburo | Come il 4K, ma con soglie minime di OTTIMO (S 90%, A 80%, B 70%, C 60%) |
| S-07 | Variante argento | SS o S con Nascosto, Comparsa o Torcia |

## 7. Salute e fallimento

| ID | Voce | Osservato |
|---|---|---|
| H-01 | 4K | Parte da 1, nessun drenaggio passivo, fallimento a 0. MISS `−(DR+1)·0,0075`, dimezzato per le parti di LN in Moderna |
| H-02 | Tamburo («Norma») | Parte da 0; si passa con almeno 0,5 alla fine. Durante il brano si fallisce solo per mod |
| H-03 | Dopo un fallimento | Pausa con Riprova ed Esci. Il tentativo fallito viene salvato e compare nelle classifiche, senza un voto F |

## 8. Mod

| ID | Mod | Effetto | Moltiplicatore 4K / Tamburo |
|---|---|---|---|
| M-FA | Facile | Finestre × 1,4 (Tamburo: OD × 0,5) | 0,5 / 0,5 |
| M-IM | Immortale | Non si fallisce | 0,5 in Classica, 1,0 in Moderna / 0,5 |
| M-LE | Lento | Rate 0,75 | 0,5 / 0,3 |
| M-GR | Grave | 0,75 con tono abbassato | 0,5 / 0,3 |
| M-DU | Duro | Finestre × 5/7 (Tamburo: OD × 1,4) | 1,0 / 1,06 |
| M-MI | Morte improvvisa | Fallimento al primo MISS | 1,0 / 1,0 |
| M-PE | Perfezione | Solo giudizi massimi | 1,0 / 1,0 |
| M-VE | Veloce | Rate 1,5 | 1,0 / 1,12 |
| M-AC | Acuto | 1,5 con tono alzato | 1,0 / 1,12 |
| M-NA | Nascosto | Le note scompaiono vicino alla linea | 1,0 / 1,06 |
| M-CO | Comparsa | Copertura dall'alto, dal 20% al 70% a 500 di combo (solo 4K) | 1,0 / – |
| M-TO | Torcia | Area visibile limitata | 1,0 / 1,12 |
| M-SP | Specchio | Colonne invertite (solo 4K) | 1,0 / – |
| M-CA | Caso | Colonne mescolate con seed (solo 4K) | 1,0 / – |
| M-SL | Senza lunghe | Le LN diventano note singole (solo 4K) | 1,0 / – |
| M-IN | Inverso | Le pause diventano LN (solo 4K) | 1,0 / – |
| M-VC | Velocità costante | Ignora lo SV | 1,0 / 1,0 |
| M-AU | Automatico | Gioco automatico, punteggio non salvato | 1,0 / 1,0 |

Rate personalizzato: passo 0,05, combinato con le mod di velocità e limitato tra 0,5 e 2,0.

## 9. Velocità e controlli

| ID | Voce | Osservato |
|---|---|---|
| C-01 | Velocità 4K | Scala da 1 a 40, predefinita 20. Tempo sullo schermo `13720 × (HitPosition/480) / velocità` in ms reali, indipendente dal rate |
| C-02 | Velocità Tamburo | Moltiplicatore da 0,5 a 2,0 nelle impostazioni, ma da 0,5 a 3,0 nella pausa |
| C-03 | Tasti | D F J K per 4K e Tamburo, rimappabili; Esc mette in pausa; la ripresa ha un conto alla rovescia di 2 s |
| C-04 | Touch 4K | Orizzontale o verticale; zone di tocco indipendenti dalla skin, regolabili in altezza (0,3–1,0), larghezza (0,5–1,6), margine e spostamento |
| C-05 | Touch Tamburo | Layout KDDK, DDKK, KKDD e Tamburo (cerchio interno e anello); opzione «bordo su tutto lo schermo» |
| C-06 | Salta intro | Disponibile se la prima nota dista almeno 4000·rate ms; porta a `prima − 2200·rate` |
| C-07 | Upscroll | Solo se la skin lo prevede (UpsideDown), senza impostazione dell'utente |

## 10. Calibrazione e audio

| ID | Voce | Osservato |
|---|---|---|
| A-01 | Profili | Altoparlanti, cuffie con filo, Bluetooth, personalizzato. Su PC scelto dal nome del dispositivo, su Android dall'utente |
| A-02 | Calibrazione | Metronomo a 120 BPM: ascolto cieco su 24 battute, allineamento visivo ±150 ms, verifica su 16 note. Valida con almeno 12 colpi utili, σ ≤ 18 ms e IC 95% ≤ 10 ms |
| A-03 | Offset | Audio ±300 ms, visivo ±300 ms (±150 nella calibrazione) salvato per frequenza dello schermo, mp3 ±100 ms. Offset per mappa dalla pausa o da «Applica lo scarto medio» |
| A-04 | Buffer audio | L'impostazione 5–100 ms viene salvata ma **non è applicata** |
| A-05 | Hitsound | Sintetizzati. I campioni delle mappe e i keysound non vengono usati |
| A-06 | Musica dei menu | Due lettori con dissolvenza incrociata; modalità Mix, Recenti, Libreria e Ripeti 1, non salvate |

## 11. Libreria, risultati, profilo

| ID | Voce | Osservato |
|---|---|---|
| B-01 | Libreria | Raggruppa per set; ricerca su tutte le parole con ripiego fuzzy; ordinamento per Titolo, BPM, Durata o NPS; filtro NPS; striscia dei pack. Nessun preferito |
| B-02 | Pratica | Ciclo A–B di almeno 500 ms, mai salvato |
| B-03 | Risultati | Voto, punteggio, accuratezza, barre dei giudizi, grafico degli scarti, UR e scarto medio, Riprova |
| B-04 | Classifica dal vivo | Fino a 5 rivali locali, aggiornata a 10 Hz. Ambito «tutti» o «stesse mod e rate». Mescola punteggi Classici e Moderni |
| B-05 | Guest | Nickname da 1 a 24 caratteri, avatar locale, orologio automatico o manuale. I tentativi anonimi non hanno data |

## 12. Domande aperte per il Director

Le risposte diventano design approvato con lo stesso ID.

1. **J-05**: le finestre del Tamburo devono restare costanti in ms reali come nel 4K (scalate per il rate), o restare come oggi?
2. **L-02 e L-03**: tenere una LN oltre la coda in Moderna deve continuare a dare MISS, o contare come rilascio come in Classica?
3. **L-04**: il recupero di HP durante la tenuta resta?
4. **H-03**: i tentativi falliti vanno salvati nelle classifiche? Con quale voto?
5. **B-04 e S-01**: classifiche separate per Classica e Moderna?
6. **C-02**: il limite del moltiplicatore Tamburo è 2,0 o 3,0?
7. **A-03**: il limite dell'offset visivo è 150 o 300 ms?
8. **C-07**: serve un upscroll indipendente dalla skin?
9. **T-06**: i suoni delle note grandi vanno usati?
10. Rilascio, milestone e target di dispositivo per Android.

## 13. Cut List (candidati, nessuno approvato)

| ID | Elemento | Motivo |
|---|---|---|
| X-01 | Mine StepMania | Lette ma non giocate né disegnate |
| X-02 | Impostazione Buffer audio | Non applicata (A-04) |
| X-03 | `language` | Non usata |
| X-04 | `app/placeholder_screen.gd` | Nessun riferimento |
| X-05 | `sm_offset_compensation_ms`, `pack_offsets_ms`, `build_options.high_fidelity` | Nessuna interfaccia |
