# Passaggio del bootstrap a Claude Code

## Primo turno in Claude Code

Apri il checkout principale di ritmo4k. Inizia in modalità piano, in sola lettura.
Leggi AGENTS.md, docs/CONTRATTI.md, docs/TESTING.md e scripts/run_tests.ps1.
Controlla `git status -sb`, `git rev-parse --short HEAD` e `git worktree list`.
Al passaggio il branch era design/wave-3, revisione 0aaccbf, con modifiche locali
al gioco e asset non tracciati. Non ripristinarli e non includerli nel bootstrap.
Verifica le assegnazioni in docs/coordination/ prima di coinvolgere altri agenti.
Il piano Foundation e il passaggio Wave 2 sono riferimenti storici per questa attività.

Presenta al Director il piano della fase 5 con file, rischi, test e tempi del controllo rapido.
Fermati per l'approvazione prima di scrivere. Non avviare altre attività di gameplay.
La chat precedente non viene trasferita. Registra qui esito, verifiche e prossimo passo dopo ogni fase.

## Stato ereditato

- Fasi 1 e 2 completate. AGENTS.md è la fonte comune. CLAUDE.md e GEMINI.md lo richiamano
  come file reali perché Windows ha negato i symlink. Verifica la lettura in Antigravity prima di assegnare QA.
- Fase 3 configurata. Il plugin codex@openai-codex ha superato il setup. Verifica il trust
  del progetto con il Director se richiesto. Lascia disattivata la revisione automatica.
- Fase 4 configurata. OpenSpec 2.4.2 usa il profilo core e skill locali in italiano per gli artefatti.
  Per le feature usa /openspec-explore e /openspec-propose. Dopo approvazione usa
  /openspec-apply-change, /openspec-sync-specs se necessario e /openspec-archive-change.
  In PowerShell usa openspec.cmd se l'esecuzione di script npm è bloccata.
- Claude Code coordina e implementa. Chiedi a Codex una revisione indipendente con
  /codex:adversarial-review e usa /codex:rescue per blocchi specifici. Riserva ad Antigravity
  QA visiva e batch delimitati. Non trasferire automaticamente la sessione o i file privati.

## Fase 5 da proporre

Ispeziona .claude/settings.json e .claude/hooks/ prima di intervenire. Mostra eventuali
configurazioni e proponi un merge senza sovrascriverle. Preserva le skill generate.
Prevedi script eseguibili compatibili con Windows e test in una directory temporanea.

1. PreToolUse per Edit e Write. Leggi JSON da stdin, normalizza i percorsi e blocca con
   exit 2 .env, .env.*, master audio e tests/fixtures/*.replay.json salvo autorizzazione esplicita.
   Concorda i percorsi dei master. Prova casi consentiti e vietati senza toccare file reali.
2. Stop. Verifica import e test headless con `pwsh -File ./scripts/run_tests.ps1 -NoGolden`.
   Riporta errori su stderr con exit 2. Verifica timeout, ricorsione e isolamento dei profili.
   Prova sia il successo sia un errore simulato. Evita import simultanei sullo stesso checkout.
3. SessionStart con matcher compact. Stampa 5–8 righe su stdout con branch, regole di timing,
   separazione dei moduli e protezioni. Verifica la ripresa in una nuova sessione.

## Esito fase 5 (2026-12-21, Claude Code coordinatore)

Decisioni del Director: sono master tutti i file audio del repository. Il gate Stop parte solo se cambiano file di gioco. Gli hook sono script compatibili con PS 5.1, perché pwsh non è installato su questo PC.
Prima dell'intervento `.claude/settings.json` e `.claude/hooks/` non esistevano, quindi non c'era niente da unire. Le skill OpenSpec non sono state toccate.

- File creati: `.claude/settings.json`, `.claude/hooks/{hook_common,guard_paths,stop_gate,session_brief}.ps1` e `.claude/hooks/tests/test_hooks.ps1`. Nuova sezione in docs/TESTING.md.
- Verifiche su questo PC:
  - test degli hook: 41 su 41 in 24 s, con JSON sintetico, runner finti e un repository temporaneo. Coprono successo, errore, timeout con terminazione del figlio, ricorsione, impronta invariata, lock attivo e lock di un processo terminato;
  - un Write su `scratchpad/.env.test` in sessione è stato rifiutato dal hook;
  - gate reale sul checkout principale: OK in 181 s, con 405 test unitari passati, smoke senza problemi e golden escluso. Su uno stato invariato salta in circa 1 s.
- Scostamenti dal piano:
  - anche un fallimento viene memorizzato. Sullo stesso stato si riporta senza ripetere la suite;
  - un errore interno del guard esce con 2 e non con 1, così la modifica resta bloccata.
- Da verificare: la ripresa dopo `/compact` in una nuova sessione.
- Decisioni aperte:
  - Bash e PowerShell aggirano il guard. Serve decidere se aggiungere un matcher per i comandi shell;
  - Codex e Antigravity non leggono questi hook;
  - `worktrees/release` ha una modifica senza commit di circa 6000 righe a `scripts/run_tests.ps1`, da rivedere prima di integrarla. Il gate dipende solo dalla riga `QUALITY GATE` e dal codice di uscita.
- Revisione avversariale di Codex: 12 rilievi.
  - Corretti nel guard:
    - prefissi `\\?\` e `\\.\`, flussi alternativi e nomi 8.3;
    - symlink e junction seguiti fino al file reale;
    - payload ambigui o con tipi inattesi;
    - `.replay.json` senza nome;
    - glob con `*` limitato alla cartella e `**` per le sottocartelle;
    - fail-closed anche nel caricamento, con `onFailure: "block"` sul matcher.
  - Corretti nel gate:
    - lock con handle esclusivo;
    - errori di git ora con exit 2;
    - impronta sul contenuto, indipendente da stage, commit e rinomine;
    - stato scritto in modo atomico e ricontrollato sotto lock;
    - timeout validato;
    - kill verificato;
    - timeout ed errori di ambiente non memorizzati.
  - Corretto nei test: un setup fallito interrompe la suite e ogni hook ha un timeout.
  - Test degli hook: 77 su 77.
- Prossimo passo: fase 6.

## Fase 6 successiva

**Esito 2026-12-21**:
- ARCHITECTURE.md è stato riscritto distinguendo stato attuale e piano, incluso il formato proposto per le fixture di replay.
- GDD.md raccoglie in bozza il comportamento osservato, con ID stabili, 10 domande aperte e una Cut List di candidati.
- Il colloquio con il Director resta da fare. Le domande sono nella sezione 12 di GDD.md.
- Non ho creato fixture protette, perché serve l'autorizzazione del Director.

Proponi prima il merge di docs/ARCHITECTURE.md. Distingui stato attuale e piano per core
headless, clock DSP e input, renderer e UI. Definisci fixture replay con chart, seed, rate,
offset, eventi temporizzati e risultati attesi per finestre, note-lock, LN e cambi BPM/SV.
Prepara docs/GDD.md dai fatti verificati nel codice. Intervista il Director con domande brevi
a scelta multipla su target, finestre in ms, rilascio e re-grab, formati, BPM/SV, controlli,
calibrazione, audio, milestone e Cut List. Usa ID stabili e unità esplicite. Preserva Tamburo.

Alla chiusura confronta lo stato Git iniziale e finale, verifica il diff e separa i file del
bootstrap dal lavoro locale. Riporta test saltati e comandi manuali residui. Prepara il riepilogo
per `chore: bootstrap multi-agent workflow` senza commit o pubblicazione automatica.
