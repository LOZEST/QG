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

**QG Sync** tourne discrètement en fond sur le Mac. Tant que le site est ouvert, il se synchronise tout seul (toutes les 2 min, et juste après chaque modification), sans bouton et sans rouvrir de page.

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
2. Copier le code de `widgets/qg-widget.js` (bouton dans Réglages → Widgets), créer un script dans Scriptable, le coller et le laisser à la racine (pas dans un dossier).
3. Lancer le script une fois pour se connecter (le mot de passe n'est pas enregistré, seul un jeton reste dans le trousseau).
4. Ajouter autant de widgets Scriptable que voulu (petit, moyen, grand, écran verrouillé), choisir ce script et écrire un mot dans « Parameter » :

| Parameter | Widget |
|---|---|
| (vide) | résumé : compte à rebours, tâches du jour, prochains événements |
| `taches` | tâches du jour ; toucher une tâche la coche |
| `planning` | prochaines khôlles et DS |
| `focus` | minutes de focus du jour, série, boutons 25/45/60/90 (`focus-45` : durée au choix) |
| `ds` | compte à rebours jusqu'au prochain DS |
| `semaine` | les 7 prochains jours |
| `erreur` | une erreur du carnet à revoir ; toucher ouvre la révision |
| `serie` | jours de travail en carrés (style calendrier de contributions) |
| `notes` | moyenne générale et par matière |
| `objectifs` | avancement des objectifs |
| `annee` | journée, semaine et année de prépa en barres |
| `motivation` | une phrase qui change à chaque mise à jour |
| `anki` | ta série de jours de révision Anki, la semaine et l'historique ; toucher ouvre Anki |
| `surprise` | un widget différent à chaque mise à jour |

5. Lancer le script dans Scriptable ouvre une mini-app : cocher une tâche, en ajouter une, réviser une erreur (« Je savais » / « À revoir »), lancer un focus, voir un aperçu de chaque widget. Les changements arrivent tout de suite sur le site (et dans Rappels si QG Sync tourne).
6. Sur Mac (macOS 14+) : clic droit sur le bureau → Modifier les widgets → widgets de l'iPhone (même compte iCloud, iPhone à proximité).

Le site ouvre directement le minuteur en plein écran avec `#focus` (ou `#focus-60` pour 60 min).

## Notes : École Directe et +PLUS

**Automatique (avec QG Sync sur le Mac)** : double-clique **mac/Identifiants notes.command**. Il demande l'identifiant puis le mot de passe (tapé à l'aveugle) d'École Directe et de +PLUS, les range dans le trousseau du Mac et met QG Sync à jour. Les identifiants ne sont jamais écrits dans le dépôt ni envoyés au site : seul QG Sync les lit, sur ce Mac.
Ensuite, **Notes → Récupérer automatiquement** : « École Directe » ou « +PLUS » montre les nouvelles notes, à vérifier avant import. La case « Chaque jour… » importe seule les nouvelles notes d'École Directe une fois par jour.
- École Directe peut poser une question de sécurité la première fois : elle s'affiche sur le site, QG Sync retient la réponse.
- +PLUS peut demander un code de vérification : un champ s'affiche sur le site.
- École Directe n'a pas d'accès officiel pour ça : si leur site change, la récupération peut casser. La version de leur API se règle avec la variable `QG_ED_VERSION`.
- Pour effacer les identifiants : Trousseaux d'accès → chercher « QG Prépa ».

**À la main** : Notes → Coller un tableau de notes : copie le tableau de notes, colle-le, vérifie l'aperçu, puis importe.

## Anki

Onglet **Anki** : série de jours consécutifs, cartes du jour, semaine, record et historique sur 20 semaines.
1. Dans Anki sur le Mac : Outils → Modules → Obtenir des modules, code **2055492159** (AnkiConnect), puis redémarrer Anki.
2. QG Sync lit tes révisions toutes les 5 minutes tant qu'Anki et le site (localhost:47800) sont ouverts sur le Mac. Anki garde tout l'historique : rien n'est perdu si QG rate un jour.
3. « Ouvrir Anki » (site ou widget `anki`) lance Anki sur le Mac ; sur iPhone, ouvre AnkiMobile s'il est installé.

## Carnet d'erreurs

Chaque erreur revient à revoir après 1, 3, 7, 21 puis 60 jours tant que tu sais la refaire.
