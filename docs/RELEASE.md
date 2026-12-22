# Distribuzione

## Windows

Da PowerShell su Windows dopo il gate, indicare un volume con almeno 1 GiB disponibile. RITMO_GODOT può puntare alla console Godot 4.8 stable. Il motore grafico firmato deve stare nella stessa cartella.

```powershell
./scripts/build_windows.ps1 -OutputDirectory 'D:\Ritmo4K-QA\candidate'
```

Scegliere una destinazione nuova per ogni candidato. Il comando produce EXE, PCK, licenza e ZIP. Controlla la firma del motore, verifica gli hash dei tre file estratti e l'avvio headless. Se fallisce, non pubblicare eventuali file rimasti dalla build precedente. Il PCK non eredita la firma del motore. Prima della distribuzione eseguire il playtest grafico dell'archivio estratto con protezioni attive. Registrare commit e SHA-256 dello ZIP, taggare la revisione collaudata e verificare il digest remoto. Nessuna pubblicazione automatica.

## Android

`./scripts/android_preflight.ps1` controlla spazio, preset, JDK, SDK, template e conteggio ADB. Il daemon ADB può avviarsi. Nessuna installazione. Un codice non zero segnala problemi. Anche con esito positivo il preset ordinario non è un package QA isolato. Non usare esporta_apk.bat per test automatici su un telefono personale. Prima servono package QA dedicato, verifica manifest, scelta esplicita del dispositivo autorizzato e firma debug.
