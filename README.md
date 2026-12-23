# SmartATC IFR v2.6 — by zaff

Lightweight, context-aware IFR ATC assistant for **FlightGear 2024.1** with instant **EN / FR** switching.

---

## English

### Features
- **Context-aware buttons:** Only displays the actions relevant to your current flight phase (Gate -> Startup -> Taxi -> Line Up -> Climb -> Cruise -> Descent -> Approach -> Landing -> Gate).
- **No radio frequency hassle:** Works automatically across flight phases without fighting outdated frequency databases.
- **MCDU-friendly wind advisories:** Checks arrival crosswind (>= 15 kt) and tailwind (> 6 kt) and lets you choose between the wind runway or keeping your MCDU runway.
- **Automatic step-climbs & descent profile:** Computes Top of Descent from aircraft altitude and destination elevation, with autopilot-ready altitudes rounded to `100 ft` (`XX00`).
- **Voice + on-screen radio banner:** Uses FlightGear's built-in ATC voice property and displays messages for 15 seconds.

### About the Go-Around button (no panic!)
- The amber **Go-Around (if you want)** button only appears in approach below `5,000 ft` AGL within `25 NM` of the airport.
- It does **not** mean something is wrong with your aircraft. It is strictly optional in case you want to abort the approach and climb back to `4,000 ft` AGL.

### Installation
1. Keep `addon-metadata.xml`, `addon-config.xml`, and `addon-main.nas` inside one folder (e.g. `SmartATC-IFR`).
2. Open the **FlightGear Launcher** -> **Add-ons** -> click **Add...** under *Add-on modules* and select that folder.
3. Enable **SmartATC IFR** (disable other solo ATC add-ons to avoid overlapping messages) and start your flight.

### Controls
- Opens automatically `4 seconds` after loading into the cockpit.
- Use **SmartATC IFR -> Ouvrir / Open SmartATC IFR** in the top menu bar to reopen the window if closed.
- Click the top-right `FR | en` / `EN | fr` pill to switch language anytime.

---

## Francais

### Fonctions principales
- **Boutons contextuels :** Affiche uniquement les actions utiles a l'etape en cours (Porte -> Demarrage -> Roulage -> Alignement -> Montee -> Croisiere -> Descente -> Approche -> Atterrissage -> Parking).
- **Sans galere de frequences radio :** Suit automatiquement chaque phase de vol sans bloquer sur d'anciennes bases de frequences.
- **Alerte vent respectueuse du MCDU :** Previent uniquement si le vent traversier atteint `15 kt` ou le vent arriere `6 kt`, tout en vous laissant garder votre piste MCDU.
- **Montee et descente automatiques :** Calcule le debut de descente (TOD) selon l'altitude de l'avion et celle du terrain d'arrivee, avec des altitudes arrondies a `100 ft` (`XX00`) compatibles pilote automatique.
- **Voix + bandeau radio :** Lecture vocale integree et affichage prolonge a l'ecran (`15 s`).

### A propos du bouton Remise des gaz (pas de panique !)
- Le bouton ambre **Remise des gaz (si vous voulez)** apparait uniquement en approche sous `5 000 ft` sol et a moins de `25 NM` de l'aeroport.
- Ce n'est **pas** une alerte de panne : il est completement optionnel si vous souhaitez interrompre l'approche et remonter a `4 000 ft` sol.

### Installation
1. Gardez `addon-metadata.xml`, `addon-config.xml` et `addon-main.nas` dans un meme dossier (ex. `SmartATC-IFR`).
2. Dans le **lanceur FlightGear** -> **Add-ons** -> cliquez sur **Add...** (*Add-on modules*) et choisissez ce dossier.
3. Cochez **SmartATC IFR** (desactivez les autres ATC solo pour eviter les doublons) et lancez le vol.

### Commandes
- Ouverture automatique `4 secondes` apres le chargement dans le cockpit.
- Passez par **SmartATC IFR -> Ouvrir / Open SmartATC IFR** dans la barre de menu en haut pour rouvrir la fenetre.
- Bouton `FR | en` / `EN | fr` en haut a droite pour changer de langue en direct.

---

Credits: Created by **zaff**. Free to download and use for personal flights; please do not modify or re-upload without permission.