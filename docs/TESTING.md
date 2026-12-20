# Collaudo ripetibile

Windows e PowerShell 7. Impostare RITMO_GODOT se il motore console non si trova in una cartella antenata sotto strumenti/godot. Usare un disco con spazio sufficiente e una cartella esterna al progetto. Esempio locale:

```powershell
$env:RITMO_QA_ROOT = 'D:\Ritmo4K-QA'
./scripts/run_tests.ps1
./scripts/playtest.ps1 -Skin ../resonanceQA/best-reg
```

- Il gate importa il progetto, esegue unitari, smoke e confronti grafici. Con `-NoGolden` esclude questi ultimi. `-Filter test_mania_ruleset` esegue solo la relativa suite dopo l'import. Un filtro vuoto di risultati non vale come successo.
- Il runner grafico richiede un checkout importato. Senza `-Skin` esegue quattro scenari e segnala l'esclusione delle LN. Con il percorso della cartella Bestfast estratta aggiunge tre risoluzioni. Non usare dati personali come cartella di output.
- APPDATA, TEMP e TMP sono separati per invocazione. Solo scrittura e lettura delle impostazioni condividono intenzionalmente il profilo. Le cartelle dei test restano disponibili per diagnosi. Controllare lo spazio tra esecuzioni.
- Aprire report.json nella cartella stampata, poi i file .log e .err dello scenario fallito. Timeout predefinito 120 s per scenario di playtest. I millisecondi includono l'avvio del processo. Codice di uscita, riepilogo mancante, errori di script o risorse rimaste aperte fanno fallire lo scenario.

| Scenario | Copertura | Limite |
|---|---|---|
| home | Cambio brano simulato, clic su Gioca iniettato nel viewport, ritorno da Skin, filtri e parametri | Altri passaggi usano metodi interni |
| library | Gruppi, miniature, trascinamento, progetto di lista da 20.000 chart | Corpus sintetico |
| settings-write e settings-read | Persistenza audio, touch, skin e tasti tra processi | Profilo di prova |
| ln-* | Rapporti geometrici delle quattro colonne, scala uniforme e proporzioni Tamburo | Due widget di anteprima, uno con preview_mode disattivato |

Per un bug manuale annotare commit, dispositivo, modalità, skin, rate, chart, istante e sequenza minima. Separare comportamento atteso e osservato. Non allegare file privati a segnalazioni pubbliche.
