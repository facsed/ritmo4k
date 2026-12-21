# Ripresa Wave 3 nella chat Ritmo4K — Direzione e FOUNDATION

Il checkout di direzione è già su design/wave-3, base 0aaccbf. La UI e le risorse sono sul disco, ancora senza commit. Non sostituire i file con quelli del branch foundation/wave-2. CLAUDE.md e la coordinazione Wave 2 hanno modifiche precedenti da conservare. Controllare anche i sette worktree separati prima di assegnare file.

Leggere [consuntivo](../WAVE_3.md), [Claude](Claude.md) e [Gemini](Gemini.md). I due documenti esterni sono copie integrali delle revisioni ricevute. Le ipotesi e le patch proposte richiedono riscontro sul progetto reale.

## Ordine di lavoro proposto

1. Riprodurre il rientro dalla card rispetto a Gioca con rate 1,25× e DT, distinguendo rate personalizzato ed effettivo. Verificare anche la selezione del brano richiesto. Aggiungere una prova di regressione prima del fix.
2. Confrontare posizione del cursore e transizione di colore dello spettro in pausa a 0, 50 e 100%. Controllare il seek in anteprima, il focus dopo una scansione e Guest. Valutare il riuso dello shader del menu e misurare le aree touch nella safe area effettiva.
3. Eliminare giunzioni e bande home in 4:3 e 21:9 preservando illustrazione, titolo e sprite originali. Confrontare bordo cover, barra Pack, tipografia e cornice anteprima. Confrontare anche stati equivalenti del filtro pack. Non cambiare il renderer delle skin per simulare le frecce di esempio.
4. Rifare catture, probe in due avvii e test su profilo isolato. Distinguere touch simulato da dispositivo fisico. Rendicontare nella chat di direzione.

## Materiali locali, percorsi dalla radice ritmo4k

- ../resonanceQA/w3-ui/assistenti/Gemini/ contiene tre coppie riferimento/render e formati tablet e wide. Gli altri due riferimenti sono in ../resonanceQA/w3-ui/ accanto alle catture finali. Le prime catture di impostazioni e importazione sono in ../resonanceQA/void-ui/.
- ../resonanceQA/w3-ui/test.log riporta 405 test superati e smoke senza problemi con -NoGolden. Il probe mirato è stato ripetuto dopo la correzione delle aree touch. Nessuna verifica su Android fisico in questa fase.
- ../resonanceQA/w3-ui/wave3-prima-revisioni.zip conserva i file UI, test, asset e documenti della Wave 3 prima delle ulteriori correzioni. Non è un clone completo. Non pubblicare dati utente o screenshot.
- Chat QA Libreria 01a29496-bbe2-74f2-9a69-1999c894d48a e QA Home 01a29496-cd24-7da0-b996-28067f26ca7f. Chat di origine 01a28ac1-70ff-7953-9953-89ca8cf5f038.
