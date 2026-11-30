#!/bin/bash
# Range tes identifiants École Directe et +PLUS dans le trousseau du Mac, pour que QG Sync récupère tes notes.
# Rien n'est écrit dans le dépôt ni envoyé au site : seul QG Sync, sur ce Mac, les lit dans le trousseau.
# Le mot de passe se tape à l'aveugle (rien ne s'affiche), c'est normal.
cd "$(dirname "$0")"
SEC=/usr/bin/security

ranger() { # $1 = nom du service, $2 = nom affiché
  echo
  echo "— $2 —"
  read -r -p "Identifiant (laisse vide pour passer) : " ID
  [ -z "$ID" ] && { echo "Passé."; return; }
  while $SEC delete-generic-password -s "$1" >/dev/null 2>&1; do :; done
  echo "Mot de passe (deux fois) :"
  if $SEC add-generic-password -a "$ID" -s "$1" -l "$1" -T "$SEC" -w; then
    echo "Enregistré dans le trousseau."
  else
    echo "Pas enregistré (les deux mots de passe étaient différents ?). Relance ce fichier."
  fi
}

echo "QG Prépa · identifiants pour les notes"
echo "Ils restent dans le trousseau de ce Mac. Personne d'autre ne les voit, pas même Claude."
ranger "QG Prépa · École Directe" "École Directe"
ranger "QG Prépa · +PLUS" "+PLUS (Lazaristes)"

echo
echo "Mise à jour de QG Sync…"
bash "./Installer QG Sync.command" >/tmp/qgsync-install.log 2>&1 && echo "QG Sync est à jour." || { echo "La mise à jour a échoué :"; tail -5 /tmp/qgsync-install.log; }
echo
echo "C'est prêt. Sur ton site, va dans Notes → Récupérer automatiquement."
echo "Pour tout effacer plus tard : ouvre « Trousseaux d'accès » et cherche « QG Prépa »."
