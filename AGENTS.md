# Ritmo4K · istruzioni condivise

Sviluppa il gioco ritmico 4K a colonne e Tamburo a corsia orizzontale per PC e mobile.
Usa Godot 4.8 stable e GDScript tipizzato. Preserva i formati .osu, .osz, .osk e il parser StepMania.
Lascia al Director meccaniche, numeri, bilanciamento, priorità e approvazione dei piani.
Segnala le decisioni aperte. Distingui sempre comportamento osservato e design approvato.

## Orientamento

| Percorso | Uso |
| --- | --- |
| [Stato](docs/PROJECT_STATE.md) e [piano Foundation](docs/plans/FOUNDATION.md) | Confronta con branch, revisione e codice attuali. |
| [Contratti](docs/CONTRATTI.md) | Leggi prima di intervenire. Rispetta firme e proprietà dei file. |
| [Specifica](docs/SPEC.md) | Consulta le sezioni pertinenti e verificane le ipotesi. |
| [Architettura](docs/ARCHITECTURE.md) | Consulta la mappa dei moduli. |
| `docs/GDD.md` | Raccogli design approvato e Cut List dalla fase 6. |
| `openspec/` | Consulta specifiche e cambiamenti dalla fase 4. |
| [QA](docs/TESTING.md) e [release](docs/RELEASE.md) | Segui le procedure di verifica e distribuzione. |

## Coordinamento

1. Controlla `git status -sb`, `git worktree list` e `git rev-parse --short HEAD`. Preserva modifiche locali e salvataggi.
2. Affida a Claude Code il coordinamento e il core, a Codex la revisione indipendente e il supporto sui blocchi, ad Antigravity la QA visiva e i batch assegnati.
3. Scegli la prima attività libera secondo le priorità approvate. Definisci file e criteri di accettazione. Assegna analisi parallele e un solo responsabile per file.
4. Riserva all'orchestratore src/core/models/, src/app/, project.godot, CLAUDE.md e docs/. Segnala gli interventi fuori perimetro.
5. Per nuove feature usa OpenSpec dopo l'inizializzazione della fase 4. Segui `explore → propose → apply → archive`. Ottieni l'approvazione prima di apply.
6. Per piccoli fix o tuning usa `/plan`, ottieni l'approvazione, riproduci il problema e aggiungi un test di regressione prima del fix.
7. Integra piccoli cambiamenti. Chiedi a un revisore indipendente di controllare diff e test. Registra nel piano attività, esito e prossimo controllo.
8. Usa un branch dedicato. Per lavori concorrenti estesi crea worktree separati con spazio sufficiente. Condividi il checkout solo per revisione in lettura.
9. Evita import Godot simultanei sullo stesso checkout. Isola TEMP, TMP, APPDATA e profili QA tra suite concorrenti.
10. Fai un commit per passo logico con messaggio in italiano. Riserva all'orchestratore il merge su main dopo revisione. Pubblica solo su richiesta.

## Comandi esatti

Esegui dalla root del checkout in PowerShell 7. Usa il motore console locale o imposta RITMO_GODOT sul suo percorso assoluto nei worktree.
Non serve un gestore pacchetti per il gioco. Importa un checkout nuovo prima di avviarlo.

| Operazione | Comando |
| --- | --- |
| Import iniziale nel checkout principale | `& ..\strumenti\godot\Godot_v4.8-stable_win64_console.exe --headless --path . --import` |
| Import con motore configurato | `& $env:RITMO_GODOT --headless --path . --import` |
| Gioco ed editor nel checkout principale | `.\gioca.bat` oppure `.\apri_editor.bat` |
| Avvio da worktree | `& $env:RITMO_GODOT --path .` |
| Build Windows | `.\scripts\build_windows.ps1` |
| Export Android nel checkout principale | `.\esporta_apk.bat` |
| Lint | Nessun linter dedicato. Controlla gli spazi con `git diff --check`. |
| Typecheck | Nessun comando autonomo. Controlla gli errori GDScript durante import e test. |
| Test completi prima del commit | `pwsh -File .\scripts\run_tests.ps1` |
| Import, unitari e smoke headless | `pwsh -File .\scripts\run_tests.ps1 -NoGolden` |
| Suite mirata | `pwsh -File .\scripts\run_tests.ps1 -Filter test_mania_ruleset` |
| Test Unix | `bash scripts/run_tests.sh` |

Controlla il riepilogo. Il golden render richiede una finestra e può essere escluso con -NoGolden o RITMO_NO_GOLDEN=1.
Distingui input sintetico, confronto visivo e misurazione su dispositivo. Riporta errori, timeout e prove saltate.

## Invarianti 4K VSRG

- Mantieni src/core/ headless e deterministico. Usa RefCounted e Resource. Escludi Node, SceneTree, AudioServer, Input e autoload.
- Usa src/runtime/ per audio, touch, skin e libreria. Consenti dipendenze verso il core. Mantieni presentazione in src/gameplay/ e src/ui/.
- Centralizza gli autoload in src/app/ e la palette in src/ui/theme/palette.gd. Mantieni scene minimali con figli creati da codice.
- Misura il tempo in ms di mappa a rate 1.0. Applica il rate in SongClock per l'avanzamento e in HitWindows per le finestre. Gli scarti HitEvent sono già divisi per il rate.
- Acquisisci il tempo all'evento di input. Separa il tempo di giudizio dall'offset visivo. Verifica scarti reali, rate e offset separatamente.
- Calcola le posizioni dalla timeline BPM/SV e dal tempo audio assoluto. Vietato accumulare delta dei frame per timing o posizione delle note.
- Condividi il renderer tra gameplay e anteprima. Separa layout visivo e zone di input. Evita eccezioni per nome della skin.
- Evita letture di immagini in _draw e allocazioni per nota. Usa pool o _draw senza instantiate o queue_free per note ed effetti durante la partita.
- Tipizza variabili, parametri e ritorni. Usa := solo con tipo evidente dal costruttore. Scrivi classi e metodi in inglese, UI e commenti in italiano. Spiega il perché.
- Usa grafica e suoni procedurali originali. Evita nomi, loghi, testi e asset di altri giochi nella UI. Usa 4K, Tamburo, centro, bordo e mod in italiano.
- Chiedi all'orchestratore prima di scaricare addon o asset. Escludi skin private, audio utente, dati personali di prova, chiavi e build dai commit.
- Scrivi test TestCase in tests/unit/**/test_*.gd o regressioni smoke. Usa timestamp sintetici in ms e seed fisso per RANDOM. Evita attese reali.
- Non alterare golden replay, immagini di riferimento, fixture protette, audio master o .env per far passare i test.
- Usa il motore firmato con PCK esterno su Windows. Verifica package e dispositivo prima di installare su Android.
