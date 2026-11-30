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

## Synchro avec Calendrier et Rappels (automatique, dans les deux sens)

**QG Sync** tourne discrètement en fond sur le Mac. Tant que le site est ouvert, il se synchronise tout seul (toutes les 15 s, et 2 s après chaque modification), sans bouton et sans rouvrir de page.

- Calendriers : **Prépa · École** (khôlles, cours, TD, TP, SI), **Prépa · DS** (DS, concours blancs, interros), **Prépa · Autres**.
- Listes de Rappels : **Prépa · Tâches** et **Prépa · Rappels**.
- Ajouts, modifications, cases cochées et suppressions passent dans les deux sens ; si les deux côtés ont changé, le plus récent gagne.
- Déplacer un événement dans un autre calendrier change son type sur le site (ex. vers Prépa · DS → DS).
- Les anciens calendrier et liste « Prépa » sont vidés automatiquement (leur contenu passe dans les nouveaux) ; tu peux ensuite les supprimer.

### Installer (une fois, et après chaque mise à jour du dossier mac)

Double-clique **mac/Installer QG Sync.command** (ou dans Terminal : `bash ~/Documents/GitHub/QG/mac/"Installer QG Sync.command"`), puis accepte les accès à Calendrier et Rappels.

Si la synchro ne démarre pas sur lozest.github.io (Safari peut bloquer l'accès à l'agent), ouvre **http://localhost:47800** : c'est le même site, servi par QG Sync.

Désinstaller : `launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/fr.qgprepa.agent.plist`

## Compte et synchronisation entre appareils

Réglages → Compte : connexion par e-mail et mot de passe (base Supabase « qg-prepa »). Les données sont les mêmes sur tous les appareils, mises à jour en direct. Chaque compte ne voit que ses propres données.
Au premier lancement, chacun choisit son groupe de khôlle (1 à 11) et son groupe de classe (A/B) : le planning TSI 1 se remplit tout seul.

## Widgets (iPhone, iPad, Mac)

1. Installer l'app gratuite **Scriptable** sur l'iPhone.
2. Copier le code de `widgets/qg-widget.js` (bouton dans Réglages → Widgets), créer un script dans Scriptable et le coller.
3. Lancer le script une fois pour se connecter (le mot de passe n'est pas enregistré).
4. Ajouter un widget Scriptable (petit, moyen, grand ou écran verrouillé) et choisir ce script. Paramètre facultatif du widget moyen : `taches` ou `planning`.
5. Sur Mac (macOS 14+) : clic droit sur le bureau → Modifier les widgets → widgets de l'iPhone.

## Notes et École Directe

**Notes → Importer depuis École Directe** : copie le tableau de notes sur École Directe, colle-le, vérifie l'aperçu, puis importe.

## Carnet d'erreurs

Chaque erreur revient à revoir après 1, 3, 7, 21 puis 60 jours tant que tu sais la refaire.
