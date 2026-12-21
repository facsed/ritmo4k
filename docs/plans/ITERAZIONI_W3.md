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

## Rinviati al Director

- Badge e classifiche con HP personalizzato: oggi `custom_od` segnala solo l'OD. Serve una scelta sul formato salvato e sull'ambito «stesse mod».
- Moltiplicatore Tamburo con limiti diversi in pausa (3,0) e nelle impostazioni (2,0). Limiti dell'offset visivo diversi tra calibrazione (±150) e impostazioni (±300).
- L'illustrazione della home ritrae un personaggio con tratti molto simili a una figura di un anime esistente: capelli verdi lunghi, occhi dorati, abito gotico. AGENTS.md chiede di evitare asset riconducibili ad altre opere. Va confermata o sostituita.

## Sonde smoke fuori dal gate

Eseguite su profili isolati con i nomi di cartella richiesti dalle sonde.

- Passano: `corrections_probe`, `navigation_probe`, `skin_return_probe`, `difficulty_probe`, `astra_probe`, `qa_flusso_skin`.
- `etterna_probe` è instabile: il controllo «Vicino precaricato senza sostituire il centro» dipende da attese reali di 0,2 s. Fallisce a caso sia su questo branch sia sulla base `8da6427`.
- `import_resume` fallisce sempre, anche sulla base `8da6427`: «Ripresa skin e scansione» e «Miniatura su disco». Importazione e scansione finiscono tra due frame e la sonda non le osserva. Senza quel passaggio la scena attiva non diventa l'import e le miniature non vengono generate. È un problema di tempi della sonda, non osservato in gioco.

## Verifiche

- Gate completo dopo il passo 7: 416 test unitari, smoke e golden senza problemi.
- Gate senza golden dopo il passo 8: 416 test unitari, smoke senza problemi.
