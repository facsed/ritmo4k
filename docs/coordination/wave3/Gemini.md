# Revisione Visiva Wave 3 – Ritmo4K

Analisi visiva basata sul confronto tra le tre coppie riferimento/render (`home`, `library`, `preview`) e sulle viste `tablet` (4:3) e `wide` (21:9), espressa in coordinate normalizzate `[x_min, y_min, x_max, y_max]` e scarti calcolati su viewport di riferimento **1280×720**.

---

## Le 5 differenze visive con maggiore impatto

### 1. Giunzione verticale netta nello sfondo della Home
* **Schermata:** `home-render` vs `home-riferimento`
* **Coordinate normalizzate:** `[0.32, 0.00, 0.35, 0.86]`
* **Scarto in pixel:** ~4–6 px di stacco netto lungo tutta l'altezza utile (~620 px), dove manca una fascia di sfumatura di almeno 40–60 px.
* **Problema:** Tra l'area sinistra del menu e l'illustrazione principale (buco nero e personaggio) è visibile una linea verticale di taglio netto, dovuta alla sovrapposizione di due texture o di un `ColorRect`/`TextureRect` non sfumato. Nel riferimento lo sfondo è continuo.
* **Correzione consigliata (Godot):** Applicare un `CanvasItem` shader con maschera alpha orizzontale (`smoothstep`) sul bordo sinistro dell'illustrazione principale (o su un `TextureRect` di raccordo con `GradientTexture1D` trasparente → scuro) per fondere la giunzione su una larghezza di almeno 5–8% del viewport.
* **Criterio di verifica:** Ispezionando la colonna `x = 0.335` a zoom 200%, la differenza di luminanza media tra pixel adiacenti a sinistra e a destra non deve presentare un gradino netto (> 3–4 livelli RGB su 255).

### 2. Bordo e integrazione della cover centrale in Libreria
* **Schermata:** `library-render` vs `library-riferimento`
* **Coordinate normalizzate:** `[0.13, 0.26, 0.40, 0.74]`
* **Scarto in pixel:** Spessore bordo ~4–5 px nel render contro ~2 px nel riferimento (+2–3 px di scarto); assenza di *outer glow* (~8–12 px di raggio nel riferimento).
* **Problema:** La cover quadrata nel render è incorniciata da un bordo bianco pieno, piatto e troppo spesso che la fa apparire "incollata" sopra la nebulosa. Nel riferimento la cornice è più sottile, leggermente attenuata e accompagnata da una leggera luminescenza diffusa.
* **Correzione consigliata (Godot):** Nello `StyleBoxFlat` del `Panel` contenitore della cover, ridurre `border_width_*` a `2 px`, abbassare l'opacità del bordo (es. `#E6DEFF` al 75–85% invece di `#FFFFFF` al 100%) e aggiungere `shadow_size = 10` con `shadow_color` violaceo/lilla semitrasparente.
* **Criterio di verifica:** La cornice deve misurare esattamente 2 px a 720p e mostrare un alone morbido continuo su tutti e quattro i lati senza stacchi netti contro lo sfondo stellato.

### 3. Allineamento e vuoto anomalo nella barra Pack in Libreria
* **Schermata:** `library-render` vs `library-riferimento`
* **Coordinate normalizzate:** `[0.21, 0.11, 0.67, 0.20]`
* **Scarto in pixel:** Slittamento orizzontale di ~350–360 px verso destra del tab `Tutti i pack` (da `x ≈ 0.26` nel riferimento a `x ≈ 0.54` nel render).
* **Problema:** Tra il pulsante `Pack 1/2` a sinistra e la voce `Tutti i pack` si crea un vuoto superiore al 30% della larghezza dello schermo, sbilanciando la barra superiore rispetto al riferimento, dove `Tutti i pack` è ancorato subito dopo il selettore pack con un separatore verticale.
* **Correzione consigliata (Godot):** Verificare i flag `size_flags_horizontal` nell'`HBoxContainer` della sub-header: rimuovere l'espansione (`SIZE_EXPAND`) dal nodo spacer o dal controllo sinistro, ancorando `Tutti i pack` a sinistra con un margine fisso (`theme_override_constants/separation` di 16–20 px) e lasciando l'eventuale spacer elastico solo tra la navigazione pack e i filtri/breadcrumb a destra.
* **Criterio di verifica:** La distanza tra il bordo destro del pulsante `Pack X/Y` e l'inizio di `Tutti i pack` deve rientrare tra 32 e 48 px (su 1280×720), indipendentemente dal numero di pack caricati.

### 4. Gerarchia tipografica (peso e colore) di Titolo e Difficoltà
* **Schermata:** `library-render` e `preview-render` vs rispettivi riferimenti
* **Coordinate normalizzate:** `[0.54, 0.28, 0.85, 0.48]` (Library) e `[0.31, 0.17, 0.62, 0.34]` (Preview)
* **Scarto in pixel:** Asta del font più sottile di ~1–1,5 px rispetto al riferimento; variazione cromatica evidente (titolo giallo-crema `#F5E6C4` invece di bianco puro `#FFFFFF`; in Preview, difficoltà lilla `#C8B8E8` invece di crema-oro `#F2DFC0`).
* **Problema:** Il titolo del brano perde gerarchia visiva perché usa un peso Regular (o un'istanza di font non Bold) e una tinta calda che si confonde con le aree chiare della nebulosa. In Anteprima, inoltre, il colore della difficoltà è invertito rispetto al riferimento.
* **Correzione consigliata (Godot):** Assegnare la variante **Bold** del font serif al `Label` del titolo con `font_color = Color(1, 1, 1, 1)` e un leggero `font_shadow_color` scuro (`alpha ~0.5`, offset `1–2 px`) per garantire leggibilità sulla nebulosa. Allineare il colore della difficoltà in `preview` alla palette calda del riferimento.
* **Criterio di verifica:** Il titolo deve avere contrasto WCAG ≥ 7:1 rispetto allo sfondo medio sottostante e spessore delle aste coerente con il peso Bold del riferimento.

### 5. Cornice del Playfield e spessore dei bordi UI in Anteprima
* **Schermata:** `preview-render` vs `preview-riferimento`
* **Coordinate normalizzate:** `[0.01, 0.12, 0.29, 0.87]` (playfield) e `[0.01, 0.81, 0.98, 0.99]` (toolbar inferiore)
* **Scarto in pixel:** Bordo del playfield più rigido e contrastato (~2 px pieno grigio-bianco contro cornice sfumata/luminescente nel riferimento); bordi dei pulsanti inferiori (`Mod`, `Skin`, `Pratica`) più luminosi del ~15–20%.
* **Problema:** Il riquadro sinistro della chart preview appare come un box tecnico piatto e isolato, privo del trattamento estetico del tema *Void Requiem* (bordo morbido violaceo/dorato e leggera fusione ai margini). Anche la barra inferiore risulta visivamente più pesante.
* **Correzione consigliata (Godot):** Sostituire lo `StyleBoxFlat` neutro del contenitore playfield con uno stile a bordo sottile (`1–2 px`) in tinta lavanda/oro desaturato (`alpha 0.55–0.65`) e `shadow_size` morbido; uniformare l'opacità dei bordi dei pulsanti della barra inferiore (`alpha ~0.35–0.45`) per non competere con il pulsante primario `Gioca`.
* **Criterio di verifica:** Il riquadro del playfield non deve presentare linee bianche/grigie ad alto contrasto sul perimetro esterno e la gerarchia visiva della toolbar deve mantenere `Gioca` come unico punto focale ad alta luminosità.

---

## Valutazione 4:3 (`tablet`) e 21:9 (`wide`) e prevenzione delle deformazioni

### Criticità rilevate
* **Tablet 4:3 (`tablet.jpg`):** L'illustrazione centrale è inserita in *letterbox* verticale con due stacchi orizzontali netti a `y ≈ 0.12` e `y ≈ 0.73` sopra e sotto il buco nero/personaggio, lasciando fasce vuote scure con una texture diversa. Resta inoltre visibile la giunzione verticale a `x ≈ 0.335`.
* **Ultrawide 21:9 (`wide.jpg`):** La giunzione verticale a `x ≈ 0.335` è ancora più marcata perché il menu resta ancorato a sinistra mentre l'artwork centrale viene spinto/ridimensionato, lasciando anche sul lato destro (`x > 0.88`) e sul bordo inferiore sopra il player uno stacco visibile verso lo sfondo nebulosa sottostante.

### Strategie consigliate in Godot per evitare deformazioni e giunzioni
1. **Modalità di scaling del Viewport:** Impostare `Project Settings → Display → Window → Stretch`:
   * **Mode:** `canvas_items`
   * **Aspect:** `expand` (evita bande nere e mantiene le proporzioni 1:1 dei controlli UI reali come menu, player e tastiera su qualsiasi aspect ratio).
2. **Sfondo full-bleed senza tagli (`Aspect Keep Covered`):**
   * Unificare lo sfondo in un unico layer (`TextureRect`) con `stretch_mode = STRETCH_KEEP_ASPECT_COVERED` (o `expand_mode = EXPAND_IGNORE_SIZE` + copertura centrata), utilizzando un'illustrazione con **margine di sicurezza (*bleed*)** extra sia in verticale (per il 4:3) sia in orizzontale (per il 21:9).
   * Se si mantiene il personaggio/buco nero come layer separato rispetto alla nebulosa, applicare una **vignettatura radiale o lineare alpha** su tutti e 4 i lati del layer illustrazione (non solo tagli rettangolari) così che in 4:3 e 21:9 sfumi sempre dolcemente nella nebulosa di base senza mai mostrare bordi dritti.
3. **Ancoraggio e larghezza massima della UI:**
   * **Menu Home e Player inferiore:** Usare `MarginContainer` con *safe area* e impostare una `custom_minimum_size` / larghezza massima per il player inferiore (centrato con `SIZE_SHRINK_CENTER` in 21:9) per evitare che la forma d'onda si allunghi eccessivamente su schermi ultrawide.
   * **Libreria e Anteprima:** Mantenere la cover centrale e il playfield con un `AspectRatioContainer` (`ratio = 1.0` per la cover) così che non si schiaccino mai in 4:3 né si allarghino in 21:9.