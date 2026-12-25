# Design

## Context

Android consegna i file scelti come indirizzi `content://`, spesso senza nome né estensione. Gli importatori riconoscono il tipo dall'estensione e danno alla skin il nome del file.

## Goals / Non-Goals

**Goals:** stessa coda di importazione di PC e Android; un solo punto per orientamento e contatore.

**Non-Goals:** accesso completo alla memoria del telefono.

## Decisions

- **Selettore del sistema, non un navigatore interno.** Il navigatore interno richiederebbe il permesso «accesso a tutti i file», invasivo e limitato dal Play Store. Il selettore vede anche scheda SD e cloud.
- **Nessun filtro per tipo.** Android non conosce `.osz` e `.osk` e potrebbe renderli grigi. Il controllo avviene dopo la scelta.
- **Copia temporanea su thread**, un file alla volta, poi strada identica al PC. Il nome viene dal sistema, il tipo dall'estensione o dal contenuto.
- **Orientamento deciso da `Router`** in base alla schermata di arrivo, così la partita non deve ripristinarlo.
- **Contatore unico in `Router`**: non si azzera e non si duplica al cambio di schermata.

## Risks / Trade-offs

- [Serve spazio per una copia temporanea] → Un file alla volta, cancellato subito e a ogni avvio.
- [Il contatore consuma qualcosa] → Testo ricomposto 4 volte al secondo, predefinito spento.
