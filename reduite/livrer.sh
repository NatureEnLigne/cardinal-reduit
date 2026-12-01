#!/bin/bash
# Rassemble ce que la CI livre, après `make native` :
#
#   ./reduite/livrer.sh web simd       bin/CardinalNative.* -> livraison/CardinalNative.*
#   ./reduite/livrer.sh web nosimd     bin/CardinalNative.* -> livraison/CardinalNative-nosimd.*
#   ./reduite/livrer.sh mac universel  bin/CardinalNative.app autonome, signée ad hoc, zippée
#
# Dans livraison/ : les fichiers livrés, les textes de licence et les crédits
# (LICENSE, CREDITS.md, LISEZMOI.md, licences/), leur poids brut et brotli
# (tailles.tsv), leurs empreintes (SHA256SUMS), la liste des fichiers
# embarqués (contenu.txt) et le manifeste (MANIFESTE.txt : commits, versions
# d'Emscripten, du runner, de Xcode). Le temps et la mémoire de chaque étape
# (etapes.tsv, reduite/mesurer.sh) y sont copiés par le workflow, après ce
# script, pour que livrer.sh lui-même soit mesuré. Un fichier attendu qui
# manque fait échouer le script, donc le job.

set -euo pipefail

cd "$(dirname "${0}")/.."
RACINE="${PWD}"
cible="${1:?web ou mac}"
variante="${2:?simd, nosimd ou universel}"
sortie="${RACINE}/livraison"
rm -rf "${sortie}"
mkdir -p "${sortie}"

empreinte() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$@"
    else
        shasum -a 256 "$@"
    fi
}

octets() {
    if [ "$(uname -s)" = "Darwin" ]; then stat -f %z "${1}"; else stat -c %s "${1}"; fi
}

# Un horodatage fixe pour les fichiers livrés : la date de l'étiquette 26.02.
# Sans lui, le zip du Mac changerait à chaque construction (dates des fichiers).
HORODATAGE="202602280000"

case "${cible}" in
web)
    case "${variante}" in
        simd) suffixe="" ;;
        nosimd) suffixe="-nosimd" ;;
        *) echo "livrer.sh : variante web inconnue : ${variante}" >&2; exit 1 ;;
    esac
    for ext in js wasm data; do
        test -s "bin/CardinalNative.${ext}"
        cp "bin/CardinalNative.${ext}" "${sortie}/CardinalNative${suffixe}.${ext}"
    done
    test -s bin/CardinalNative.html
    cp bin/CardinalNative.html "${sortie}/CardinalNative.html"
    (
        cd "${sortie}"
        for f in CardinalNative*.js CardinalNative*.wasm CardinalNative*.data CardinalNative.html; do
            brotli -k -q 11 "${f}"
        done
    )
    # La liste des fichiers du .data, lue dans les métadonnées du .js
    # (loadPackage({"files":[{"filename":…,"start":…,"end":…}]})).
    python3 -I - "${sortie}/CardinalNative${suffixe}.js" > "${sortie}/contenu.txt" <<'EOF'
import json, sys
texte = open(sys.argv[1], encoding="utf-8", errors="replace").read()
i = texte.find('loadPackage({"files":')
if i < 0:
    sys.exit("livrer.sh : métadonnées du .data introuvables dans le .js")
meta, _ = json.JSONDecoder().raw_decode(texte, i + len("loadPackage("))
for f in meta["files"]:
    print(f'{f["end"] - f["start"]}\t{f["filename"]}')
EOF
    test -s "${sortie}/contenu.txt"
    ;;
mac)
    app="bin/CardinalNative.app"
    test -x "${app}/Contents/MacOS/CardinalNative"
    ressources="${app}/Contents/Resources"
    mkdir -p "${ressources}"
    # Les ressources des plugins et leurs manifestes (des liens vers les
    # sources dans bin/Cardinal.lv2/resources), puis celles du cœur, comme
    # CORE_RESOURCES de src/Makefile.cardinal.mk : ComponentLibrary, polices,
    # patchs. Avec PluginManifests dans Contents/Resources, l'application les
    # lit là (src/CardinalCommon.cpp) : elle est autonome.
    test -d bin/Cardinal.lv2/resources/PluginManifests
    cp -RL bin/Cardinal.lv2/resources/. "${ressources}/"
    mkdir -p "${ressources}/ComponentLibrary" "${ressources}/fonts"
    cp src/Rack/res/ComponentLibrary/*.svg "${ressources}/ComponentLibrary/"
    cp src/Rack/res/fonts/*.ttf "${ressources}/fonts/"
    rm -rf "${ressources}/patches"
    cp -RL patches "${ressources}/patches"
    for m in Cardinal Fundamental AudibleInstruments ValleyAudio; do
        test -s "${ressources}/PluginManifests/${m}.json"
    done
    xattr -cr "${app}"
    codesign --force --deep --sign - "${app}"
    codesign --verify --deep --strict "${app}"
    find "${app}" -exec touch -h -t "${HORODATAGE}" {} +
    (
        cd bin
        ditto -c -k --norsrc --noextattr --noqtn --keepParent CardinalNative.app "${sortie}/CardinalNative-macOS-universel.zip"
    )
    (
        cd bin
        find CardinalNative.app -type f | LC_ALL=C sort | while read -r f; do
            printf '%s\t%s\n' "$(octets "${f}")" "${f}"
        done
    ) > "${sortie}/contenu.txt"
    lipo -info "${app}/Contents/MacOS/CardinalNative" > "${sortie}/architectures.txt"
    ;;
*)
    echo "livrer.sh : cible inconnue : ${cible}" >&2
    exit 1
    ;;
esac

# Les textes de licence et les crédits, que l'amont joint à ses paquets : la
# licence de Cardinal, nos crédits et notre lisez-moi, les licences des polices
# embarquées (Rack, Segment14 d'Audible Instruments ; Valley n'en livre pas
# dans son dépôt) et celles des plugins, qui disent la licence de leur art.
cp LICENSE "${sortie}/LICENSE"
cp reduite/CREDITS.md reduite/LISEZMOI.md "${sortie}/"
mkdir -p "${sortie}/licences/polices-de-Rack"
cp src/Rack/res/fonts/*.txt "${sortie}/licences/polices-de-Rack/"
cp plugins/AudibleInstruments/res/hdad-segment14-1.002/OFL.txt "${sortie}/licences/Segment14-AudibleInstruments-OFL.txt"
cp src/Rack/LICENSE.md "${sortie}/licences/Rack-LICENSE.md"
cp plugins/Fundamental/LICENSE.md "${sortie}/licences/Fundamental-LICENSE.md"
cp plugins/AudibleInstruments/LICENSE.md "${sortie}/licences/AudibleInstruments-LICENSE.md"
cp plugins/ValleyAudio/LICENSE.md "${sortie}/licences/ValleyAudio-LICENSE.md"
test "$(ls "${sortie}/licences/polices-de-Rack" | wc -l | tr -d ' ')" -ge 4

# Poids brut et brotli de chaque fichier livré (pour le Mac : le zip et
# l'application dépliée ; brotli de l'application = brotli de chaque fichier).
(
    cd "${sortie}"
    printf 'fichier\toctets_bruts\toctets_brotli\n'
    if [ "${cible}" = "web" ]; then
        for f in CardinalNative*.js CardinalNative*.wasm CardinalNative*.data CardinalNative.html; do
            printf '%s\t%s\t%s\n' "${f}" "$(octets "${f}")" "$(octets "${f}.br")"
        done
    else
        f=CardinalNative-macOS-universel.zip
        printf '%s\t%s\t-\n' "${f}" "$(octets "${f}")"
        brut=0
        br=0
        while IFS= read -r g; do
            brut=$((brut + $(octets "${g}")))
            br=$((br + $(brotli -c -q 11 "${g}" | wc -c)))
        done < <(cd "${RACINE}/bin" && find CardinalNative.app -type f | LC_ALL=C sort | sed "s|^|${RACINE}/bin/|")
        printf '%s\t%s\t%s\n' "CardinalNative.app (dépliée)" "${brut}" "${br}"
        bin="${RACINE}/bin/CardinalNative.app/Contents/MacOS/CardinalNative"
        printf '%s\t%s\t%s\n' "CardinalNative.app/Contents/MacOS/CardinalNative" "$(octets "${bin}")" "$(brotli -c -q 11 "${bin}" | wc -c | tr -d ' ')"
    fi
) > "${sortie}/tailles.tsv"

# Les empreintes : chaque fichier livré, et, pour le Mac, chaque fichier de
# l'application (un écart entre deux constructions se lit fichier par fichier).
(
    cd "${sortie}"
    if [ "${cible}" = "web" ]; then
        empreinte CardinalNative*.js CardinalNative*.wasm CardinalNative*.data CardinalNative.html \
            CardinalNative*.js.br CardinalNative*.wasm.br CardinalNative*.data.br CardinalNative.html.br
    else
        empreinte CardinalNative-macOS-universel.zip
        (cd "${RACINE}/bin" && find CardinalNative.app -type f -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256)
    fi
    empreinte LICENSE CREDITS.md LISEZMOI.md
    find licences -type f | LC_ALL=C sort | while read -r f; do empreinte "${f}"; done
) > "${sortie}/SHA256SUMS"

# Le manifeste : de quoi refaire cette construction, et ce qui n'est pas épinglé.
{
    echo "cible: ${cible} ${variante}"
    echo "fork: ${GITHUB_REPOSITORY:-local} ${GITHUB_SHA:-$(git rev-parse HEAD)}"
    echo "branche: ${GITHUB_REF_NAME:-$(git rev-parse --abbrev-ref HEAD)}"
    echo "execution: ${GITHUB_RUN_ID:-local} essai ${GITHUB_RUN_ATTEMPT:-1}"
    echo "amont: DISTRHO/Cardinal 26.02 8aa0fc7552c80c464b8f1f87c3199ab3dfe4e40b"
    git submodule status -- src/Rack dpf deps/PawPaw plugins/Fundamental plugins/AudibleInstruments plugins/ValleyAudio | sed 's/^/sous-module: /'
    git -C src/Rack submodule status --recursive | sed 's/^/sous-module de Rack: /'
    git -C dpf submodule status --recursive | sed 's/^/sous-module de dpf: /'
    git -C plugins/AudibleInstruments submodule status --recursive | sed 's/^/sous-module d AudibleInstruments: /'
    echo "speexdsp: $(git -C src/Rack config --get submodule.dep/speexdsp.url || echo '?')"
    echo "correctifs de Fundamental:"
    sed 's/^/  /' reduite/correctifs/SHA256SUMS
    echo "runner: ${ImageOS:-?} ${ImageVersion:-?} ($(uname -srm))"
    if [ "$(uname -s)" = "Darwin" ]; then
        echo "macos: $(sw_vers -productVersion) ($(sw_vers -buildVersion))"
        echo "xcode: $(xcodebuild -version | tr '\n' ' ')"
        echo "xcode-select: $(xcode-select -p)"
        echo "clang: $(clang --version | head -n 1)"
        echo "memoire du runner: $(sysctl -n hw.memsize) octets, $(sysctl -n hw.logicalcpu) coeurs"
        echo "cmake: $(cmake --version 2>/dev/null | head -n 1 || echo '?')"
        echo "brotli: $(brotli --version 2>/dev/null || echo '?')"
    else
        echo "systeme: $(. /etc/os-release && echo "${PRETTY_NAME}")"
        echo "memoire du runner: $(awk '/MemTotal/ {print $2 * 1024}' /proc/meminfo) octets, $(nproc) coeurs"
        echo "brotli: $(brotli --version 2>/dev/null || echo '?')"
        echo "paquets apt: $(dpkg-query -W -f='${Package}=${Version} ' brotli gperf meson time 2>/dev/null)"
    fi
    if [ "${cible}" = "web" ]; then
        echo "emscripten: $(emcc --version 2>/dev/null | head -n 1 || echo '?')"
        echo "emsdk: $(git -C "${HOME}/PawPawBuilds/emsdk" rev-parse HEAD 2>/dev/null || echo '?')"
    fi
    echo "PawPaw: archives téléchargées sans contrôle d'empreinte (deps/PawPaw/setup/functions.sh)"
    echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "${sortie}/MANIFESTE.txt"

# Le résumé de l'exécution, lisible dans GitHub.
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    {
        echo "## ${cible} ${variante}"
        echo
        echo "| Fichier | Octets bruts | Octets brotli |"
        echo "|---|---|---|"
        tail -n +2 "${sortie}/tailles.tsv" | awk -F'\t' '{printf "| %s | %s | %s |\n", $1, $2, $3}'
        echo
        echo '```'
        grep -v '/Contents/Resources/' "${sortie}/SHA256SUMS" | head -n 40
        echo '```'
    } >> "${GITHUB_STEP_SUMMARY}"
fi

ls -l "${sortie}"
echo "Livraison prête : ${sortie}"
