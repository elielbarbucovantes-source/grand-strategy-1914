# POST_MIL01_GAMEPLAY_MATURITY_06_REPORT — Rapport d'ÉTAPE (mission non terminée)

> **Date :** 2026-12-11, 17h–18h
> **Agents :** OpenCode (matin, travail non commité), puis Claude Code (exécution) sous la direction de ChatGPT/Codex (chef de projet délégué, session `01a265d8-0ada-7b61-96a4-82e41694968b`).
> **Branche :** `dev/mil01-finalisation` : aucun commit, aucun push, `main` intact.
> **Commit de départ :** `964b00b39057501839a602c470f7b40925c04e56` (= origin)
> **Statut :** **rapport d'étape**. Les modifications restent **non commitées**, dans l'attente de la décision du directeur.

---

## 1. État initial du dépôt (constaté à 17h05)

- `dev/mil01-finalisation`, HEAD `964b00b` = `origin/dev/mil01-finalisation`.
- Travail **non commité** laissé par OpenCode : `src/ai/diplomatic_ai.gd`, `src/domains/diplomacy/relations_system.gd`, `src/domains/victory/victory_system.gd` et un nouveau fichier `tests/unit/test_gameplay_maturity_06.gd`.
- Sauvegarde intégrale de ce travail avant toute intervention : `vega:~/m06-sauvegarde-opencode/diff_opencode_1705.patch`, avec le fichier de test d'origine.
- Trois worktrees `prunable` préexistants dans `/tmp/opencode/`, laissés intacts.

## 2. Décisions sur le travail d'OpenCode (prises par le chef de projet)

| Changement | Décision | Motif |
|---|---|---|
| Rescalage HDI `(raw − 0,32)/0,68` | **Annulé** | Il abaisse **de fait** le seuil. Avec une médiane brute de 0,55, un leader à 0,6075 (ratio brut **1,105**) atteint 1,25 après rescalage. C'est contraire à la règle impérative. Les victoires HDI observées avec ce code ne sont **pas valides**. |
| Éducation 0,02 → 0,024 par technologie | **Annulé** | Aucune justification indépendante validée. |
| `interests` (formule dérivée des identités) | **Retiré** | La formule ne réagissait ni aux coalitions, ni aux gouvernements, ni aux événements : la variation aurait été une apparence. |
| `dependence` dérivée du commerce | **Corrigé puis conservé** | Défaut de sens : `key()` est symétrique, donc les exportations de A vers B comptaient comme une dépendance de A. Désormais, les flux sont orientés `src>dst`. La relation `a|b` étant unique, elle porte la plus forte des deux dépendances. Lissage de 20 %/tour, décroissance en cas de rupture. Calcul une fois par tour, en une seule passe. |
| `_defensive_call` dans `war_decision` | **Conservé** | Il n'ajoute qu'un terme de score (+25 par défaut) à partir de la vue filtrée, sans contourner la maturité, la capacité, le cooldown ou la stabilité. |
| `decide_universal` : `rules` au lieu de `rules.get("diplomacy")` | **Conservé** | Correction d'un passage de paramètre. |

`victory_system.gd` est revenu à l'identique de HEAD (`git diff` vide).

État du code figé pour les mesures : `vega:~/m06-runs/etat_code_fige.patch`, avec son sha256. La copie utilisée sur cassiopée est identique, vérifiée par sha256 sur les 4 fichiers.

## 3. Tests exécutés

| Suite | Résultat | Remarque |
|---|---|---|
| `test_gameplay_maturity_06.gd` (isolée) | **9/9 PASS**, 0 SCRIPT ERROR | Le test « intérêts évoluent » est remplacé par « intérêts non modifiés artificiellement ». Nouveau test : « dépendance orientée importateur (25 % → 13,00 après lissage) et décroissance après rupture ». |
| `test_gameplay_maturity_05.gd` (isolée) | **11/11 PASS** | |
| Suite complète `tests/run.sh` (vega, 17h05→17h24, code figé) | **337 tests réussis, 0 échec** ; UI VALIDÉ ; UI BATAILLE VALIDÉ ; UI R03 0 échec ; EXIT=0 | 0 SCRIPT ERROR / Parse Error. M05 : 328 (+9 tests M06). |
| JSON | **51/51** fichiers `.json` du dépôt (hors `.godot/`) parsés sans erreur | Les rapports précédents mentionnent 41 fichiers, probablement un sous-ensemble ; signalé tel quel. |
| Export Godot « Linux x86_64 » (vega, 17h40) | **EXIT=0**, 5 s, 0 erreur/avertissement dans le journal | Exporté vers `vega:~/m06-runs/export/` (et non `~/builds`, pour ne pas écraser la version existante) ; hash du code exporté = code figé (`a0cadbd4…`). Export Windows non fait. |

## 4. Performances

### 4.1 Mesures OpenCode sur le code M06 d'avant les décisions (vega, 14h41–16h17)

Ces mesures portent sur le code **avec** le rescalage HDI et `interests`. Elles décrivent la performance, pas l'état final.

| Graine | Tours | moy. ms | méd. ms | max ms | durée s | mém. Mo |
|---|---:|---:|---:|---:|---:|---:|
| 1914 | 120 | 981 | 824 | 2124 | 118 | 65 |
| 1914 | 240 | 1798 | 1790 | 2954 | 432 | 73 |
| 1914 | 480 | 2628 | 2635 | 4617 | 1262 | 90 |
| 7 | 120 | 1495 | 1511 | 2551 | 180 | 69 |
| 7 | 240 | 1773 | 1747 | 3033 | 426 | 83 |
| 7 | 480 | 2495 | 2441 | 4783 | 1198 | 114 |
| 2026 | 120 | 1589 | 1569 | 2436 | 191 | 65 |
| 2026 | 240 | 1949 | 1922 | 3056 | 468 | 73 |
| 2026 | 480 | 3044 | 3159 | 5252 | 1462 | 91 |

Comparaison : version intermédiaire de M05, 6,1–6,4 s/tour et 170–179 Mo à T480 ; M04, 2,6–3,1 s/tour et 77–80 Mo. **La régression de M05 n'apparaît plus** : le correctif anti-spam `validate_request_public` a suffi. La mémoire (90–114 Mo à T480) croît linéairement avec les historiques : graine 7 à T480, `events` = 14 467 et `proposals` = 3 538, non purgés. **Aucune fuite n'est démontrée**, mais cette croissance n'est pas bornée.

La mesure « BASE » d'OpenCode est **invalide comme référence** : le code a été modifié pendant son exécution (13h16–13h39). Aucune référence propre de `964b00b` n'existe pour les graines 7 et 2026. Le profilage par système **n'a pas été fait**.

### 4.2 Campagnes rejouées sur le code figé (après les décisions)

⚠ vega : bridage thermique **constaté** pendant les mesures (Core 88–92 °C, `intel_powerclamp` cur_state = 49/100, CPU à 2,4 GHz). Ses temps sont **pessimistes** et ne sont pas comparables aux mesures précédentes. cassiopée (Pentium G630, plus lent) : temps **non comparables** à vega ; ces campagnes servent à la complétion, aux checksums et à la victoire.

Toutes les campagnes ont été exécutées sur le code figé (`etat_code_fige.patch`, sha256 `a0cadbd4…`), avec `mat06_perf.gd`.

| Machine | Graine | Tours | moy. ms | méd. ms | max ms | durée s | mém. Mo | Victoire | Checksum |
|---|---|---:|---:|---:|---:|---:|---:|---|---|
| vega (bridée) | 1914 | 120 | 1194 | 1300 | 1968 | 143 | 65 | aucune | `875f2e92…` |
| vega (bridée) | 7 | 120 | 1292 | 1296 | 2869 | 155 | 69 | aucune | `945af314…` |
| vega (bridée) | 2026 | 120 | 1361 | 1406 | 2316 | 164 | 65 | aucune | `efe33f25…` |
| vega (bridée) | 1914 | 240 | 2451 | 2657 | 4887 | 589 | 73 | aucune | `a16b8dba…` |
| vega (bridée) | 7 | 240 | 2511 | 2452 | 4296 | 604 | 83 | aucune | `7d1228d8…` |
| vega (bridée) | 2026 | 240 | 1765 | 1751 | 3106 | 424 | 73 | aucune | `90d4eeb5…` |
| cassiopée G630 | 1914 | 480 | 2518 | 2552 | 3875 | 1210 | 90 | aucune | `89bb5123…` |
| cassiopée G630 | 7 | 480 | 2303 | 2280 | 4300 | 1107 | 114 | aucune | `7a9e53b0…` |
| cassiopée G630 | 2026 | 480 | 2490 | 2526 | 3886 | 1196 | 91 | aucune | `dc9d1581…` |

- **Les 9 campagnes obligatoires ont été exécutées jusqu'au bout après le dernier correctif**, réparties sur deux machines. Aucun SCRIPT ERROR. Une guerre active. Technologies à T480 : 17,3 ± 8,0 (graine 1914), 18,1 ± 8,6 (graine 7) et 18,1 ± 8,7 (graine 2026).
- **Aucune victoire HDI** : c'est cohérent avec l'annulation du rescalage, et le seuil n'est pas atteint organiquement.
- **Reproductibilité inter-machines** : la graine 1914 sur 240 tours, rejouée sur cassiopée, donne le checksum `a16b8dba…`, **identique** à vega.
- **Effet du bridage sur vega** : sur cette même campagne, vega a mis 2451 ms/tour et cassiopée, pourtant plus lente nominalement, 1689 ms/tour. Les temps de vega sont donc gonflés d'environ 45 %. Une mesure de référence sur une machine refroidie reste à faire.
- **Mémoire** : inchangée par rapport aux mesures précédentes (90–114 Mo à T480), avec une croissance linéaire des historiques `events` et `proposals`.

## 5. `obligation()` (analyse du code, lecture seule)

- `AllianceSystem.obligation()` (`alliance_system.gd:165`) n'est appelée que par `tests/unit/test_diplomacy_phase3.gd:125-128`.
- Elle lit l'état **complet** (`state.at_war`, toutes les alliances). L'appeler depuis l'IA réintroduirait une lecture hors de la vue filtrée.
- Branche défensive : reproduite par `_defensive_call` depuis la vue filtrée. Elle est donc **redondante**.
- Branche offensive : elle renvoie `true` pour toute alliance offensive **sans vérifier** que le membre est en guerre, ni contre qui. **Dangereuse** si on l'active (cascade).
- Défaut : la fonction renvoie le résultat de la première alliance défensive trouvée, même si la confiance est insuffisante.
- **Conclusion :** utilitaire non appelé par le gameplay, à ne pas activer. Correction candidate, non faite : `_defensive_call` devrait lire `defense_obligation_min_trust` dans les règles au lieu d'utiliser 40 codé en dur.

## 6. `dependence` et `interests`

- `dependence` : désormais dérivée des flux commerciaux orientés réellement en transit (voir §2), et testée.
- `interests` : **inchangé, structurel**. Aucun mécanisme réel n'a été conçu dans ce créneau. Un vrai mécanisme doit intégrer les coalitions, les gouvernements, les événements et les ressources, avec inertie. C'est un travail de conception.

## 7. Victoire HDI

- Seuil 1,25 et 6 mois **inchangés** (test M06).
- **Aucune victoire HDI valide** n'est démontrée. Celles observées l'après-midi provenaient du rescalage annulé.
- **Hypothèse analytique, non mesurée.** Le HDI est la moyenne de 5 composantes plafonnées à 1. À T480 (M05), la moyenne est de 0,547 ± 0,041. Un leader à +2,5 σ (≈ 0,65) donne un ratio ≈ 1,18. L'éducation n'apporte que +0,05 de score entre 17 et 30 technologies. La compression par moyenne rend 1,25 structurellement très difficile. **C'est une question de conception à trancher par le directeur.**
- Aucune trace HDI par composante n'est produite par les outils de campagne actuels : **non mesuré**.

## 8. Traité universel (conclusions tirées du code, pas de campagnes)

1. **Aucun chemin d'IA ne propose le traité** : `PROPOSE_UNIVERSAL` n'est émis que par un ordre du joueur. En campagne autonome, la victoire diplomatique est donc impossible par construction, ce qui est cohérent pour une victoire du joueur.
2. Chaque État ne répond qu'une fois, de façon déterministe, sans contre-proposition ni renégociation. Un refus fait passer le statut à « rejected ».
3. `propose_universal` peut être réémis **sans cooldown** ni contrôle d'état, ce qui écrase la négociation en cours : **risque de spam**.
4. Acceptation : `0,4·trust − 0,3·hostility + 0,2·réputation + 0,1·stabilité − 0,1·tension + biais ≥ 25`. Aux valeurs initiales, le score est de 21 + biais : **un État neutre refuse**.
5. **Absents de la décision** : intérêts, dépendance, alliances communes, occupation par le proposant, rapport de force, gouvernement.
6. Démonstration en campagne avec un joueur diplomatique : **non faite**.

## 9. Non fait dans ce créneau

- Les 9 campagnes sur une **même** machine non bridée (pour des temps comparables).
- L'export Windows.
- Le profilage par système.
- La campagne joueur visant le traité universel.
- Le rejeu des checksums des 9 campagnes (un seul a été fait : 1914/240, identique).
- La compatibilité des sauvegardes au-delà du test M06.

## 10. Verdict provisoire — **B (étape)**

Cette étape a produit :
- les décisions de cohérence : seuil HDI rétabli, dépendance orientée corrigée, `interests` non modifié artificiellement, `obligation()` analysée ;
- une suite complète à 337/0 avec les 3 suites UI ;
- les 9 campagnes post-correctif terminées, sans victoire HDI ;
- un checksum reproductible d'une machine à l'autre ;
- un export Linux réussi.

La régression de performance de M05 n'apparaît plus.

**Pas de A**, pour quatre raisons :
- aucune condition de victoire HDI ou diplomatique n'est démontrée en campagne ;
- les temps ont été mesurés sur des machines hétérogènes, dont vega bridée ;
- `interests` n'est pas traité ;
- le traité universel n'a pas de chemin de négociation.

Sur ordre du chef de projet, **rien n'est commité ni poussé** : les modifications restent dans l'arbre de travail de `dev/mil01-finalisation` pour revue.

**Décisions attendues du directeur :** commit des changements ; conception de `interests` ; approche du HDI (formule ou seuil, à décider explicitement) ; mécanismes de négociation du traité universel ; campagnes 480 sur une machine refroidie.
