# QG Prépa

Tableau de bord minimaliste pour la prépa TSI : tâches, objectifs, rappels, planning des khôlles et DS, notes, carnet d'erreurs et minuteur de concentration.

Tout tient dans `index.html` : pas de dépendance, pas de build.

## Mettre en ligne avec GitHub Pages

1. Copie `index.html`, `README.md` et `.nojekyll` à la racine du dépôt, puis **Commit** et **Push** dans GitHub Desktop.
2. Sur github.com, dans le dépôt : **Settings → Pages**, source **Deploy from a branch**, branche `main`, dossier `/ (root)`.
3. Une minute plus tard, le site est en ligne à `https://<ton-pseudo>.github.io/<nom-du-depot>/`.

## Où sont mes données ?

Sur GitHub Pages, les données restent dans le navigateur (un seul appareil, un seul navigateur).
Pour les transférer : **Réglages → Copier mes données**, puis **Restaurer** sur l'autre appareil.

## Minuteur de concentration

- Durées en un clic (25, 45, 60, 90 min) ou au choix, idem pour la pause.
- **Plein écran** : grand minuteur, −5 / +5 min, barre d'espace pour démarrer ou mettre en pause, Échap pour quitter.

## Planning

- Khôlles du groupe 2, DS de TSI 1, concours blancs, créneaux SI du groupe A (2026-2027).
- Survole une ligne puis **Modifier** pour changer la date, l'heure, le type, la matière ou le détail. **Ajouter un événement** en bas de la page.

## Synchro avec Calendrier et Rappels (dans les deux sens)

La synchro passe par **QG Sync**, une petite app Mac (dossier `mac/`) qui fait le lien entre le site, le calendrier « Prépa » et la liste « Prépa » de Rappels.

### Installer QG Sync (une seule fois)

1. Ouvre le dossier `mac/` du dépôt et double-clique **Installer QG Sync.command**.
   Si macOS bloque : clic droit → **Ouvrir**, ou dans Terminal :
   `bash ~/Documents/GitHub/QG/mac/"Installer QG Sync.command"`
2. QG Sync s'ouvre une fois : accepte les accès à **Calendrier** et **Rappels**.

### Synchroniser

Bouton **Synchroniser** (Réglages, Planning, Tâches ou Rappels). Safari demande la première fois s'il peut ouvrir « QG Sync » : accepte. Le site se rouvre avec tout à jour.

Ce qui se synchronise, dans les deux sens :
- **Rappels** (liste « Prépa ») ↔ tâches et rappels : ajouts, titres, dates, cases cochées, suppressions.
- **Calendrier** (calendrier « Prépa ») ↔ planning : khôlles, DS, événements ajoutés, déplacés ou supprimés.
- En cas de modification des deux côtés, la plus récente gagne.

Les tâches ajoutées dans Rappels arrivent sans matière : tu peux la choisir ensuite dans le site.
Le dossier `raccourci/` n'est plus nécessaire ; tu peux le supprimer.

## Notes et École Directe

**Notes → Importer depuis École Directe** : copie le tableau de notes sur École Directe, colle-le, vérifie l'aperçu, puis importe.

## Carnet d'erreurs

Chaque erreur revient à revoir après 1, 3, 7, 21 puis 60 jours tant que tu sais la refaire.
