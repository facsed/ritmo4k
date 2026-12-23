# Misure e limiti

Prima sessione FOUNDATION su Windows, Godot 4.8, Radeon RX 7600, Vulkan Mobile. Il campione etterna_probe di 20.000 chart misura solo Layout.project su 20 gruppi. Due esecuzioni hanno riportato p50 di 4 µs, p95 di 7 e 8 µs e 20 copertine immediate su 20. Questi numeri non misurano il tempo di importazione o il frame time complessivo.

Il test test_giudizi_indipendenti_dalla_cadenza confronta 0,75×, 1× e 1,5× a 30, 60, 90, 120 e 144 Hz, con e senza un intervallo simulato di 80 ms. Verifica eventi, scarti, code, score e combo con input già timestampati. Non stima la latenza hardware.

## Importazione dal PC

Prova `tests/smoke/pc_import_probe.tscn -- --set=5000`, headless su Linux in container con 4 core e disco virtuale. Set sintetici da una chart con audio di pochi byte: misura lettura e gestione dell'elenco, non la copia di audio veri né un disco meccanico.

| Fase | Tempo | Fotogramma più lungo |
|---|---|---|
| Elenco | 1,4 s | 426 ms |
| Copia | 2,7 s | 902 ms |
| Indice della libreria | 5,7 s | 23 ms |

Una scelta richiede 12 ms e una ricerca 25 ms. Il fotogramma più lungo dell'elenco è la costruzione delle righe. Quello della copia comprende il ritorno alla schermata precedente.

## Prossimo protocollo

- Separare sessioni a cache fredda e calda. Eseguire cinque ripetizioni sullo stesso dispositivo, stessa chart, skin, risoluzione e frequenza. Disattivare altri benchmark durante la raccolta.
- Registrare intervalli tra frame, p50, p95, p99, massimo e conteggio oltre 16,67 ms a 60 Hz o 8,33 ms a 120 Hz. Sono budget teorici, non risultati.
- Campionare memoria prima e dopo cicli di gameplay, cambio skin e ritorno Home. Registrare durata, condizioni termiche e versione. Non confrontare direttamente smartphone e PC.
