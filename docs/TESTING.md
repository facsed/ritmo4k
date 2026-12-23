# Collaudo ripetibile

Windows e PowerShell 7. Impostare RITMO_GODOT se il motore console non si trova in una cartella antenata sotto strumenti/godot. Usare un disco con spazio sufficiente e una cartella esterna al progetto. Esempio locale:

```powershell
$env:RITMO_QA_ROOT = 'D:\Ritmo4K-QA'
./scripts/run_tests.ps1
./scripts/playtest.ps1 -Skin ../resonanceQA/best-reg
```

- Il gate importa il progetto, esegue unitari, smoke e confronti grafici. Con `-NoGolden` esclude questi ultimi. `-Filter test_mania_ruleset` esegue solo la relativa suite dopo l'import. Un filtro vuoto di risultati non vale come successo.
- Il runner grafico richiede un checkout importato. Senza `-Skin` esegue quattro scenari e segnala l'esclusione delle LN. Con il percorso della cartella Bestfast estratta aggiunge tre risoluzioni. Non usare dati personali come cartella di output.
- L'importazione dal PC ha una prova dedicata, `res://tests/smoke/pc_import_probe.tscn`, fuori dal gate. Vuole un profilo isolato con `pc-import` nel percorso di APPDATA (HOME su Unix). Con `-- --set=5000` misura una libreria grande.
- APPDATA, TEMP e TMP sono separati per invocazione. Solo scrittura e lettura delle impostazioni condividono intenzionalmente il profilo. Le cartelle dei test restano disponibili per diagnosi. Controllare lo spazio tra esecuzioni.
- Aprire report.json nella cartella stampata, poi i file .log e .err dello scenario fallito. Timeout predefinito 120 s per scenario di playtest. I millisecondi includono l'avvio del processo. Codice di uscita, riepilogo mancante, errori di script o risorse rimaste aperte fanno fallire lo scenario.

| Scenario | Copertura | Limite |
|---|---|---|
| home | Cambio brano simulato, clic su Gioca iniettato nel viewport, ritorno da Skin, filtri e parametri | Altri passaggi usano metodi interni |
| library | Gruppi, miniature, trascinamento, progetto di lista da 20.000 chart | Corpus sintetico |
| settings-write e settings-read | Persistenza audio, touch, skin e tasti tra processi | Profilo di prova |
| ln-* | Rapporti geometrici delle quattro colonne e scala uniforme | Due widget di anteprima, uno con preview_mode disattivato |

Per un bug manuale annotare commit, dispositivo, modalità, skin, rate, chart, istante e sequenza minima. Separare comportamento atteso e osservato. Non allegare file privati a segnalazioni pubbliche.

## Hook di Claude Code

Configurati in `.claude/settings.json`, eseguiti con Windows PowerShell 5.1 o 7. Il gate Stop usa le stesse cartelle isolate sotto `../resonanceQA/hook/<checkout>`.

- PreToolUse blocca Edit e Write su `.env` e `.env.*`, su ogni file audio e su `tests/fixtures/**/*.replay.json`. Rifiuta anche prefissi `\\?\`, flussi alternativi, nomi brevi 8.3 e payload ambigui, e segue symlink e junction. Il Director può autorizzare un percorso impostando `RITMO_ALLOW_PROTECTED` prima di avviare Claude Code: glob separati da `;`, dove `*` resta nella cartella e `**` include le sottocartelle.
- PreToolUse su Bash e PowerShell (`guard_command.ps1`) è un controllo euristico: blocca un comando che nomina un file protetto (anche le immagini golden) insieme a un'operazione che scrive, sposta o cancella. La sola lettura passa. Un suo errore interno avvisa senza bloccare. Può dare falsi positivi se il testo del comando (per esempio un messaggio di commit) nomina un'estensione audio.
- Hook git `.githooks/pre-commit`, vale anche per Codex, Antigravity e le persone (lo salta solo `git commit --no-verify`, da non usare): rifiuta i commit che toccano audio, `.env*`, replay delle fixture o golden. Si attiva una volta per checkout con `git config core.hooksPath .githooks` (la configurazione vale anche per i worktree). Sblocco voluto dal Director: `RITMO_ALLOW_PROTECTED=1 git commit ...`.
- Stop esegue `run_tests.ps1 -NoGolden` solo se sono cambiati file `.gd`, `.tscn`, `.tres`, shader o `project.godot` rispetto all'ultimo esito. L'impronta riguarda il contenuto, non stage o commit. Uno stato già verificato non si ripete, e nemmeno un fallimento dei test. Timeout ed errori di ambiente si riprovano. Timeout predefinito 600 s (`RITMO_GATE_TIMEOUT_S`, da 1 a 840). `RITMO_SKIP_GATE=1` lo esclude. Stato e lock esclusivo sono in `.git/ritmo-gate.*` del checkout. Per rieseguire su uno stato invariato elimina `ritmo-gate.json`.
- SessionStart, dopo la compattazione, stampa branch e regole principali.
- Test degli hook, senza Godot e senza file reali: `powershell -NoProfile -ExecutionPolicy Bypass -File .claude\hooks\tests\test_hooks.ps1`.
