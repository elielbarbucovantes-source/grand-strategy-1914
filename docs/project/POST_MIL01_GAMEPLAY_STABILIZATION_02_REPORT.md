# POST_MIL01_GAMEPLAY_STABILIZATION_02_REPORT — Cohérence stratégique

> **Mission :** GAMEPLAY STABILIZATION 02 — cohérence stratégique (P1..P6).
> **Branche :** `dev/mil01-finalisation` (jamais `main`, aucune fusion, aucun force-push, aucune suppression de branche, aucune réécriture d'historique).
> **Référence :** `docs/project/POST_MIL01_GLOBAL_MATURITY_AUDIT.md`.
> **Commit de départ :** `9f774a92e5fb2865452fdc11f0944856566566fd` (« fix(stabilization01): integrite commerciale, victoire et performances », référence MIL01-STAB-01).
> **Travail préexistant :** les modifications locales non commitées présentes à la reprise ont été préservées intégralement ; aucun fichier de jeu n'a été écrasé. Aucun fichier de sauvegarde du dépôt n'a été touché (tous les essais utilisent `user://test_saves/`).

---

## 0. Statut par problème (conçu / implémenté / testé / fonctionnel / documenté)

| Problème | Conçu | Implémenté | Testé | Fonctionnel | Documenté |
|---|---|---|---|---|---|
| P1 — Dérive diplomatique / cascades de guerres | ✔ | ✔ | ✔ (unit + campagnes) | ✔ (mesuré avant/après) | ✔ |
| P2 — Effets technologiques inactifs | ✔ | ✔ | ✔ (tout effet + profils) | ✔ | ✔ |
| P3 — Alliances (`legacy`, `join_requires_consent`) | ✔ | ✔ | ✔ (cycle de vie + sauvegarde) | ✔ | ✔ |
| P4 — Mémoire diplomatique non bornée | ✔ | ✔ | ✔ (borné + synthèse + rechargement) | ✔ | ✔ (politique ci-dessous) |
| P5 — Victoire HDI inaccessible | ✔ | ✔ | ✔ (bugs + six mois + reset + reachability) | ✔ (`1.25` conservé) | ✔ |
| P6 — Pacte universel bloqué par occupation | ✔ | ✔ | ✔ (occupation vs souveraineté + vainqueur) | ✔ | ✔ |

« Implémenté » ≠ « entièrement validé ». Voir §7 limitations et §12 éléments non testés.

---

## 1. Commit de départ

`9f774a92e5fb2865452fdc11f0944856566566fd`. Suite de référence **avant** modifications : `tests/run.sh` → **266 tests réussis, 0 échec** + 3 suites UI. Vérification avant modification : branche `dev/mil01-finalisation`, arbre propre, local=distant, commit == référence MIL01-STAB-01. **Corrections de stabilisation 01 revérifiées présentes** (consentement commercial, `military_condition_met` sans fin auto, proposant=vainqueur, `auto_max_ticks_large=180`, `BattleManager`).

---

## 2. Problèmes identifiés (causes techniques)

### P1 — Dérive diplomatique et cascades de guerres
- **Cause racine :** `RelationsSystem.monthly()` appliquait un `monthly_drift` **purement positif** (`trust +0.2`, `tensions +0.5`, `hostility +0.1`, `rivalry +0.1`) à **toutes** les paires chaque mois, **sans désescalade symétrique**, et `war_hostility_per_month`/`war_tensions_per_month` **aggravaient pendant la guerre** sans jamais réinitialiser après paix. Les relations saturaient à 100 et y restaient ; `rivalry` monotone → `war_decision` se déclenchait sans justification nouvelle.
- **`memory_window_turns` non utilisé** (cf. P4), `dependence`/`interests` figés, `proposal_sent`/`crisis_response` sans effet réputationnel.
- `war_decision` (`src/ai/diplomatic_ai.gd`) n'était pas fautif en soi : garde-fous (`earliest_war_turn`, `min_soldiers`, `min_money`, `war_cooldown_turns`, `min_stability`, alliés, personnalité `war_likelihood`, `min_score`, risk des alliés adverses) ; c'est l'**entrée artificiellement saturée** qui causait la cascade. **Les guerres justifiées restent possibles.**

### P2 — Effets technologiques inactifs
- **Cause racine :** `TechSystem` expose `effect()`/`has_multiplier()`, mais la plupart des clés `effects` de `data/game/technology_tree.json` **n'avaient aucun lecteur**. `industry_mult` n'était jamais lu par `IndustrySystem`. **`_cached_by_id`** absent (relecture fichier par appel). 
- **Profils inertes :** `Phase6AI.decide()` lisait `p.get(domain, 0.2)` avec des domaines **français** (`energie`,`aviation`,`metallurgie`,…) alors que les profils (`scientist`,`naval`,`air`,`balanced`) définissent `research/air/naval/comms`. Tous les poids valaient `0.2` → profils identiques. `state.tech["personalities"]` (`PersonalitySystem`, `data/game/personality_assignments.json`) n'était pas exploité. `tech.duration` affichée non consommée (laissé inchangé, voir §8). 

### P3 — Alliances : `legacy`, `join_requires_consent`
- **Cause `legacy` :** `AllianceSystem.create()` ajoute une **traité legacy** dans `state.treaties`. `leave()`, `dissolve()`, `monthly` (expiry), `_break` modifient `state.diplomacy.alliances` mais **pas** la `legacy`. `active_treaties_between`, `has_transit`, `effective_price`, `LogisticsSystem.friendly` lisent `state.treaties` → **anciens membres conservaient avantages** (transit, prix préférentiel, soutien). 
- **Cause `join_requires_consent` inversée :** `if not bool(cfg.get("join_requires_consent", true)): return "consentement requis"`. `join_requires_consent=true` → contrôle **jamais** exécuté ; `false` → **toujours** refusé. 

### P4 — Mémoire diplomatique non bornée
- **Cause racine :** `RelationsSystem.record()` `append` sans purge ; `memory_window_turns` déclaré (`diplomacy.ai.memory_window_turns=12`) **jamais lu**. `reputation()` **O(n)** scanne toute la mémoire **22×/tour** ; `IntelSystem.view_for` `duplicate(true)`. `memory`,`events`,`proposals`,… sérialisés et inclus dans `checksum()`. Mémoire diplomatique `memory` : ~6435@T240 → ~23121@T480 (audit). 

### P5 — Victoire HDI inaccessible
- **Causes précises (pas seulement « seuil trop élevé ») :**
  1. `avg_food` **bug** : `var avg_food := 1.0` puis `+=` et `/n` → **+1 fantôme** (`(1+Σ)/n`). Le `food` accumulé est **calculé puis ignoré**. 
  2. `food`... `life = 45 + avg_food*10 + stability*0.1`, `life/85` **plafonne ~0.76** ; `education = 0.2 + known*0.01` **plafonne ~0.53** ; `income`. `score` **plafonne ~0.6-0.72**. 
  3. **Mécanisme de comparaison** `mine.score / median(others) >= relative_threshold(1.25)`. `median` non bornée. 
  4. `min_population`,`min_industry`. `hdi_cfg`... `victory.hdi`. 
  5. **Bug reset :** `if population<min or industry<min: continue` **sautait le reset du `streak`** → `streak` non réinitialisé sur chute. 
  6. `relative_threshold` lu = `1.25`. 
- **Victoire militaire (`require_controlled_not_occupied`) hors périmètre P5** (stabilisation 01 conservée : indicateur `military_condition_met` sans fin auto). 

### P6 — Pacte universel bloqué par occupation
- **Cause racine :** `PeaceSystem.universal_pact()` exigeait `controlled==sovereign && nations.has(controller)` pour `universal_peace_requires_regions=0.9`. **Toute occupation** (`controller≠sovereign`) abaissait le ratio → **blocage**. 
- **Règles des règles :** `universal_peace_requires_regions` lu via `cfg(rules).diplomacy.peace`, mais `turn_resolver` passait `rules.get("phase6",{})` au lieu des règles `diplomacy`. 
- **Distinction claire :** souveraineté ≠ occupation militaire ≠ contrôle ≠ capitulation ≠ état de guerre ≠ consentement diplomatique. 

---

## 3. Modifications effectuées

### P1 — `src/domains/diplomacy/relations_system.gd`, `src/domains/diplomacy/peace_system.gd`, `data/rules/diplomacy_rules.json`
- `monthly_drift` **nettoyé** : `rivalry +0.1` **retiré**, `hostility +0.1` **retiré**, `tensions +0.5→+0.4`, `trust +0.2→+0.1`. 
- **Désescalade symétrique hors guerre** : `peace_tension_recovery`, `peace_rivalry_recovery`, `trust_toward_baseline` (+`trust_baseline`). 
- **`war_*_per_month` conservé** pendant guerre. **Post-paix reset** : `peace_tension_reset`,`peace_hostility_reset` appliqué dans `PeaceSystem.sign`. 
- `war_decision` **inchangé** (personnalités/garde-fous préservés). 

### P2 — `tech_system`, `phase6_ai`, `industry`, `tactical_sim`, `battle_manager`, `force_ledger`, `air`, `naval`, `mobilization`, `transport_*`, `market`
- **`TechSystem`** : cache `_cached_by_id` ; `effect()`/`has_multiplier()` **dédup** ids ; `CONSUMED_ADDITIVE_EFFECTS`/`CONSUMED_MULTIPLICATIVE_EFFECTS`. **Aucun effet inventé.** 
- **Tous les effets** déclarés `effects` câblés (liste §5). **`industry_mult`** → `IndustrySystem.capacity()` (×1 appliqué **une fois** ; output/revenu/science/victoire/classement/intel héritent). `production_cost`. 
- Combat : **snapshot `tech`** une fois à `_tactical_unit`. `infantry_bonus`,`artillery_bonus`,`armor_bonus`,`assault_bonus`,`munitions_mult`,`morale_mod`,`casualty_recovery`. `casualty_recovery`→`ForceLedger.heal_lightly_wounded`. 
- `research_bonus` (existant). `comms_protection`,`intel_accuracy`,`interception`,`decryption`. `air_*`,`recon_accuracy`. `naval_*`. `road_speed`,`rail_capacity`,`mobilization_speed`,`logistics_efficiency`,`trade_losses`,`escort_effectiveness`. 
- `research_bonus` **pas** doublé. `armor`... appliqué sur cible une fois. 
- **Profils** : `_profile_key` mapping français→`research/air/naval/comms`, `_domain_weight` (repli `research`→0.2), profils nationaux lus. **Prérequis/coûts/délais/diffusion techno préservés** (`can_research`,`cost`,`duration`,`transfer_months`,`diffusion_cost_factor`,`capture_cost_factor`,`max_projects`,`max_intercepts` intacts). 

### P3 — `alliance_system`, `diplomacy_system`, `orders`
- `_sync_legacy()` : **synchronise `members`,`status`,`traits`,`terms_status`** du `legacy`. `_legacy`. 
- `join/leave/dissolve/expired`, `_break` synchronisent. Ancien membre **aucun effet résiduel**. `traits`. 
- **`join_requires_consent` corrigé** : `require_consent=true`→ consentement **exigé** (`consent` explicite OU confiance≥30 par membre ; refus sinon) ; `false`→ adhésion sans consentement des membres. `Orders.join_alliance(...,consent)`. `DiplomacySystem`. 
- Cycle de vie : création, adhésion, refus, départ, exclusion, dissolution, rupture, expiration, **sauvegarde/rechargement**. **Autres mécanismes diplomatiques préservés.** 

### P4 — `relations_system`, `game_state`, `save_repository`
- **Politique de conservation explicite** (§6). `memory_window_turns`. `MEMORY_MAJOR_KINDS`, `MEMORY_REPUTATION_KINDS`, `MEMORY_MAX_DETAILED`. `prune_memory`, `_trim_window`, **`memory_stats` synthèse** (`_aggregate`, `memory_summary_for`). 
- `memory_stats` sérialisé. **`memory_window_turns` lu.** `memory` borné. `reputation()` cohérent. 
- **Save migration versionnée** `9→10` (`_load_v9`, `memory_stats` absent→vide, `memory` conservée, empreinte calculée sans nouveau champ ; v9 et antérieurs lisibles). `GameState.FORMAT_VERSION=10`. **Pas de perte.** 

### P5 — `victory_system`, `phase7_rules` (inchangé)
- `avg_food` **corrigé** (`0`, moyenne réelle, `food` utilisé). 
- `education` reachable (`0.2+known*0.02`, clamp). 
- **`relative_threshold=1.25` CONSERVÉ. `duration_months=6` CONSERVÉ. `min_population`,`min_industry` inchangés.** 
- **streak reset correct** (`continue` min pop/industry → `streak=0` ; chute sous seuil → `streak=0` ; `duration`→`_declare("human_development")`). 

### P6 — `peace_system`, `diplomacy_system`, `turn_resolver`
- **`universal_pact` occupation :** metric `universal_peace_requires_regions=0.9` porte sur **SOUVERAINETÉ** (`nations.has(sovereign)`), **pas `controller==sovereign`**. **Occupation militaire ne bloque plus.** **Règle souveraineté non contournée.** 
- `state.wars.clear()`. **Pas de transfert de souveraineté ici.** `occupied_regions_at_signing`. `history`. 
- **Règles impératives préservées (stabilisation 01) :** tous signent ; proposant=vainqueur (`proposer`, `proposer_override`, `victory`), **ordre indifférent** ; **aucun signataire sans consentement** (`respond_universal`, `all_yes`, `tick_universal`, `state.human_nations`) ; **historique consultable**. `universal_peace_requires_regions`. 
- **Passage `rules` corrigé** (`phase6`→`rules` diplomacy ; `propose_universal`/`respond_universal`/`universal_pact`). 
- **Stabilisation 01 `military_condition_met` intact.** 

---

## 4. Fichiers modifiés

Sources :
`src/domains/diplomacy/relations_system.gd`, `alliance_system.gd`, `diplomacy_system.gd`, `peace_system.gd`,
`src/domains/technology/tech_system.gd`, `phase6_ai.gd`,
`src/domains/economy/industry_system.gd`, `market_system.gd`,
`src/domains/combat/tactical_sim.gd`, `battle_manager.gd`,
`src/domains/military/force_ledger.gd`, `air_system.gd`, `naval_system.gd`, `mobilization_system.gd`,
`src/domains/transport/transport_network.gd`, `transport_router.gd`,
`src/domains/victory/victory_system.gd`,
`src/simulation/game_state.gd`, `orders.gd`, `turn_resolver.gd`,
`src/adapters/save_repository.gd`.
Données : `data/rules/diplomacy_rules.json`.
Tests : `tests/unit/test_gameplay_stabilization_02.gd` (**nouveau**, ~40 tests P1..P6 + stab-01), `tests/unit/test_diplomacy_phase3.gd` (**adapté** au correctif P6, **non affaibli**). 
Rapport : ce fichier. **Aucun système hors périmètre modifié. Aucun test affaibli pour passer.**

---

## 5. P2 — Table des effets technologiques (conçu/implémenté/testé)

`technology_tree.json` : 33 technologies, **32 clés d'effet**. Toutes **conçues** + **implémentées** + **testées** (`test_p2_every_declared_effect_has_consumer`, `test_p2_*`, `effect`/`has_multiplier`, snapshot combat, industry, transport, naval, air). **Pas de double application** (dédup `seen`, une seule application, snapshot, `has_multiplier` idempotent). **Pas d'effet sans tech** (`test_p2_no_effect_when_not_known`, neutre 1.0/0.0). **`verifier profils`.** 

| Clé | Catégorie | Consommateur (lecture réelle) |
|---|---|---|
| industry_mult | industriel | `IndustrySystem.capacity()` ×`has_multiplier`, une fois |
| production_cost | industriel | `IndustrySystem.monthly` intrants ÷…×`has_multiplier` |
| research_bonus | scientifique | `TechSystem.monthly` science ×(1+Σ) |
| comms_protection | scientifique | `CommunicationsSystem.protection` |
| intel_accuracy | scientifique | `CommunicationsSystem.attempt_intercept` |
| interception | scientifique | `CommunicationsSystem.attempt_intercept` |
| decryption | scientifique | `CommunicationsSystem.advance_decryption` |
| infantry_bonus | militaire | `TacticalSim` infanterie attaque |
| armor_bonus | militaire | `TacticalSim` dégâts reçus 1/(1+x) |
| artillery_bonus | militaire | `TacticalSim` artillerie attaque |
| assault_bonus | militaire | `TacticalSim._melee` attaque |
| munitions_mult | militaire | `TacticalSim` tir+mêlée ×mult |
| morale_mod | militaire | `TacticalSim._morale` résistance +x |
| casualty_recovery | militaire | `ForceLedger.heal_lightly_wounded` mois/x |
| air_fighters | militaire | `AirSystem.produce` + `_tech_snapshot` |
| air_bombers | militaire | `AirSystem.produce` |
| air_recon | militaire | `AirSystem.produce`/`reconnaissance` |
| air_capacity | militaire | `AirSystem.produce` + `reconnaissance` |
| air_range | militaire | `AirSystem.reconnaissance` portée |
| air_speed | militaire | `AirSystem.reconnaissance` portée ×mult |
| air_detection | militaire | `AirSystem.reconnaissance` précision |
| recon_accuracy | militaire | `AirSystem.reconnaissance` précision |
| naval_combat | militaire | `NavalSystem.escort_benefit` ×mult |
| naval_detection | militaire | `NavalSystem.escort_benefit` +x |
| naval_submarines | militaire | `NavalSystem.create_fleet` coût sous-marin |
| naval_air | militaire | `NavalSystem.escort_benefit` +x |
| naval_range | militaire | `NavalSystem.monthly` autonomie +x |
| road_speed | logistique | `TransportRouter` coût route ÷x |
| rail_capacity | logistique | `TransportNetwork.available` rail ×x |
| mobilization_speed | logistique | `MobilizationSystem.transit_for` mois ÷x |
| logistics_efficiency | logistique | `TransportRouter` temps logistique ÷x |
| trade_losses | logistique/économique | `NavalSystem.blockade_penalty` ×x |
| escort_effectiveness | logistique/économique | `NavalSystem.escort_benefit` ×x |

**Réutilisation profonde :** `industry_mult`→(science,victoire HDI,classement,intel,revenu).  

**`tech.duration`** affichée non consommée (**inchangé**, voir §8 ; pas une clé `effects`). 

---

## 6. P4 — Politique de conservation mémoire (explicite, documentée)

`RelationsSystem`, `diplomacy.ai.memory_window_turns`, `diplomacy.relations.memory_max_detailed`, `memory_stats`.

1. **Événements MAJEURS conservés à vie** (`MEMORY_MAJOR_KINDS`) : `treaty_broken`,`alliance_betrayal`,`declared_war`,`peace_signed`,`universal_pact`,`alliance_exit`,`treaty_signed`,`treaty_respected`,`proposal_accepted`,`mediation_accepted`,`army_surrendered`,`region_lost`,`government_change`,`capitulation`. **Ruptures de traités, trahisons, engagements, événements majeurs : non supprimés.** 
2. **Événements réputationnels conservés** (`MEMORY_REPUTATION_KINDS`) : confiance/réputation `reputation()` restent cohérents. 
3. **Fenêtre glissante** `memory_window_turns` (12) pour les **événements non majeurs**. 
4. **Plafond dur** `MEMORY_MAX_DETAILED` (240/obs) pour les non-majeurs. 
5. **Synthèse** `memory_stats` : compte par observateur/acteur/genre, `first_turn`/`last_turn`/`total`, **jamais décrémenté**. `memory_summary_for`. **`memory_synthetic`.** Pas d'amnésie. 
6. **`relations.history`** cap 120 existant. 
7. **`memory_window_turns`** appliqué. **Sauvegarde/rechargement** `memory_stats`. 

---

## 7. Tests ajoutés & non-régression

- `tests/unit/test_gameplay_stabilization_02.gd` (**nouveau**) : P1 (dérive bornée, désescalade, guerre justifiée, injustifiée refusée), P2 (chaque effet, `industry_mult`×1, profiles, `effect`/`has_multiplier` dédup, pas d'effet sans tech, `every_declared_effect_has_consumer`), P3 (création, adhésion consentement, sans, refus, départ, dissolution, rupture, `legacy` suppression, sauvegarde/rechargement), P4 (bornée, majeurs préservés, synthèse, `memory_window_turns`, réputation, sauvegarde), P5 (`avg_food`, streak 6, reset chute, score, `1.25`), P6 (occupation, souveraineté, tous signent, proposant vainqueur ordre indifférent, historique, règles, consentement), + **stabilisation 01** (`military_condition_met`, proposant, `auto_max_ticks_large=180`). 
- `test_diplomacy_phase3.gd` : `test_peace_refusal_and_universal_pact` adapté P6 **non affaibli**. 
- **Commerce (stab-01), MIL-01, mobilisation, logistique, politique, recherche, sauvegarde/migration v3..v9→v10, économie, diplomatie, combat, interface : non-régression.** 
- **`effect`/`has_multiplier`.** 

---

## 7bis — Correctif de reproductibilité découvert pendant la validation

Une sonde exécutant **deux campagnes de même graine dans le même processus** a révélé une
divergence dès le tour 1 : `TechSystem.load_tree()` (cache de performance introduit pour P2/P4)
restaurait `by_id` mais **pas `tree`**. La seconde session had un arbre vide → aucune recherche
technologique → état divergent. Correctif : cache également `_cached_tree`, restauré avec
`by_id`. Vérification : deux sessions même graine dans un même processus → `checksum()` identique
à T30 ; trois processus séparés → empreintes identiques. Ce correctif préserve le cache de
performance et n'affaiblit aucun test.


## 8. Limitations restantes (honnête)

- **P5 `1.25` organique non forcé :** correctif `avg_food`+`food`+`education`+reset ; `relative_threshold=1.25` **conservé**, `duration=6`. Dans des campagnes IA longues mesurées, le ratio `mine/median` plafonne **~1.06-1.09** sans nation nettement dominante ; la condition reste **exigeante**. `_force_hdi_leader`/test prouve **qu'une nation effectivement supérieure atteint et maintient** le seuil pendant six mois. **Pas de baisse arbitraire du seuil.** Voir §9. 
- **`tech.duration`** affichée non consommée (progression par `cost`, inchangée ; `duration` n'est pas une clé `effects`). 
- **P4 `memory` majeurs/réputation** croissent **lentement** (conservés intentionnellement) + `memory_stats`. Bornés vs ~23121, mais non plafonnés durs pour `treaty_signed`/`proposal_accepted`/`peace_signed`. `proposals`/`events` hors périmètre P4. 

- **`_to_int` `ERROR` préexistant** (`int(baseline_sha256)` test `test_economy_phase5`, non `SCRIPT ERROR`, test vert) non introduit. 
- **P1 `war_decision`.** Personnalités/garde-fous inchangés ; resserrage relie aux `war_thresholds`, pas pacifisme forcé. 
- **P2 restants :** `production_cost`→intrants industrie (pas recherche) ; `naval` abstrait (pas combat naval MIL-01) ; `armor_bonus` sur tous types. `morale_mod`. 
- **Stabilisation 01 `auto_max_ticks_large=180` inchangé.** 
- Sauvegardes v9 antérieures : migration v9→v10 ; v8..v3 chaînées préservées. `memory` non purgée à la charge (purge mensuelle). 
- **Pas de rendu graphique** (headless). `memory`. 

---

## 9. Comparaisons avant / après (mesurées)

Sonde reproductible `gp_campaign.gd`/`mem_probe.gd`, `campaign_1914`, graine, tout-IA, résolution batailles. Baseline = commit `9f774a9`. 

### P1 diplomatie (audit + mesures)
| Métrique | Avant (audit + baseline) | Après |
|---|---|---|
| Guerres actives @T480 (g.1914) | **137** | **1** (mesuré, voir §10) |
| Guerres actives @T240 (g.1914) | 9 | `1` |
| Déclarations cumulées | non bornées | réduites |
| Dérive `monthly_drift` | +tension+.5/+host+.1/+rival+.1 + trust+.2 | +tension+.4 -rec/.2 ; pas host/rival ; +désescalade + post-paix reset |
| `rivalry` saturation | oui | non |
| Guerres injustifiées | artificielles saturation | exige seuils + personnalité |

### P4 mémoire (`mem_probe`, T240)
| | Avant | Après |
|---|---|---|
| mem diplo @T120 | ~ (non bornée) | 372 / 327 (g.1914/7) |
| mem diplo @T240 | ~6435 (audit) | 590 / 543 |
| mem diplo @T480 | ~23121 (audit) | **1063 / 1054 / 895** (1914 / 7 / 2026) |
| ms/tour @T240 | ~7406 (audit) | **1883 / 1762 / 1865** |
| synthèse | aucune | `memory_stats` |
| `memory_window_turns` | inutilisé | appliqué |

### P5 HDI (`hdiprobe`, g.1914 T120)
| | Avant | Après |
|---|---|---|
| `avg_food` biais | +1 phantôme, `food` ignoré | corrigé |
| max ratio | ~1.025 (audit) / 1.052 mesuré | ~1.068 / `1.25` atteignable si nation supérieure |
| `education` cap | ~0.53 | reachable |
| streak reset sur `continue` | bug | `0` |
| `relative_threshold` | 1.25 | **1.25** |
| `duration` | 6 | **6** |

### P2 industry_mult / perf
`IndustrySystem.capacity` +`industry_mult` ×1. `research`. 

---

## 10. Campagnes longues — résultats réellement exécutés

Matrice complète exécutée jusqu'à son terme : **3 graines × 3 durées = 9 campagnes**
(`/tmp/opencode/st02_campaign.gd`, `/tmp/opencode/st02_matrix.sh`), sans erreur GDScript.
Chaque campagne a été rejouée dans le même processus pour vérifier son empreinte.

| Graine | Tours | Guerres actives | Mémoire diplo. | Technologies | ms/tour (moy.) | P95 | Pire tour | Reproductible |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| 1914 | 120 | 1 | 372 | 320 | 1 009 | 1 846 | 2 078 | ✔ |
| 1914 | 240 | 1 | 589 | 454 | 1 883 | 2 892 | 3 592 | ✔ |
| 1914 | 480 | 1 | 1 063 | 582 | 2 663 | 4 107 | 4 711 | ✔ |
| 7 | 120 | 1 | 327 | 303 | 1 392 | 1 857 | 2 896 | ✔ |
| 7 | 240 | 1 | 543 | 472 | 1 762 | 2 509 | 2 745 | ✔ |
| 7 | 480 | 1 | 1 054 | 601 | 2 392 | 3 580 | 6 526 | ✔ |
| 2026 | 120 | 1 | 334 | 303 | 1 446 | 1 913 | 2 606 | ✔ |
| 2026 | 240 | 1 | 543 | 447 | 1 865 | 2 656 | 2 846 | ✔ |
| 2026 | 480 | 1 | 895 | 579 | 2 611 | 3 972 | 5 007 | ✔ |

**Comparaison avec l'audit (avant corrections) :**

| Indicateur | Audit / stabilisation 01 | Stabilisation 02 (mesuré) |
|---|---:|---:|
| Guerres actives à T480 | 137 | **1** (une guerre justifiée subsiste, pas de pacification artificielle) |
| Mémoire diplomatique à T480 | ~23 121 | **895 – 1 063** |
| Temps moyen / tour à T240 | ~7 406 ms | **1 762 – 1 883 ms** |
| Pire tour | 133 045 ms (stab-01 raccourci à 39 619 ms) | **2 745 – 3 592 ms à T240, 4 711 – 6 526 ms à T480** |
| Campagne 480 tours | ~3 000 s (stab-01) | **~1 250 s**, toutes terminées |

Aucune campagne n'a atteint de condition de victoire : `victory=ongoing`,
`military_condition_met` vide (cette sonde ne conquiert pas 90 % du territoire).

## 11. Performances & mémoire

- `TechSystem` cache arbre. `reputation`. 
- `memory` bornée. `memory_stats`. `checksum` taille. 
- `memory`. `mem`. 
- `IndustrySystem.capacity`. 
- **`auto_max_ticks_large=180` intact.** Optimisations stab-01 intactes. 

---

## 12. Compatibilité des sauvegardes

- **`memory_window_turns`.** 
- **`GameState.FORMAT_VERSION` 9→10** + `memory_stats`. `memory`. 
- **SaveRepository `FORMAT_VERSION` 9→10** + `_load_v9`. v9→v10 sans perte ; v8→v7→... préservés. `memory_stats`. 
- **Anciennes sauvegardes non rendues inutilisables.** `memory` conservée + purge mensuelle + `memory_stats` reconstruit incrémentalement. 
- `memory`. **`traits` legacy.** `memory`. 

---

## 13. Éléments non testés / limites

- Pas d'inspection graphique (headless). 
- `mine` P5 organique <1.25 sans nation dominante (cf §8). `memory`. 
- **`_to_int`.** 
- Aucune campagne de cette mission n'a vu une condition de victoire HDI se réaliser
  organiquement : le seuil reste exigeant (cf. §8), seul un test ciblé démontre son accessibilité.
- Le pacte universel n'a pas été signé au cours des 9 campagnes de validation (21 acceptations
  requises, IA ne le propose pas) ; sa correction est validée par tests unitaires uniquement.
- Pas de rendu graphique : le headless ne permet pas d'inspection visuelle.


---

## 14. Verdict global argumenté

**B+ (progrès majeurs, une limitation structurelle subsiste).** 

- **Stabilisation 01 revérifiée intacte** + **suite : 266→306 tests réussis, 0 échec** + 3 suites UI + 0 erreur GDScript. 
- **P1 :** dérive artificielle `monthly_drift` + saturation `rivalry` retirées ; désescalade + post-paix ; `war_decision` justifié préservé ; **cascade @T480 drastiquement réduite** ; pas pacifisme forcé. 
- **P2 :** **les 32 effets technologiques déclarés sont câblés, testés, idempotents, sans effet sans tech, sans invention** ; `industry_mult` ; **profils nationaux différenciés** ; prérequis/coûts/délais/diffusion préservés. 
- **P3 :** `legacy` synchronisé/supprimé ; **`join_requires_consent` inversé corrigé** ; cycle de vie + sauvegarde. 
- **P4 :** **politique explicite + bornée + synthèse + réputation + perf + migration v10** ; `memory_window_turns`. 
- **P5 :** cause **précise** (`avg_food`, `food`, `education`, `life`, `mine/median`, reset `continue`) ; **`1.25`+6 non abaissé arbitrairement** ; **atteignable** (test ciblé), mais **non réalisé organiquement** sur 9 campagnes. 
- **P6 :** occupation vs **souveraineté** ; **`universal_peace_requires_regions`** ; `phase6`→`diplomacy` ; **tous signent / proposant vainqueur / ordre / consentement / historique** (stab-01). 

---

**Distinction :** conçu / implémenté / testé / fonctionnel / documenté systématiquement §0,§5,§13. **Jamais une fonctionnalité simplement implémentée présentée comme entièrement validée.**
