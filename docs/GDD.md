# Ritmo4K · Game Design Document

**Stato del documento**: bozza, revisione 2026-12-21. Ogni voce descrive il **comportamento osservato nel codice** del branch `wave3/senza-tamburo`. Le voci segnate **approvato** sono decisioni del Director; le altre non sono ancora **design approvato**: il Director approva, corregge o taglia ogni ID.
Gli ID sono stabili: una voce tagliata resta nell'elenco con lo stato «tagliata». Le unità sono esplicite: i ms sono ms di mappa a rate 1,0, salvo l'indicazione «ms reali».

Riferimenti: [architettura](ARCHITECTURE.md), [contratti](CONTRATTI.md), [decisioni](DECISIONS.md).

## 1. Identità

| ID | Voce | Osservato |
|---|---|---|
| G-01 | Modalità | Solo 4K a colonne verticali (**approvato**) |
| G-02 | Piattaforme | PC Windows e Android, renderer Mobile, viewport base 1280×720 |
| G-03 | Lingua | Solo italiano. L'impostazione `language` esiste ma non viene usata |
| G-04 | Grafica e suoni | Effetti procedurali originali; illustrazioni Resonance e Void generate per il progetto |

## 2. Formati

| ID | Voce | Osservato |
|---|---|---|
| F-01 | .osu | Versione 14, le precedenti (+24 ms se v<5) e lazer v128. Solo Mania a 4 tasti; le altre modalità vengono rifiutate con un messaggio in italiano |
| F-02 | .osz | Zip con almeno un .osu, protezione zip-slip, suffisso « (2)» per le cartelle già esistenti. Un .osz che contiene solo modalità non supportate risulta comunque «importato» |
| F-03 | .sm / .ssc | Solo dance-single. Note: 1 = tap; 2 = hold; 4 = roll, trattato come hold; M = mina, letta ma non giocata. WARPS e FAKES vengono scartati, SCROLLS e SPEEDS diventano SV. Il .ssc prevale sul .sm. OD predefinito 7 |
| F-04 | Pack | .zip o cartella Pack/Brano/*.sm. .rar e .7z vengono rifiutati |
| F-05 | .osk | Skin osu! a 4 tasti, compilata in atlante con cache |

## 3. Giudizi e finestre

| ID | Voce | Osservato |
|---|---|---|
| J-01 | Giudizi 4K | MAX, 300, 200, 100, 50, MISS |
| J-02 | Finestre 4K, semilarghezza in ms | MAX: 16 in Classica, `DR(OD, 22.4, 19.4, 13.9)` in Moderna. 300: 64−3·OD. 200: 97−3·OD. 100: 127−3·OD. 50: 151−3·OD. MISS: 188−3·OD. Ogni valore è `floor(base × rate / difficoltà) + 0,5`, quindi in ms reali la finestra non cambia con il rate |
| J-03 | Limite tardivo 4K | Finestra 100 in Classica, 50 in Moderna. Un input più anticipato di MISS viene ignorato senza penalità |
| J-06 | Modifica OD/HP | Nel pannello della chart, passo 0,1 tra 0 e 10, valida solo per la sessione. OD e HP personalizzati hanno ciascuno il proprio badge (**approvato**) |

`DR(d, min, mid, max)` interpola in modo lineare a tratti con d = 0, 5 e 10.

## 4. Note lunghe (4K)

| ID | Voce | Osservato |
|---|---|---|
| L-01 | Note-lock | L'input va alla nota pendente più vecchia della colonna, finché non inizia la successiva |
| L-02 | Moderna | Testa e coda hanno giudizi separati; la coda usa finestre × 1,5. Un rilascio anticipato rompe la combo e limita la coda a 50. Il re-grab è consentito fino a `fine + 50 × 1,5`. Tenere oltre quel limite dà MISS |
| L-03 | Classica | Giudizio unico combinato da testa H e somma H+T (soglie MAX 1,2/2,4; 300 1,1/2,2; 200 1/2; 100 1/2). Mai migliore del giudizio della testa. Tenere oltre `fine + 100` conta come rilascio |
| L-04 | Recupero HP in tenuta | Ogni LN tenuta recupera l'equivalente di un MAX al secondo. Non esiste in lazer |
| L-05 | Taglio visivo della coda | `ln_visual_cut_ms` da 0 a 300 ms. Modifica solo il disegno |
| L-06 | Pausa durante una LN | La nota viene rilasciata quando si mette in pausa, non alla ripresa (**approvato**) |

## 5. Tamburo (tagliato)

Modalità rimossa per decisione del Director del 2026-12-22 (**approvato**). Restano come ID tagliati: J-04, J-05, da T-01 a T-06, S-04, S-06, H-02, C-02 e C-05. I vecchi record sul dispositivo non vengono cancellati, ma non compaiono più.

## 6. Punteggio, accuratezza, voto

| ID | Voce | Osservato |
|---|---|---|
| S-01 | Modalità | Classica (ScoreV1) o Moderna (lazer, predefinita) |
| S-02 | 4K Moderna | `150000 × progresso_combo + 850000 × acc^(2+2·acc) × progresso_acc`, × moltiplicatore delle mod. Pesi di accuratezza 305/300/200/100/50 |
| S-03 | 4K Classica | Massimo 1.000.000 con tabella HitValue/Bonus. Pesi di accuratezza 300/300/200/100/50 |
| S-05 | Voto 4K | SS = 100%, S > 95%, A > 90%, B > 80%, C > 70%, altrimenti D. In Moderna è SS anche con soli MAX e 300 |
| S-07 | Variante argento | SS o S con Nascosto, Comparsa o Torcia |

## 7. Salute e fallimento

| ID | Voce | Osservato |
|---|---|---|
| H-01 | 4K | Parte da 1, nessun drenaggio passivo, fallimento a 0. MISS `−(DR+1)·0,0075`, dimezzato per le parti di LN in Moderna |
| H-03 | Dopo un fallimento | Pausa con Riprova ed Esci. Il tentativo fallito **non** viene salvato: solo le partite concluse entrano nello storico |

## 8. Mod

| ID | Mod | Effetto | Moltiplicatore |
|---|---|---|---|
| M-FA | Facile | Finestre × 1,4 | 0,5 |
| M-IM | Immortale | Non si fallisce | 0,5 in Classica, 1,0 in Moderna |
| M-LE | Lento | Rate 0,75 | 0,5 |
| M-GR | Grave | 0,75 con tono abbassato | 0,5 |
| M-DU | Duro | Finestre × 5/7 | 1,0 |
| M-MI | Morte improvvisa | Fallimento al primo MISS | 1,0 |
| M-PE | Perfezione | Solo giudizi massimi | 1,0 |
| M-VE | Veloce | Rate 1,5 | 1,0 |
| M-AC | Acuto | 1,5 con tono alzato | 1,0 |
| M-NA | Nascosto | Le note scompaiono vicino alla linea | 1,0 |
| M-CO | Comparsa | Copertura dall'alto, dal 20% al 70% a 500 di combo | 1,0 |
| M-TO | Torcia | Area visibile limitata | 1,0 |
| M-SP | Specchio | Colonne invertite | 1,0 |
| M-CA | Caso | Colonne mescolate con seed | 1,0 |
| M-SL | Senza lunghe | Le LN diventano note singole | 1,0 |
| M-IN | Inverso | Le pause diventano LN | 1,0 |
| M-VC | Velocità costante | Ignora lo SV | 1,0 |
| M-AU | Automatico | Gioco automatico, punteggio non salvato | 1,0 |

Rate personalizzato: passo 0,05, combinato con le mod di velocità e limitato tra 0,5 e 2,0.

## 9. Velocità e controlli

| ID | Voce | Osservato |
|---|---|---|
| C-01 | Velocità 4K | Scala da 1 a 40, predefinita 20. Tempo sullo schermo `13720 × (HitPosition/480) / velocità` in ms reali, indipendente dal rate |
| C-03 | Tasti | D F J K, rimappabili; Esc mette in pausa; la ripresa ha un conto alla rovescia di 2 s |
| C-04 | Touch 4K | Lo schermo intero è diviso in quattro zone, una per colonna, indipendenti dalla skin (predefinito 25% ciascuna). Si modificano i tre confini, liberi o a specchio (minimo 10% per zona), la parte alta libera (0–60%) e la visibilità in partita. Campo orizzontale o verticale |
| C-06 | Salta intro | Disponibile se la prima nota dista almeno 4000·rate ms; porta a `prima − 2200·rate` |
| C-07 | Upscroll | Solo se la skin lo prevede (UpsideDown), senza impostazione dell'utente |
| C-08 | Schermo intero | Solo PC. F11 o interruttore in Impostazioni → Gioco; predefinito in finestra, scelta ricordata. Se F11 è il tasto di una colonna vale la colonna (**approvato**) |
| C-09 | Importazione su Android | Selettore di file del sistema, più file insieme, senza permessi di archiviazione (**approvato**) |
| C-10 | Orientamento dei menu | Solo telefono e tablet. Vale per tutto ciò che non è la partita; predefinito orizzontale, modificabile in verticale (**approvato**) |
| C-11 | Contatore delle prestazioni | Spento, solo FPS o dettagli, nei menu e in partita, su PC e mobile (**approvato**); predefinito spento |
| C-12 | Frequenza su Android | Sempre la più alta dello schermo alla risoluzione in uso; vsync e limite FPS si scelgono solo su PC |
| C-13 | Istante dei tocchi | Su Android vale l'ora registrata dal sistema, non quella di consegna. La pressione lunga di Android non è un colpo |

## 10. Calibrazione e audio

| ID | Voce | Osservato |
|---|---|---|
| A-01 | Profili | Altoparlanti, cuffie con filo, Bluetooth, personalizzato. Su PC scelto dal nome del dispositivo, su Android dall'utente |
| A-02 | Calibrazione | Metronomo a 120 BPM: ascolto cieco su 24 battute, allineamento visivo ±300 ms, verifica su 16 note. Valida con almeno 12 colpi utili, σ ≤ 18 ms e IC 95% ≤ 10 ms |
| A-03 | Offset | Audio ±300 ms, visivo ±300 ms ovunque salvato per frequenza dello schermo, mp3 ±100 ms. Offset per mappa dalla pausa o da «Applica lo scarto medio» |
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

1. **L-02 e L-03**: tenere una LN oltre la coda in Moderna deve continuare a dare MISS, o contare come rilascio come in Classica?
2. **L-04**: il recupero di HP durante la tenuta resta?
3. **H-03**: oggi i tentativi falliti non vengono salvati. Va bene così, o servono nello storico?
4. **B-04 e S-01**: classifiche separate per Classica e Moderna?
5. **C-07**: serve un upscroll indipendente dalla skin?
6. Rilascio, milestone e target di dispositivo per Android.

## 13. Cut List (candidati, nessuno approvato)

| ID | Elemento | Motivo |
|---|---|---|
| X-01 | Mine StepMania | Lette ma non giocate né disegnate |
| X-02 | Impostazione Buffer audio | Non applicata (A-04) |
| X-03 | `language` | Non usata |
| X-04 | `app/placeholder_screen.gd` | Nessun riferimento |
| X-05 | `sm_offset_compensation_ms`, `pack_offsets_ms`, `build_options.high_fidelity` | Nessuna interfaccia |
