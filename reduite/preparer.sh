#!/bin/bash
# Prépare les sources de la build réduite, en CI comme chez un lecteur du fork :
#   1. n'initialise que les sous-modules utiles (pas les 79 autres plugins,
#      ni carla, ni JUCE, ni QuickJS) ;
#   2. vérifie que Fundamental est bien VCVRack/Fundamental v2.6.4 ;
#   3. vérifie l'empreinte de chaque correctif de reduite/correctifs, puis
#      l'applique à Fundamental (une seule fois : relancer ne casse rien).
#
# Usage, depuis n'importe où :  ./reduite/preparer.sh
# Rien n'est construit ici : la construction suit (voir reduite/LISEZMOI.md).

set -euo pipefail

cd "$(dirname "${0}")/.."
RACINE="${PWD}"

FUNDAMENTAL_ATTENDU="e0ade9a23a9b41124ea3f4ec9aa2cb0b98c2529e"
SOUS_MODULES=(src/Rack dpf deps/PawPaw plugins/Fundamental plugins/AudibleInstruments plugins/ValleyAudio)

# Miroir de secours pour un sous-module de Rack hébergé sur un serveur parfois
# indisponible (gitlab.xiph.org répondait 502 le 1er déc. 2026). Git vérifie le
# commit par son empreinte : le contenu est le même, d'où qu'il vienne.
SPEEXDSP_MIROIR="https://github.com/xiph/speexdsp.git"

empreinte() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "${1}" | cut -d' ' -f1
    else
        shasum -a 256 "${1}" | cut -d' ' -f1
    fi
}

essayer() {
    # Trois essais, pour les serveurs git qui flanchent un instant.
    local n
    for n in 1 2 3; do
        if "$@"; then
            return 0
        fi
        echo "preparer.sh : échec de l'essai ${n} : $*" >&2
        sleep $((n * 10))
    done
    return 1
}

echo "== Sous-modules utiles"
git submodule sync -- "${SOUS_MODULES[@]}"
for chemin in "${SOUS_MODULES[@]}"; do
    essayer git submodule update --init -- "${chemin}"
done

# Les sous-modules de ceux-ci (Rack : nanovg, pffft, speexdsp… ; dpf : pugl ;
# AudibleInstruments : eurorack).
for chemin in src/Rack dpf plugins/AudibleInstruments; do
    git -C "${chemin}" submodule sync --recursive
    git -C "${chemin}" submodule init
    if [ "${chemin}" = "src/Rack" ] && ! essayer git -C src/Rack submodule update --init -- dep/speexdsp; then
        echo "preparer.sh : speexdsp pris sur le miroir ${SPEEXDSP_MIROIR}" >&2
        git -C src/Rack config submodule.dep/speexdsp.url "${SPEEXDSP_MIROIR}"
        essayer git -C src/Rack submodule update --init -- dep/speexdsp
    fi
    essayer git -C "${chemin}" submodule update --init --recursive
done

echo "== Fundamental"
engagement="$(git ls-tree HEAD plugins/Fundamental | awk '{print $3}')"
if [ "${engagement}" != "${FUNDAMENTAL_ATTENDU}" ]; then
    echo "preparer.sh : plugins/Fundamental épinglé sur ${engagement}, attendu ${FUNDAMENTAL_ATTENDU}" >&2
    exit 1
fi
tete="$(git -C plugins/Fundamental rev-parse HEAD)"
if [ "${tete}" != "${FUNDAMENTAL_ATTENDU}" ]; then
    echo "preparer.sh : plugins/Fundamental est sur ${tete}, attendu ${FUNDAMENTAL_ATTENDU}" >&2
    exit 1
fi
if ! grep -q '"version": "2.6.4"' plugins/Fundamental/plugin.json; then
    echo "preparer.sh : plugins/Fundamental/plugin.json ne dit pas 2.6.4" >&2
    exit 1
fi

echo "== Correctifs"
cd "${RACINE}/reduite/correctifs"
while read -r attendu fichier; do
    [ -n "${fichier}" ] || continue
    vu="$(empreinte "${fichier}")"
    if [ "${vu}" != "${attendu}" ]; then
        echo "preparer.sh : empreinte de ${fichier} : ${vu}, attendu ${attendu}" >&2
        exit 1
    fi
done < SHA256SUMS
cd "${RACINE}"

# Les correctifs listés dans SHA256SUMS, et eux seuls.
nombre=0
while read -r attendu fichier; do
    [ -n "${fichier}" ] || continue
    case "${fichier}" in
        fundamental/*) cible=plugins/Fundamental ;;
        *) echo "preparer.sh : correctif sans cible connue : ${fichier}" >&2; exit 1 ;;
    esac
    correctif="${RACINE}/reduite/correctifs/${fichier}"
    if git -C "${cible}" apply --check --reverse "${correctif}" 2>/dev/null; then
        echo "déjà appliqué : ${fichier}"
    else
        git -C "${cible}" apply --check "${correctif}"
        git -C "${cible}" apply "${correctif}"
        echo "appliqué : ${fichier}"
    fi
    nombre=$((nombre + 1))
done < reduite/correctifs/SHA256SUMS
ailleurs="$(ls reduite/correctifs/fundamental/*.patch | wc -l | tr -d ' ')"
if [ "${nombre}" != "${ailleurs}" ]; then
    echo "preparer.sh : ${ailleurs} correctifs dans le dossier, ${nombre} listés dans SHA256SUMS" >&2
    exit 1
fi

echo "== État"
git submodule status -- "${SOUS_MODULES[@]}"
git -C plugins/Fundamental diff --stat
echo "Sources prêtes."
