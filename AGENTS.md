# Ritmo4K · istruzioni per la sessione

Parti da [stato](docs/PROJECT_STATE.md) e [piano attivo](docs/plans/FOUNDATION.md). Controlla `git status -sb`, `git worktree list` e la revisione corrente. Consulta CLAUDE.md, docs/CONTRATTI.md e le parti pertinenti di docs/SPEC.md. Verifica nel codice ogni ipotesi dei piani precedenti.

## Flusso di lavoro

1. Il coordinatore sceglie la prima attività libera, definisce file e verifica di accettazione. Assegna analisi in parallelo e una sola persona per file. Per ogni sessione lascia nel piano attività, esito e prossimo controllo.
2. Usa un branch dedicato. Per modifiche concorrenti estese crea worktree indipendenti solo con spazio sufficiente. I revisori possono condividere il checkout in sola lettura. Non avviare due import Godot sullo stesso checkout. Non riutilizzare TEMP, TMP o profili fra suite concorrenti.
3. Prima riproduci, poi aggiungi una prova di regressione. Integra piccoli cambiamenti. Chi non ha scritto la modifica rivede diff e test. Controlla `git diff --check` e la [procedura QA](docs/TESTING.md). Non aggiornare immagini di riferimento per far passare il confronto.
4. Preserva lavoro locale, salvataggi e formati. Non aggiungere skin private, audio utente, dati di prova, chiavi o build. Pubblica solo su richiesta. Branch stabile main, integrazione tramite revisione.

## Contratti

- Godot 4.8 stable, GDScript tipizzato, UI italiana. [Mappa del codice](docs/ARCHITECTURE.md).
- Tempi in ms di brano. Verifica separatamente scarti reali, rate e offset. Nessuna dipendenza del layout visivo dalle zone di input. Gameplay e anteprima condividono il renderer.
- Non introdurre eccezioni per nome della skin. Non leggere immagini in _draw. Evita allocazioni per nota.
- Usa profili QA isolati. Distingui input sintetico, confronto visivo e misurazione su dispositivo. Riporta errori, timeout e prove saltate.
- Windows usa il motore firmato più PCK esterno. Per Android verifica package e dispositivo prima di installare. Vedi [release](docs/RELEASE.md).
