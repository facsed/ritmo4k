# Tasks

## 1. Correzioni

- [x] 1.1 Fondale in SubViewport e luci in una texture; verificare con confronto delle immagini. Libreria: draw call da 349 a 206, differenza media sotto 0,2 su 255
- [x] 1.2 `TouchTimes` e pressione lunga nel router; verificare con test unitari ed emulatore
- [x] 1.3 `DisplayRate`, `swappy_mode` e opzioni PC nascoste sul telefono; verificare la scelta della frequenza con test unitari
- [x] 1.4 «Usa comunque» nella calibrazione; verificare con test unitari
- [x] 1.5 Aggiornare `CHANGELOG.md`, `docs/GDD.md` e `docs/CONTRATTI.md`
- [x] 1.6 Home: movimenti calcolati su una griglia di vertici, letture nascoste saltate, disco e spettro in un elemento solo, alone e onda separati dal pulsante. Verificare con confronto a cinque istanti fissi (differenza media sotto 0,5 su 255) e draw call: da 151 a 91
- [x] 1.7 Orologio: riaggancio rapido alla ripresa; verificare con un test che fallisce col filtro precedente (fino a 20 ms di scarto, ora sotto 5 da mezzo secondo in poi)
- [x] 1.8 Ora dei tocchi in nanosecondi da Android 14 e tempi di disegno CPU/GPU nel contatore
- [x] 1.9 MSAA spento sul telefono e oscuramento dello sfondo in un solo strato (GPU in partita da 5,0 a 2,5 ms)
- [x] 1.10 `GameThread`: priorità e suggerimenti ad Android; sul Nothing Phone 3 scatti in partita da 48 a 2 su 300 (b7 → b8, insieme al ritorno di Swappy)
- [ ] 1.11 Copertine nitide durante lo scorrimento e riapertura rapida della home; da confermare sul telefono
- [x] 1.12 Ascolto della calibrazione con ritardi oltre mezzo battito (250 ms); verificare con test da −60 a 330 ms
- [ ] 1.13 Ora vera dei tasti e «Ritardo della tastiera»; da confermare con la tastiera OTG (ritardo osservato: circa 25 ms)
- [ ] 1.14 Grafico dei risultati in un disegno solo, illustrazione della home liberata durante la partita
- [ ] 1.15 `FramePacer` insieme a Swappy e riepilogo degli scatti dell'intera partita; da confermare sul telefono
- [x] 1.16 Misure via USB sulla b10 (Nothing Phone 3): schermo regolare (4 ritardi su 5164) con 495 avvii lenti su 5064. `FramePacer` avanza di un passo per fotogramma; verificare con test che falliscono con la versione precedente
- [ ] 1.17 Lavoro completo dichiarato a `PerformanceHintManager`, ritardi visibili nel contatore, viewport eliminati non più letti; da confermare via USB
- [x] 1.18 Posizione audio letta da un thread e correttore del tono dimezzato sul telefono. Su Linux a 1,05x il p99 di `SongClock` passa da 7,6 a 0,04 ms; da confermare via USB su Jumpstream a 1,05x (b11: 1598 ritardi stimati)
- [x] 1.19 Priorità a `Filter0` e `VisibleDelays` senza doppi conteggi. b12 a 1,05x: ritardi stimati da 1598 a 339; nel 96% delle attese lunghe il mixer occupa cpu7. Sulla b13 le attese oltre 12,5 ms in 78 s passano da 181 a 3
- [x] 1.20 Mini tagli audio: `AudioPositionReader` chiede il tempo del mixer solo quando è fermo. Su Linux le attese sul blocco passano da 76 a 0 in 7 s circa di prova; confermato sul Nothing Phone 3 con la b14: 0 tagli all'ascolto in un brano intero a 1,05x (in Automatico) e nessun blocco mancante dimostrabile
- [ ] 1.21 Controllare su un telefono economico la durata di un passo del mixer: sul Nothing arriva a 8,6 ms e il lettore ne presume meno di 10
- [ ] 1.22 `VisibleDelays` stima ancora circa il doppio dei ritardi reali (34 contro 18)
- [ ] 1.23 Ritardo dell'uscita misurato con una traccia muta (`DeviceLatency`) e tolto da `SongClock`; offset salvati adattati una volta per profilo; «Centra l'offset del telefono» nei Risultati. Emulatore Android 11: 113 ms misurati, contro circa 112 calcolati dalle code di `audio_flinger`. Da confermare su telefoni veri, con altoparlanti e Bluetooth

## 2. Verifica

- [ ] 2.1 Unitari, smoke, `openspec validate --strict`, `git diff --check`. Esito su Linux: tutto a posto tranne `test_decimali_e_rate`, che falliva già prima
- [ ] 2.2 Telefono vero: frequenza oltre 60, fluidità della libreria, calibrazione, note lunghe con un dito. L'emulatore ha solo 60 Hz e niente Vulkan
