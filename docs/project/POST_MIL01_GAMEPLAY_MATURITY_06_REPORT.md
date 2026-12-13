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

---

## 11. Lot 2 (11 décembre, 18h15–18h50) : six tâches autorisées par le directeur

Ce lot a été dirigé par ChatGPT/Codex et exécuté par Claude, à partir de `8c3d214` (arbre propre).

| Tâche | Réalisation | Effet sur la simulation |
|---|---|---|
| T1 Profilage | `src/simulation/sim_profiler.gd` (désactivé par défaut, hors état, non sérialisé). Chronomètres dans `GameSession.end_turn` et `TurnResolver.resolve`. Outil `tools/m06_profile.gd -- <graine> <tours>`. | Aucun (checksums identiques) |
| T2 Vue IA | `IntelSystem.view_for` n'expose plus à l'IA que les propositions *pending* ou âgées de moins de `proposal_window` = 2 × le plus long délai des règles (24 tours). Sans règles, tout l'historique est gardé. L'historique persistant n'est **pas** purgé. | Aucun (checksums identiques) |
| T3 Seuil défensif | `_defensive_call` lit `alliances.defense_obligation_min_trust` (40, repli 40) au lieu d'une constante. | Aucun |
| T4 Réémission du traité | `PeaceSystem.universal_proposal_block` empêche d'écraser une négociation en cours ou un traité signé. Il impose `peace.universal_reproposal_cooldown_turns` (12) au même proposant après un **rejet**, compté depuis la dernière entrée d'historique. La raison remonte au joueur (ordre rejeté). Un **retrait** permet toujours un renouvellement immédiat, comportement validé en Consolidation 01 (`test_pending_blocks_and_withdraw_renew`) : écart accepté par le chef de projet. Les critères d'acceptation des États sont inchangés. | Aucun en campagne autonome (l'IA ne propose pas le traité) |
| T5 Trace HDI | `VictorySystem.hdi` renvoie aussi `components`. Ce dictionnaire n'est jamais stocké dans l'état et le score est inchangé (test : score = moyenne des 5 composantes). | Aucun |
| T6 Export Windows | « Windows Desktop » depuis `8c3d214` : EXIT=0, 5 s, 0 erreur, vers `vega:~/m06-runs/export-win/` | — |

### 11.1 Validation

- **Suite complète** (cassiopée, code identique à vega vérifié par sha256) : **343 tests réussis, 0 échec**, UI VALIDÉ, UI BATAILLE VALIDÉ, UI R03 0 échec, EXIT=0, aucune erreur GDScript. M06 compte 15 tests (+6).
- **Non-régression comportementale (checksums)** :
  - graine 1914, 240 tours (cassiopée) : `a16b8dba…`, **identique** au lot 1 ;
  - graine 7, 480 tours avant T2 (vega) : `7a9e53b0…`, **identique** au lot 1 ;
  - graine 7, 480 tours après T2 (vega) : `7a9e53b0…`, **identique**.

### 11.2 Profil par système (graine 7, 480 tours, vega)

Les deux profils, avant et après T2, ont tourné **simultanément** sur vega, bridée thermiquement. Les valeurs absolues sont gonflées ; seules les comparaisons relatives sont valables.

| Poste | ms/tour T0–120 | ms/tour T360–480 | Part (480 tours) |
|---|---:|---:|---:|
| Tour complet | 1 502 | 5 048 | 100 % |
| `ia.economique` (EconomicAI.decide ×21) | 633 | **2 236** | **43 %** |
| `economie.mensuel` | 267 | 784 | 16 % |
| `logistique.ravitaillement` | 162 | 630 | 12 % |
| `ia.vue_renseignement` | 164 | 624 | 12 % |
| `victoire` | 75 | 190 | 4 % |
| Militaire (tous postes) | — | — | < 2 % |

- **Gain de T2 (mesuré)** : vue IA −9 % (216 → 195 s), `ia.nation_agent` −24 %, tour complet −1,8 %. C'est réel mais modeste : l'hypothèse « l'historique des propositions est le goulot » est **réfutée** par la mesure.
- **Goulot démontré** : `EconomicAI.decide` représente 43 % du temps et son coût par tour croît de ×3,5 entre T120 et T480. `economie.mensuel`, `logistique.ravitaillement` et la vue IA croissent aussi (×3 à ×4). Quelque chose qui grandit avec le temps est parcouru à chaque tour. **Prochaine cible**, à identifier dans `economic_ai.gd` et `economy_system.gd`, sans changer les résultats (critère : checksums identiques).

### 11.3 Composantes HDI mesurées (graine 7)

| Tour | Leader (score) | Médiane (score) | Ratio | Vie L/M | Éducation L/M | Revenu L/M | Alim. L/M | Institutions L/M |
|---|---|---|---:|---|---|---|---|---|
| 120 | Belgique 0,504 | Bulgarie 0,482 | 1,046 | 0,747/0,748 | 0,38/0,28 | 0,073/0,058 | 0,710/0,713 | 0,609/0,609 |
| 240 | Royaume-Uni 0,551 | Bulgarie 0,507 | 1,087 | 0,747/0,747 | 0,60/0,38 | 0,058/0,058 | 0,708/0,709 | 0,643/0,643 |
| 360 | Belgique 0,586 | Portugal 0,535 | 1,094 | 0,747/0,747 | 0,74/0,50 | 0,067/0,056 | 0,708/0,708 | 0,665/0,665 |
| 480 | Belgique 0,595 | Roumanie 0,554 | 1,075 | 0,747/0,747 | 0,78/0,58 | 0,063/0,056 | 0,708/0,708 | 0,678/0,678 |

**Constat mesuré** : vie, alimentation et institutions sont **identiques** entre le leader et la médiane. Le revenu est quasi nul pour tous (brut ≈ 0,12, divisé par 2). **Seule l'éducation différencie les États.**

**Conséquence calculée**, à partir de ces mesures : même avec les 33 technologies (éducation 0,86) face à la médiane de T480, le score atteint (0,747 + 0,86 + 0,063 + 0,708 + 0,678)/5 = 0,611, soit un ratio de **≈ 1,10**. **Avec la formule actuelle, le seuil de 1,25 est inatteignable par construction**, quelle que soit la stratégie. Ce n'est pas un problème d'équilibrage du joueur : c'est la formule. La décision (revoir les composantes, en particulier le revenu et la différenciation des institutions, ou revoir le seuil) **revient au directeur**.

### 11.4 Décisions toujours ouvertes (directeur)

1. HDI : formule ou seuil (voir §11.3).
2. `interests` : conception d'un mécanisme réel.
3. Traité universel : négociation, contre-propositions, facteurs de décision, et délai éventuel après un retrait.
4. Performance : feu vert pour optimiser `EconomicAI`, avec checksums identiques comme critère.

## 12. Lot 3 — décisions du directeur

Décisions prises par le directeur le 2026-12-11 au soir :
1. **Performance** : optimiser maintenant, à checksums identiques.
2. **`interests`** : dérivés des ennemis et alliés communs, des régions disputées et de la guerre mutuelle, avec un lissage lent.
3. **Traité universel** : la situation réelle (dépendance, intérêts, alliances, lassitude de guerre) entre dans la décision, dans les deux sens. Le seuil de 25 est inchangé et aucun délai n'est imposé après un retrait.
4. **HDI** : nouvelle formule où le revenu et les institutions varient selon l'État. Le seuil de 1,25 est inchangé. La victoire doit rester rare et n'arriver que si on la vise.

Livraison : un commit par chantier, chacun validé par le chef de projet et par la suite complète.

Matériel : vega est devenue injoignable vers 21 h 45. Le lot a été réalisé sur cassiopée, depuis un clone git local de la branche.

### 12.1 Chantier performance (comportement strictement inchangé)

**Diagnostic** (graine 7, 240 tours, chronos internes temporaires, cassiopée) : 88 % du coût de `EconomicAI.decide` vient de la validation des demandes d'achat. Chaque couple vendeur/acheteur déclenche un Dijkstra en O(régions²), alors qu'on cherche seulement à savoir **si** un itinéraire existe.

**Modifications :**
- **`TransportRouter.reachable_from` / `has_route`** : parcours en largeur avec exactement les mêmes conditions de passage que `route`. `validate_request_public` ne teste plus que l'existence d'un itinéraire. Le résultat est mis en cache pour toutes les IA d'un même tour : aucune décision ne modifie le réseau, le contrôle des régions ou les traités avant la résolution.
- **`EconomicAI`** : le score d'un partenaire ne dépend pas de la ressource. Il est donc calculé une seule fois par décision, au même moment qu'avant, puisque `between` peut créer une relation.
- **`TransportRouter.route_tree` / `route_in_tree`** : `LogisticsSystem.update_supply` fait un seul Dijkstra complet par nation au lieu d'un par région de formation. L'ordre d'extraction étant le même, on obtient les mêmes chemins, temps et goulots.
- **`VictorySystem.check_victory`** : chaque HDI est calculé une fois par tour, soit 22 calculs au lieu de 484.

**Bugs existants découverts, non corrigés** (les corriger changerait le comportement) :
- (a) `EconomicAI._partner_score` lit `kind` alors que les traités portent `type`. Le bonus « partenaire lié par traité » (+20) ne s'applique donc jamais.
- (b) Aucune expédition commerciale n'aboutit. Mesure sur la graine 7, 36 tours : les 34 demandes acceptées ont toutes été refusées à l'exécution pour « stock insuffisant chez l'exportateur ».

**Validation :**
- **Checksums identiques**, code complet : 1914/240 = `a16b8dba…`, 7/240 = `7d1228d8…`, 7/480 = `7a9e53b0…`.
- **Suite complète** (cassiopée) : 343 réussis, 0 échec, les 3 suites d'interface validées, EXIT=0.
- **Relecture du chef de projet** : VALIDÉ.

**Gain mesuré** (graine 7, 240 tours, cassiopée). Mesure A/B séquentielle, dans les mêmes conditions de charge (un autre calcul tournait en parallèle pendant les deux runs) :

| Poste (ms/tour) | Avant T0–120 | Après T0–120 | Avant T120–240 | Après T120–240 |
|---|---:|---:|---:|---:|
| Tour complet | 1 562 | **930** (−40 %) | 2 165 | **1 159** (−46 %) |
| `ia.economique` | 664 | **145** (−78 %) | 929 | **160** (−83 %) |
| `logistique.ravitaillement` | 176 | 130 (−26 %) | 283 | 190 (−33 %) |
| `victoire` | 76 | < 60 | 96 | < 60 |
| `economie.mensuel` | 292 | 240 | 383 | 295 |

Le coût de l'IA économique ne croît plus avec le temps : 214 ms/tour à T0–120 comme à T360–480, sur le run 7/480 mené sous forte charge.

Restent en croissance, mais sans dominer : la vue IA (`ia.vue_renseignement`), `economie.mensuel`, qui contient le premier `update_supply`, et la logistique.

### 12.2 Chantier `interests` (comportement modifié volontairement)

`RelationsSystem.monthly` met à jour `interests` chaque mois, avec un lissage de 10 %/tour vers une cible (`interest_target`). La cible part d'une base de 20, puis :
- **+15 par ennemi commun**, compté au plus 2 fois (deux pays en guerre contre un même tiers) ;
- **+8 par allié commun**, compté au plus 2 fois (traités d'alliance actifs) ;
- **−8 par région disputée entre eux** (souverain ≠ contrôleur), comptée au plus 3 fois ;
- **−20 en cas de guerre mutuelle**.

Les paramètres sont dans `diplomacy_rules.relations.interests_model`. Une paire sans contexte partagé reste exactement à 20 : aucune variation artificielle.

Le contexte (ennemis, alliés, régions disputées) est construit en une seule passe par tour.

Tests :
- `test_interests_derived_from_shared_context` remplace l'ancien `test_interests_not_artificially_varied`, conformément à la décision du directeur.
- `test_interests_fall_with_disputed_regions` est ajouté.

Validation : suite complète 344 réussis, 0 échec, UI validée, EXIT=0. Le chef de projet a validé.

Seul le traité universel (§12.3) utilise `interests` dans une décision.

### 12.3 Chantier traité universel (comportement modifié volontairement)

`DiplomaticAI.universal_factors` ajoute au score existant des facteurs de situation. **Le seuil d'acceptation reste à 25.** Les mêmes règles s'appliquent quel que soit le proposant, joueur compris. Paramètres : `diplomacy_rules.peace.universal_acceptance`.

| Facteur | Effet |
|---|---|
| Dépendance commerciale **réelle** | (dépendance − valeur initiale) × 0,1, uniquement au-dessus de la valeur initiale |
| Intérêts communs | (interests − 20) × 0,25 : favorable au-dessus de 20, défavorable en dessous |
| Alliance avec le proposant | +8 |
| Proposant en guerre contre un allié | −8 |
| Lassitude de guerre | (50 − soutien à la guerre) × 0,4, si le pays est en guerre |

La raison affichée pour une acceptation ou un refus est le facteur dominant.

**Écart corrigé pendant le développement.** Une première version comptait la dépendance brute. Sa valeur initiale de 10, qui ne correspond à aucun échange, ajoutait +1 à tous les États et faisait accepter les États « prudents » (24,6 → 25,6). C'était une hausse artificielle : elle a été écartée.

**Mesure au tour 0** (France proposante, aucune guerre) : tous les facteurs sont nuls, sauf l'alliance franco-russe réelle (+8 pour la Russie). Les décisions des autres États sont inchangées.

**Limite connue** : aucune expédition commerciale n'aboutit (bug (b), §12.1). Le facteur dépendance reste donc nul en pratique tant que le commerce n'est pas rééquilibré.

Aucun délai après un retrait, conformément à la décision du directeur.

Validation : test `test_universal_factors_work_both_ways_threshold_unchanged`. Suite complète : 345 réussis, 0 échec, UI validée, EXIT=0. Validé par le chef de projet.

### 12.4 Chantier HDI (formule révisée, seuil inchangé)

**Formule.** Dans `VictorySystem.hdi`, deux composantes varient désormais selon l'État :
- **Revenu** = 0,25 × urbanisation historique + 0,3 × modernisation industrielle.
  - L'urbanisation est la part urbaine des données de base, pondérée par la population et rapportée à 0,8.
  - La modernisation est (`industry_mult` des technologies − 1) / (2,0 − 1).
- **Institutions** = ½ confiance + ½ stabilité − ½ × (tensions au-delà de 25), − 0,1 en guerre.
  - Un terme de réputation est prévu, mais son poids est 0 (voir le calibrage ci-dessous).

**Ce qui ne change pas** : vie, éducation, alimentation, le seuil de 1,25, la durée de 6 mois et la médiane. Paramètres : `phase7_rules.victory.hdi.income_model` et `institutions_model`.

Classement au tour 0 : Royaume-Uni, Belgique, Allemagne et Pays-Bas en tête, Russie et Balkans en bas.

**Méthode de calibrage.** L'HDI n'influence aucune décision de la simulation. Une même trajectoire peut donc évaluer plusieurs variantes : la victoire y est neutralisée, puis rejouée hors simulation avec la vraie règle (seuil, durée, médiane, conditions minimales). Outil : `~/gs1914-m06/outils/hdi_sweep.gd`, non commité.

Le « joueur qui vise » est un proxy : il reprend l'économie, la politique et la diplomatie de l'IA, ne déclare jamais de guerre, et oriente sa recherche vers l'industrie et la science.

**Résultats :**

| Variante | IA seule (graines 1914 et 7) | Royaume-Uni qui vise | France qui vise |
|---|---|---|---|
| Urbanisation 0,5 (modernisation 0,3 ou 0,5, réputation 0 ou 0,1) | le Royaume-Uni IA **gagne** (T88 à T152) dans 5 cas sur 8 (réputation 0 à 0,1) | gagne en T73 à T109 | — |
| Urbanisation 0,25, modernisation 0,5, réputation 0,1 | max 1,249 | max 1,259 (sur un mois) | max 1,17 |
| **Urbanisation 0,25, modernisation 0,3, réputation 0 (retenue)** | **max 1,18–1,19** | max 1,18 | max 1,13 |
| Urbanisation 0,15 (4 variantes) | max 1,17–1,24 | max 1,15–1,24 | max 1,13–1,17 |

**Constat.** L'avance HDI culmine vers T100–T160, puis la médiane la rattrape par les technologies et la modernisation. Aucun réglage de poids ne donne « victoire seulement si on la vise, en 25 à 40 ans » :
- dès que le joueur peut gagner, l'IA structurellement dominante peut gagner aussi ;
- dès que l'IA ne gagne pas, le joueur qui vise ne gagne pas non plus.

**Décision du directeur** : pousser la variante sûre, puis concevoir une mécanique cumulative.

**Validation** : M06 19/19. Suite complète 346 réussis, 0 échec, UI validée, EXIT=0. Validé par le chef de projet. Campagnes de 480 tours avec le code final :

| Graine | Victoire | Ratio du meneur T120 / T240 / T360 / T480 | Checksum |
|---|---|---|---|
| 1914 | aucune | 1,102 / 1,125 / 1,107 / 1,110 | `957e8e37…` |
| 7 | aucune | 1,102 / 1,166 / 1,141 / 1,124 | `ae315b7c…` |
| 2026 | aucune | 1,114 / 1,162 / 1,128 / 1,119 | `435faf2e…` |

**Objectif non atteint à ce stade** : rien ne démontre encore qu'un pays qui vise la victoire HDI puisse l'obtenir. Le prochain chantier, une mécanique cumulative, en est l'objet.

### 12.5 Chantier capital de développement (victoire IDH atteignable si on la vise)

**Décision du directeur** : mécanique cumulative, proposée puis acceptée avant implémentation ; seuil 1,25, durée 6 mois et médiane inchangés.

**Constats de départ (mesurés)** :
- la décision `social_reform` coûtait 20 d'argent et 5 de stabilité, sans aucun effet positif ;
- aucune IA ne la prend : la personnalité « reformer » n'est attribuée à aucun des 22 États ;
- le frein réel est la stabilité (+0,5 par mois) : un joueur qui réforme dès que sa stabilité atteint 60 réforme tous les 10 mois, soit 47 fois en 480 tours. L'argent n'est pas limitant (≈ 290 000 en fin de campagne).

**Mécanique** (`politics.development_capital`, `phase7_rules.json`) :
- chaque réforme sociale réalisée ajoute 2 au capital de développement de l'État (plafond 100, sans usure) ;
- l'IDH reçoit `0,2 × capital / 100` en plus de la moyenne des cinq composantes ;
- **garde-fou** : 10 mois minimum entre deux réformes sociales. Sans lui, réforme + concession politique à chaque tour donnait une victoire au tour 45 (mesuré, France graine 1914). Avec lui, le même contournement gagne au tour 407 : plus aucun raccourci ;
- le champ est stocké dans l'état politique avec une valeur par défaut nulle ; les sauvegardes v10 sans ce champ se chargent avec un capital nul (test) ;
- l'interface montre le capital (page Politique) ainsi que le rapport à la médiane et les mois tenus (page Victoire).

**Campagnes réelles de 480 tours, victoire active, joueur qui réforme dès que sa stabilité atteint 60** :

| Joueur | Graine | Sans capital (lot 3) | Avec capital |
|---|---|---|---|
| Royaume-Uni | 7 | ratio max 1,09, pas de victoire | **victoire IDH au tour 307 (26 ans)** |
| France | 1914 | ratio max 1,03, pas de victoire | **victoire IDH au tour 417 (35 ans)** |
| France | 2026 | — | **victoire IDH au tour 416 (35 ans)** |
| France, contournement réforme + concession | 1914 | — | victoire au tour 407 (34 ans) ; confiance 0,3 |

**Parties sans joueur actif (IA seule, joueur passif)**, avec checksums identiques aux références du §12.4, ce qui prouve que rien ne change quand personne ne réforme :

| Graine | Victoire | Checksum |
|---|---|---|
| 1914 | aucune | `957e8e37…` (identique) |
| 7 | aucune | `ae315b7c…` (identique) |
| 2026 | aucune | `435faf2e…` (identique) |

**Limite connue, non traitée ici** : la concession politique répétée chaque mois fait monter la stabilité à 100 et descendre la confiance à 0,3, sans aucune crise. C'est un défaut d'équilibrage antérieur, à décider séparément.

**Validation** :
- tests M06 : 20/20 (nouveaux tests du capital, de la cadence et des sauvegardes v10) ;
- suite complète, exécutée sur vega puis sur cassiopée : 348 réussis, 0 échec, UI validée, UI bataille validée, UI R03 0 échec, EXIT=0 (le message « Parse JSON failed » existait déjà au lot 2) ;
- chef de projet : « À CORRIGER » à la première revue (rythme, sauvegardes, résultats réels), puis VALIDÉ après le délai de 10 mois et les mesures ci-dessus.

### 12.6 Lot 4 — économie recalibrée et commerce réel

**Décision du directeur** : recalibrer l'économie et réparer le commerce (choix « Recalibrer + commerce »).

**Diagnostic mesuré (graine 7, 60 tours, avant correction)** :
- Charbon, fer et grain sont à 0 dans les 22 États en permanence : 340 demandes d'achat, 340 échecs (« stock insuffisant chez l'exportateur »), aucune expédition.
- Le ravitaillement des armées demandait 0,0012 grain et 0,0004 charbon par soldat et par mois, soit environ 1 000 fois l'extraction mondiale (Allemagne : 3 600 grain demandés, 0,5 extrait).
- Le ratio de ravitaillement divisait des ressources par un nombre de soldats : il valait 0 pour toutes les armées. Toutes subissaient donc le malus de pénurie (−5 de moral), uniformément.
- Les gisements perdaient 2 % par mois, grain compris : le charbon mondial passait de 560 à 170 en 60 mois, et la sécurité alimentaire (calculée sur le grain) baissait partout.
- La réserve stratégique de l'IA cherchait les intrants sous les noms d'allocation français : elle valait toujours 5.
- Le bonus de +20 accordé aux partenaires liés par un traité lisait `kind` au lieu de `type` : il ne s'appliquait jamais.
- L'exportateur acceptait toute demande sans consulter son stock, et l'acheteur redemandait sans cesse au même partenaire.

**Corrections** (paramètres marqués PROPOSÉ dans `economy_rules.json`) :
- **Ressources :** grain et bois sont renouvelables. Les minerais s'épuisent à raison de 15 % du volume extrait.
- **Ravitaillement :** les besoins par soldat sont ramenés à l'échelle de la production (grain 3,4e-7, charbon 1,1e-7). Le ratio compare désormais ressources reçues et ressources demandées.
- **IA économique :**
  - la réserve traduit les catégories et inclut le ravitaillement de l'armée ;
  - l'IA ne sollicite qu'un producteur connu (gisement visible sur la carte), jamais un partenaire qui vient de refuser la même ressource ;
  - les commandes vont de 0,2 à 8 ;
  - le bonus de traité lit `type`.
- **Exportateur :** il vend au plus la moitié de son propre stock, plafond appliqué au **total** des demandes acceptées dans le tour (correctif demandé à la première revue du chef). Au-delà, il refuse sans contre-proposition.
- **Remplacement Phase V désactivé par règle.** Il n'avait jamais agi, faute de stocks. Réveillé par le recalibrage, il fait passer les réservistes à « incorporés » sans passer par le registre de mobilisation MIL-01, ce qui viole les invariants de conservation (13 tests en échec, mesuré). Le comportement antérieur est conservé ; son intégration à MIL-01 reste à décider par le directeur.

**Limites connues, non traitées** :
- Plusieurs petits États (péninsule ibérique, Scandinavie, Balkans) n'ont aucun itinéraire commercial : le réseau exige un droit de passage, et l'IA ne négocie pas de transit. Espagne et Serbie sont autarciques par personnalité.
- Leurs armées restent à 0,76 de ravitaillement, soit −2 de moral.
- Chaque achat accepté crée un accord commercial (comportement antérieur).

**Comparaison IA seule, 240 tours, avant (c5592ee) / après** (joueur passif, Monténégro) :

| Graine | Expéditions | Échecs | Ravitaillement moyen | Guerres / paix | Régions changées | Victoire |
|---|---|---|---|---|---|---|
| 1914 | 0 → 675 | 730 → 24 | 0 → 0,82 | 3/3 → 3/3 | 0 → 0 | aucune |
| 7 | 0 → 1 190 | 1 696 → 57 | 0 → 0,89 | 2/2 → 2/2 | 0 → 0 | aucune |
| 2026 | 0 → 687 | 794 → 27 | 0 → 0,81 | 3/3 → 3/3 | 0 → 0 | aucune |

Effectifs : identiques à moins de 70 soldats près pour les graines 7 et 2026. Graine 1914 : +2,3 % (13,81 M → 14,13 M), cause non établie (le remplacement est désactivé).

**Contrôles passifs de 480 tours (code final)**, sans aucune victoire. Ce sont les nouvelles références : le changement de comportement est voulu.

| Graine | Meneur IDH (ratio) | Expéditions | Empreinte |
|---|---|---|---|
| 1914 | Belgique (1,10) | 1 378 | `7531f71f…` |
| 7 | Belgique (1,08) | 2 277 | `54daec80…` |
| 2026 | Belgique (1,09) | 1 521 | `00ae3996…` |

**Victoire IDH visée (480 tours, capital de développement inchangé)** : toujours dans la cible de 25 à 40 ans, mais en haut de fourchette.

| Joueur | Graine | Avant lot 4 | Après lot 4 |
|---|---|---|---|
| Royaume-Uni | 7 | T307 (26 ans) | T460 (38 ans) |
| France | 1914 | T417 (35 ans) | T436 (36 ans) |
| France | 2026 | T416 (35 ans) | T456 (38 ans) |

**Validation** :
- tests M06 : 27/27 (7 nouveaux tests du lot 4, dont le plafond de vente cumulé) ;
- suite complète : 355 réussis, 0 échec, UI validée, UI bataille validée, UI R03 0 échec, EXIT=0 ;
- chef de projet : « À CORRIGER » (plafond de vente non cumulé), puis VALIDÉ après le correctif et les validations relancées.

### 12.7 Lot 5 — guidage du joueur (interface seule)

**Constat.** Le joueur n'avait aucun moyen de savoir comment gagner ni quoi faire chaque mois. L'interface comportait aussi des textes inexacts :
- « prototype » dans le titre de la fenêtre ;
- un renvoi à un document interne depuis le menu ;
- une page Industrie qui déclarait les priorités « sans effet de production mesurable », alors qu'`IndustrySystem` les applique ;
- des dictionnaires bruts sur la page Économie ;
- un statut de victoire affiché en anglais (« ongoing ») ;
- des décisions politiques présentées par leur identifiant interne (`social_reform`) ;
- une fin de mois qui comptait les ordres refusés sans en donner le motif.

**Réalisation.** Aucune règle, donnée ni système de simulation n'est modifié.
- `src/ui/player_guide.gd` (nouveau, lecture seule) :
  - **Objectifs** : les trois voies de victoire, chacune avec une progression bornée (contrôle / seuil ; rapport IDH / seuil ; acceptations / États requis), un état chiffré et des conseils tirés des systèmes réels. Pour l'IDH, ces conseils indiquent la composante la plus faible et son levier effectif, ainsi que le capital de développement et le délai de la prochaine réforme sociale. Pour le traité, ils indiquent l'état de la négociation ou le motif qui bloque une nouvelle proposition.
  - **« Ce mois-ci »** : bataille en cours, propositions en attente, réponse attendue au traité, crise intérieure, réforme sociale possible, déjà ordonnée ou faute de trésor, nombre d'ordres préparés.
  - **Aide de démarrage** : affichée à chaque nouvelle partie (pas au rechargement), et accessible ensuite par le bouton « Aide ».
- `game_ui.gd` :
  - la barre supérieure affiche « Objectifs : Militaire x % · IDH y % · Traité z % » ;
  - l'onglet Victoire ouvre sur les objectifs, avec des barres de progression ;
  - les décisions politiques sont libellées en français, avec leurs effets ; le bouton de réforme sociale est désactivé pendant le délai, avec le nombre de mois restants ;
  - la fin de mois donne le motif des deux premiers ordres refusés ;
  - les textes de l'Industrie et de l'Économie sont corrigés.
- `main.gd` : le titre de fenêtre et le texte du menu sont corrigés ; l'aide s'ouvre à chaque nouvelle partie.

**Validation** :
- nouveau test unitaire `test_player_guide_read_only_and_consistent` : empreinte de l'état inchangée après le calcul du guidage, progressions cohérentes avec `VictorySystem`, délai de réforme 0 → 10 → 7 → 0 confirmé par `apply_decision`, réforme mise en file signalée ;
- test de fumée R03 étendu (§10) : objectifs, statut traduit, barre supérieure, aide, titre, textes de l'Industrie et de l'Économie, libellé de la décision.
- revue du chef de projet : « À CORRIGER », car la liste du mois pouvait annoncer une réforme possible alors que le plafond de décisions du mois était atteint. Corrigé : elle compte désormais les décisions appliquées et en file, et déduit le trésor qu'elles engagent. Un test couvre ce cas (le moteur refuse effectivement la réforme). Verdict ensuite : VALIDÉ ;
- suite complète sur le code final : 356 réussis, 0 échec, UI validée, UI bataille validée, UI R03 0 échec, EXIT=0.

### 12.8 Lot 6 — décisions du directeur sur les points ouverts

**Décisions (13/12/2026)** :
1. traité universel à la majorité qualifiée : 80 % des autres États, dont toutes les grandes puissances ;
2. l'IA négocie le droit de passage faute d'itinéraire commercial ;
3. concession politique : délai entre deux concessions, et crise possible quand la confiance est trop basse ;
4. victoire IDH visée en 30 ans environ, en relevant le gain par réforme ; le seuil de 1,25 est inchangé ;
5. le remplacement économique des effectifs reste désactivé jusqu'à la partie test du directeur.

**Réalisation** :
- **Traité** — `PeaceSystem.universal_verdict`, avec la règle `diplomacy.peace.universal_signature` (`min_acceptance_share` 0,8, `great_powers_required` vrai) :
  - il faut 17 acceptations sur 21 ;
  - une seule grande puissance contre suffit à bloquer le traité ;
  - seuls les États acceptants signent ;
  - la condition des 90 % de régions détenues par les signataires est inchangée ;
  - la signature ne clôt que les guerres entre signataires ;
  - les critères d'acceptation de chaque État sont inchangés.
- **Concession** :
  - délai de 6 mois (`politics.decisions.cooldown_months`) ;
  - crise de « défiance envers les institutions » quand la confiance passe sous 25 (`crisis.trust_threshold`), levée quand elle remonte au-dessus.
  - L'interface grise le bouton de toute décision soumise à un délai.
- **Passage** : chaque besoin réel est suivi séparément. Quand l'un d'eux n'aboutit à aucune commande faute d'itinéraire, même si d'autres besoins ont été commandés dans le mois, l'IA demande un accord de passage (réciproque) à un voisin terrestre qui produit la ressource.
  - Le voisin répond selon ses règles habituelles.
  - Un refus n'est pas réitéré avant 12 tours, et il y a au plus une demande par mois.
  - Ces accords comptent dans la limite des alliances (2 par État).
- **Correctif mis au jour par le lot 6** : un exportateur ne vend plus que l'excédent au-delà de sa propre réserve, industrie et armée comprises. C'est la même réserve que pour ses propres achats ; la vue de l'IA reçoit `own_reserves`. Avant ce correctif, la Belgique vendait le charbon de son armée.
- **IDH** : `gain_per_social_reform` passe de 2 à 2,5.

**Mesures** :

Victoire IDH visée (480 tours). Les colonnes « Gain 2 » et « Gain 3 » sont des essais intermédiaires ; la dernière colonne correspond au code final, après le correctif du suivi par besoin :

| Joueur | Graine | Gain 2 | Gain 3 | **Gain 2,5 (final)** |
|---|---|---|---|---|
| Royaume-Uni | 7 | T460 | T246 | **T328 (27 ans)** |
| France | 1914 | T476 | T275 | **T318 (26,5 ans)** |
| France | 2026 | T471 | T300 | **T347 (29 ans)** |

Contrôles passifs de 480 tours (code final) : aucune victoire ; meneur IDH entre 1,07 et 1,10 fois la médiane ; aucune région n'a changé de mains ; aucune crise de défiance chez l'IA. Ce sont les nouvelles empreintes de référence :

| Graine | Empreinte |
|---|---|
| 1914 | `5ea052e4…` |
| 7 | `04e33850…` |
| 2026 | `419a8b2a…` |

IA seule, 240 tours, avant le lot 6 (cf7ea00) → après (code final) :

| Graine | Expéditions | Guerres | Passages actifs | Ravitaillement moyen | Ravitaillement des petits États |
|---|---|---|---|---|---|
| 1914 | 675 → 605 | 3 → 3 | 0 → 2 | 0,823 → 0,763 | 0,782 → 0,756 |
| 7 | 1 177 → 1 301 | 2 → 2 | 0 → 3 | 0,890 → 0,899 | 0,800 → 0,770 |
| 2026 | 687 → 944 | 3 → 3 | 0 → 4 | 0,809 → 0,817 | 0,775 → 0,756 |

Aucune région n'a changé de mains dans les trois graines.

Sur 24 tours (graine 1914), on compte 25 demandes de passage, dont 13 acceptées ; les demandes d'achat passent de 42 à 164 et les expéditions de 9 à 33.

**Limites constatées** :
- Les petits États ont désormais des itinéraires : la Suisse, le Luxembourg et les Pays-Bas importent du charbon. Leur ravitaillement militaire ne progresse pourtant pas, car le charbon manque globalement et presque tous restaient à 0,756 avant le lot 6.
- Diagnostic sur une version intermédiaire (graine 1914) : la Belgique, qui seule avait du charbon et un ravitaillement de 1,0, l'a vendu ou consommé (le fer importé relance son industrie). C'est ce qui a conduit au correctif de la réserve de l'exportateur.
- Les accords de passage occupent des places d'alliance : 15 propositions d'alliance en 24 tours, contre 21 auparavant.
- Graine 1914 : moins d'expéditions (675 → 605) et un ravitaillement moyen plus bas (0,823 → 0,763). Les exportateurs gardent désormais leur réserve, et le charbon est rare. La cause précise n'est pas établie.
- Des mesures intermédiaires, prises avant le correctif du suivi par besoin, montraient une guerre de plus dans deux graines ; ce n'est plus le cas avec le code final.
- Le test de restauration 01 « propositions bornées » distingue désormais le bruit diplomatique (toujours < 150) des demandes d'achat, bornées par leur propre règle.
