# Cardinal réduit

Une build réduite de [Cardinal](https://github.com/DISTRHO/Cardinal) (DISTRHO, GPL-3.0-or-later), partie de l'étiquette **26.02** (`8aa0fc7552c80c464b8f1f87c3199ab3dfe4e40b`). Elle sert à des essais de charge et de chargement : un usage **non commercial**.

Ce fork n'est pas un projet de DISTRHO. Les questions sur cette build vont à ce dépôt, jamais à l'amont.

## Ce qu'elle contient

Quatre plugins, et seulement eux :

| Plugin | Version | Source | Modules |
|---|---|---|---|
| Cardinal (intégré) | 26.02 | ce dépôt, `plugins/Cardinal` | les modules Host (audio, CV, MIDI, paramètres, temps), TextEditor, SassyScope ; glBars hors du web |
| Fundamental | **2.6.4** | [VCVRack/Fundamental](https://github.com/VCVRack/Fundamental) `e0ade9a` | les 39 modules de la 2.6.4 |
| AudibleInstruments | 2.0.0 | CardinalModules/AudibleInstruments `1f279a0` (celui de 26.02) | les 20 modules |
| Valley | 2.4.5 | ValleyAudio/ValleyRackFree `f306afe` (celui de 26.02) | les 8 modules, Plateau compris |

Le cœur est celui de Cardinal 26.02 : le moteur de Rack 2.4.1 et DPF, aux commits épinglés par 26.02.

## Ce qui diffère de Cardinal 26.02

Rien d'autre que ceci (comparer avec `git diff 8aa0fc7 reduite`) :

- **La liste des plugins** : `plugins/plugins-reduced.cpp` (nouveau, sur le modèle de `plugins-mini.cpp`) enregistre les quatre plugins ; `plugins/Makefile` ne compile qu'eux. Du plugin Cardinal sont retirés les modules qui tirent Carla, aubio ou RTNeural (AIDA-X, AudioFile, AudioToCVPitch, Carla, ExpanderInputMIDI, ExpanderOutputMIDI, Ildaeil), Blank (il dessine `Miku.png`, CC BY-NC 3.0, qui n'est pas livré), et leurs panneaux. Chaque module d'un manifeste qui n'est pas construit est retiré par `removeModule`. Pour la cible `make native`, la seule que cette build construit, `Makefile`, `deps/Makefile` et `src/Makefile.cardinal.mk` ne construisent ni ne lient plus Carla, surge, QuickJS ni aubio, et ne préchargent que les ressources des quatre plugins. Les autres cibles de l'amont (`make`, `jack`, `lv2`, `vst3`…) ne sont pas entretenues ici : elles tirent encore Carla, et `mini` n'a plus de règle (`plugins/Makefile` ne fabrique plus `plugins-mini.a`).
- **Fundamental** : le sous-module `plugins/Fundamental` pointe sur VCVRack/Fundamental v2.6.4, intact. Deux correctifs (`reduite/correctifs/fundamental/`) sont appliqués à la préparation : les dialogues de fichiers de `Wavetable.hpp` passent par Cardinal, et ses tampons sont alignés pour pffft (repris du fork 2.1.0 de Cardinal). Aucun fichier SVG n'est modifié ni copié dans ce dépôt. Quatre noms sont renommés à la compilation (Fade, Logic, Mult, Push), comme Cardinal le fait pour d'autres plugins ; le `plugin.cpp` de la 2.6.4 est compilé pour `createRangeItem`.
- **Le mode clair** : panneaux clairs et menus sombres par défaut, comme Rack 2.6.6 (`src/CardinalCommon.cpp`). Fundamental n'est plus recoloré (`src/custom/dep.cpp`) : la 2.6.4 a ses propres panneaux clairs et sombres. Audible Instruments n'est recoloré qu'en mode sombre, comme dans Cardinal ; le thème des menus ne suit plus les panneaux.
- **Les workflows** : ceux de l'amont sont retirés ; `.github/workflows/reduite.yml` les remplace.
- **Ce dossier** `reduite/`.

## La construire

Seulement par la CI de GitHub : `.github/workflows/reduite.yml`, lancé à la main (Actions, « reduite », Run workflow, avec `cibles` = `web`, `mac` ou `web,mac`) ou à chaque push sur `reduite` qui ne touche pas que des `.md` de `reduite/`. Trois jobs :

- **web (simd)** et **web (nosimd)**, sur `ubuntu-22.04` : Emscripten 3.1.27 installé par PawPaw, `make HAVE_LIBLO=false NOOPT=true CIBUILD=true NOSIMD=… native`, puis `CardinalNative.{js,wasm,data,html}` (nosimd : `CardinalNative-nosimd.*`) et leurs `.br` (brotli 11) ;
- **Mac universel**, sur `macos-15-intel` avec Xcode 16.4 (le 1er déc. 2026, `macos-14`, celui de l'amont, est refusé pour ce dépôt, et `macos-15` sur Apple Silicon n'a jamais été attribué faute de capacité) : `make NOOPT=true CIBUILD=true native` pour Apple Silicon et Intel à la fois (PawPaw n'a pas de cible Apple Silicon seule), puis `CardinalNative.app` rendue autonome (ressources copiées dans `Contents/Resources`), signée ad hoc et zippée. Les images `macos-15` n'ont plus `shasum5.30`, que `deps/Makefile` appelle en CI pour vérifier les archives de Rack : le workflow pose un lien `shasum5.30` vers `shasum`, sans toucher à Cardinal. Pour la reproductibilité, `date +%s` rend une heure fixe (celle du commit de 26.02) pendant l'étape « Construire Cardinal » seulement : `dpf/dgl/Makefile` met l'heure de la construction dans le nom des classes Objective-C de pugl, ce qui changeait le binaire d'une construction à l'autre.

Chaque job construit ses dépendances puis Cardinal dans le même passage : le cache de `~/PawPawBuilds` est enregistré dès que les dépendances sont prêtes, mais n'est jamais une condition. Chaque artefact (gardé 30 jours) contient :

- les fichiers livrés ;
- `LICENSE` (celle de Cardinal), `CREDITS.md`, ce `LISEZMOI.md`, et `licences/` : les licences des polices embarquées (Rack, Segment14 d'Audible Instruments) et celles de Rack, Fundamental, Audible Instruments et Valley, qui disent la licence de leur art ;
- `tailles.tsv` : poids brut et brotli ;
- `SHA256SUMS` : leurs empreintes (pour le Mac, chaque fichier de l'application) ;
- `etapes.tsv` : temps et mémoire maximale de chaque étape (préparation des sources, dépendances, construction, livraison ; `reduite/mesurer.sh`, par `/usr/bin/time`) ;
- `contenu.txt` : la liste des fichiers embarqués (le `.data` du web, l'application du Mac) ;
- `MANIFESTE.txt` : les commits, Emscripten, le runner, Xcode, et ce qui n'est pas épinglé.

## S'en servir

**Le web.** Télécharge les deux artefacts `cardinal-reduit-web-simd` et `cardinal-reduit-web-nosimd` (page de l'exécution, Actions), et **réunis leurs fichiers dans un même dossier** : `CardinalNative.html` charge `CardinalNative.js` si le navigateur valide le wasm SIMD, sinon `CardinalNative-nosimd.js`. Le `.js` nosimd a été construit sous le nom `CardinalNative` : il demande `CardinalNative.wasm` et `CardinalNative.data`, et c'est le `locateFile` de la page qui les remplace par `CardinalNative-nosimd.*` (une page à soi doit faire de même). Sers le dossier par HTTP (pas en `file://`), avec les `.br` à qui annonce `Accept-Encoding: br` (en-tête `Content-Encoding: br`, type du fichier d'origine), sinon les fichiers bruts. Un patch se donne au démarrage par `?patch=` (le JSON du `.vcv`, en base64).

**Le Mac.** Télécharge l'artefact `cardinal-reduit-mac-universel` et dézippe `CardinalNative-macOS-universel.zip`. L'application est universelle (Apple Silicon et Intel), **signée ad hoc, non notarisée** : un navigateur la met en quarantaine, et macOS refuse de l'ouvrir. **Avant le tout premier lancement**, dans un Terminal :

```sh
xattr -dr com.apple.quarantine CardinalNative.app
```

Le 1er déc. 2026, une copie lancée d'abord en quarantaine depuis le Terminal est restée bloquée même après ce geste : il faut alors redézipper l'application. Lancée par son binaire (`./CardinalNative.app/Contents/MacOS/CardinalNative`), elle écrit son journal dans le Terminal. Elle garde ses réglages et ses patchs dans `~/Documents/Cardinal` (à effacer à la main si on n'en veut plus).

## Lire et reprendre les sources

Hors de la CI :

```sh
git clone -b reduite https://github.com/NatureEnLigne/cardinal-reduit.git
cd cardinal-reduit
./reduite/preparer.sh
```

`reduite/preparer.sh` n'initialise que les sous-modules utiles (Rack, DPF, PawPaw et les trois plugins), vérifie que Fundamental est la 2.6.4, vérifie l'empreinte de chaque correctif (`reduite/correctifs/SHA256SUMS`) et les applique. Le relancer ne casse rien. Les autres sous-modules de `.gitmodules` restent ceux de 26.02, non utilisés.

## Ce qui n'est pas épinglé

Les images des runners, les paquets apt, Homebrew et ses formules, Xcode d'une image à l'autre, le dépôt `emsdk` (cloné par PawPaw à sa tête, qui installe ensuite Emscripten 3.1.27), et les archives que PawPaw télécharge sans contrôle d'empreinte. `MANIFESTE.txt` note ce qui a servi.

## Licences

Le code est sous GPL-3.0-or-later (Cardinal, Rack, Fundamental, AudibleInstruments, Valley), avec les licences de leurs dépendances. L'art ne l'est pas toujours : la ComponentLibrary de VCV est en CC BY-NC 4.0, les panneaux de Fundamental 2.6.4 en CC BY-NC-ND 4.0, ceux d'Audible Instruments sont distribués avec une permission d'Émilie Gillet (`docs/LICENSE-PERMISSIONS.md`). Les noms « VCV » et « Mutable Instruments » appartiennent à leurs propriétaires. Cette build n'est donc **pas utilisable commercialement** telle quelle. Les crédits demandés par les licences CC BY sont dans `reduite/CREDITS.md`.
