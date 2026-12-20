# FOUNDATION · piano di lavoro

**Ripresa** — branch foundation/setup. Prossimo intervento QA-01. Conservare ASTRA B come riferimento. Nessun cambio al gameplay previsto da questa fase.

| Area | Realizzato nel primo ciclo | Passaggio successivo e criterio di completamento |
|---|---|---|
| F1 Memoria | AGENTS e indice dei documenti | Aggiornare stato e decisioni insieme a ogni variazione di contratto |
| F2 Coordinamento | Tre audit, ownership separata, revisione incrociata e branch dedicato | Per attività concorrenti sui sorgenti usare worktree su volume capiente, una suite per checkout |
| F3 Playtest | Runner con profili, timeout, log e JSON. Clic Home via viewport | Coprire la selezione via gesture e allegare una cattura al fallimento |
| F4 Skin | Confronto di rapporti su 4 colonne e 3 formati con Bestfast | QA-01, confronto con gameplay reale. Test negativo con deformazione intenzionale nel solo harness |
| F5 Timing | Confronto deterministico di 30 combinazioni | QA-02, più percentili di frame time secondo PERFORMANCE.md |
| F6 Android | Diagnostica senza installazione | AND-01, poi test fisico se disponibile |
| F7 Release | Import bloccante, firma, PCK nuovo, verifica ZIP e boot | QA-03 e REL-01. CI attuale esegue i test headless, distribuzione manuale |

## Mandati per il ciclo seguente

- **Agente renderer** — leggere QA-01 e tests/smoke/ln_compare.gd. Aggiungere una scena di confronto separata sotto tests/smoke. Non modificare la skin. Dimostrare che una differenza introdotta nel test è rilevata.
- **Agente timing** — leggere QA-02 e tests/unit/core/test_mania_ruleset.gd. Verificare con clock controllato gli eventi consegnati al router. Riportare separatamente cadenza, giudizio e latenza non misurata.
- **Agente Android** — leggere AND-01 e scripts/android_preflight.ps1. Preparare l'isolamento QA senza installare nulla. Non modificare il preset ordinario.
- **Coordinatore** — gestire cartelle condivise, script, stato e integrazione. Assegnare la revisione a un agente diverso dall'autore. Non distribuire al primo test verde.

Ogni consegna indica file, comandi effettivi, esiti, limiti e dipendenze aperte. Le attività sono locali fino alla decisione di pubblicare.

## Prima verifica locale

Windows, Godot 4.8. Prima delle modifiche 404 unitari superati. Dopo le modifiche 405, smoke e golden senza problemi. Il runner ha superato sette scenari con Bestfast. Un errore sintetico di importazione ha fermato il gate con codice 3. La prova della cache non cerca più un autoload fuori dall'albero. La build di prova ha superato estrazione, controllo firma e avvio headless. Nessun dispositivo Android autorizzato al momento della verifica.
