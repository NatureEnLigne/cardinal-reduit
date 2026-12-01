#!/bin/bash
# Lance une étape de la construction et note son temps et sa mémoire maximale.
#
#   ./reduite/mesurer.sh "nom de l'étape" commande arguments…
#
# Le temps est l'horloge murale de l'étape, en secondes. La mémoire est celle
# que /usr/bin/time rapporte (getrusage des enfants) : la mémoire résidente
# maximale du plus gros processus de l'étape (pour make -j, le plus gros
# compilateur ou l'édition de liens), pas la somme des processus parallèles.
# Une ligne par étape dans ${MESURES:-mesures}/etapes.tsv ; le code de retour
# est celui de la commande. /bin/date, et non date : dans le job Mac, « date +%s »
# rend une heure fixe (reproductibilité du binaire, voir le workflow).

set -uo pipefail

nom="${1}"
shift

dossier="${MESURES:-mesures}"
mkdir -p "${dossier}"
fichier="${dossier}/etapes.tsv"
[ -e "${fichier}" ] || printf 'etape\tsecondes\tmemoire_max_octets\tcode\n' > "${fichier}"

sortie_time="$(mktemp)"
debut="$(/bin/date +%s)"
if [ "$(uname -s)" = "Darwin" ]; then
    /usr/bin/time -l -o "${sortie_time}" "$@"
else
    /usr/bin/time -v -o "${sortie_time}" "$@"
fi
code=$?
fin="$(/bin/date +%s)"

if [ "$(uname -s)" = "Darwin" ]; then
    # « 123456789  maximum resident set size », en octets
    memoire="$(awk '/maximum resident set size/ {print $1}' "${sortie_time}" | tail -n 1)"
else
    # « Maximum resident set size (kbytes): 123456 »
    memoire="$(awk -F': ' '/Maximum resident set size/ {print $2 * 1024}' "${sortie_time}" | tail -n 1)"
fi
rm -f "${sortie_time}"

secondes=$((fin - debut))
printf '%s\t%s\t%s\t%s\n' "${nom}" "${secondes}" "${memoire:-?}" "${code}" >> "${fichier}"
echo "mesurer.sh : ${nom} : ${secondes} s, mémoire maximale ${memoire:-?} octets, code ${code}"
exit "${code}"
