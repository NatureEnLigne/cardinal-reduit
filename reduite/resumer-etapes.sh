#!/bin/bash
# Après reduite/livrer.sh (lui-même mesuré) : copie le temps et la mémoire de
# chaque étape (mesures/etapes.tsv, écrit par reduite/mesurer.sh) dans
# livraison/, et les écrit dans le résumé de l'exécution.

set -euo pipefail

cd "$(dirname "${0}")/.."
test -s mesures/etapes.tsv
test -d livraison
cp mesures/etapes.tsv livraison/etapes.tsv

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    {
        echo "| Étape | Secondes | Mémoire max (Mo) | Code |"
        echo "|---|---|---|---|"
        tail -n +2 livraison/etapes.tsv | awk -F'\t' '{m = ($3 ~ /^[0-9]+$/) ? sprintf("%.0f", $3 / 1048576) : $3; printf "| %s | %s | %s | %s |\n", $1, $2, m, $4}'
        echo
    } >> "${GITHUB_STEP_SUMMARY}"
fi
cat livraison/etapes.tsv
