# SessionStart dopo la compattazione: ricorda in poche righe stato e regole che non devono perdersi.
# Va sempre a buon fine: un promemoria incompleto è meglio di una ripresa bloccata.
$where = 'Branch sconosciuto (git non disponibile).'
try {
    . "$PSScriptRoot/hook_common.ps1"
    $ErrorActionPreference = 'Continue'
    try { $data = Read-HookInput } catch { $data = $null }
    $base = Get-HookBase $data
    $git = Get-HookGit
    if ($git) {
        $branch = ([string](& $git -C $base rev-parse --abbrev-ref HEAD 2>$null)).Trim()
        $head = ([string](& $git -C $base rev-parse --short HEAD 2>$null)).Trim()
        if ($branch) {
            $dirty = @(& $git -C $base status --porcelain 2>$null).Count
            $trees = @(& $git -C $base worktree list 2>$null).Count
            $where = "Ritmo4K: branch $branch a $head, $dirty file modificati o non tracciati, $trees worktree. Preserva le modifiche locali."
        }
    }
} catch { }

try {
    @(
        $where
        'Timing: ms di mappa a rate 1.0; rate solo in SongClock e HitWindows; tempo dell''input preso all''evento; vietato accumulare delta dei frame.'
        'Posizioni dalla timeline BPM/SV e dal tempo audio assoluto; offset visivo separato dal giudizio.'
        'Moduli: src/core headless e deterministico (RefCounted/Resource, niente Node, Input, AudioServer, autoload); audio, input e skin in src/runtime; presentazione in src/gameplay e src/ui.'
        'Perimetro dell''orchestratore: src/core/models, src/app, project.godot, CLAUDE.md, docs/. Un solo responsabile per file.'
        'Protetti dal hook: .env*, tutto l''audio, tests/fixtures/**/*.replay.json; non alterare golden e fixture. Gate Stop: run_tests.ps1 -NoGolden.'
        'Riprendi da AGENTS.md e docs/coordination/HANDOFF.md; il Director approva piani, numeri e merge.'
    ) | ForEach-Object { [Console]::Out.WriteLine($_) }
} catch { }
exit 0
