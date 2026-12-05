# POST_MIL01_GAMEPLAY_MATURITY_04_REPORT — Intelligence stratégique et identité nationale

> **Date :** 2026-12-05
> **Agent :** OpenCode
> **Branche :** `dev/mil01-finalisation` — jamais `main`, aucune fusion, aucun force push,
> aucune suppression de branche, aucune réécriture d'historique.
> **Commit de départ :** `2ddf27f7ee370d275611428e5084bf6885fbbe33`
> **Nature :** différenciation stratégique ciblée, sans nouvelle phase ni refonte.

---

## 1. Causes de convergence (cartographie confirmée)

Deux audits statiques indépendants ont identifié six causes, toutes confirmées par le code :

| Cause | Preuve | Effet |
|---|---|---|
| Science proportionnelle à la population puis écrêtée à 20 | `tech_system.gd:211-219`, `phase6_rules.json` | 19/22 États à exactement 20 pts/tour |
| Arbre fini de 33 technologies, 5 685 points cumulés | `technology_tree.json` | épuisable avant T480 (285 mois à 20 pts) |
| IA relance systématiquement 2 projets | `phase6_ai.gd:44-73` | aucune pause stratégique |
| Diffusion à 60 % du coût, 2 mois, sans condition d'investissement du receveur | `tech_system.gd:132-200` | propagation universelle de l'arbre |
| Fiscalité proportionnelle à la population → revenu HDI saturé à 1 pour tous | `industry_system.gd:35-42`, `victory_system.gd:48-49` | HDI identique ≈ 0,81 |
| `food_ratio` et `institution_trust` constants, stabilité → 100 | `demography_system.gd:34`, `political_system.gd:23,39-41` | composantes HDI figées |

Les profils existants changeaient l'**ordre** des recherches, jamais l'état final.
`initiative` (diplomatie) et `stocks` (économie) étaient des champs morts. Aucune identité
nationale n'existait, alors que toutes les données structurelles étaient déjà présentes.

---

## 2. Architecture retenue

**Identité dérivée, non persistée** (`src/domains/ai/national_identity.gd`) : un vecteur de
préférences calculé à partir des faits déjà dans l'état (population, capacité industrielle par
habitant, gisements, ports, forces, stabilité) et de données historiques publiques. Aucun champ
ajouté à `GameState` → **sauvegardes v10 inchangées, aucune migration**. Aucun bonus permanent :
l'identité module des arbitrages et reste adaptative si les capacités changent.

`of_view()` dérive l'identité d'un tiers uniquement depuis des données publiques (baseline et
ports), sans révéler ses stocks ni ses forces. `partner_preference()` module les coalitions sans
toucher au consentement.

---

## 3. Modifications réalisées

| Fichier | Modification | Justification |
|---|---|---|
| `src/domains/ai/national_identity.gd` | **nouveau** — identité dérivée, ports depuis donnée statique, sommes triées | discriminer les 22 États sans état persistant |
| `src/domains/economy/economic_ai.gd` | priorité navale selon identité maritime, munitions selon identité industrielle, militaire selon vulnérabilité, taux d'investissement selon ressources ; normalisation d'arrondi à 100 | arbitrages économiques différenciés |
| `src/domains/technology/phase6_ai.gd` | `_domain_weight` pondéré par l'identité (±0,2) en plus du profil | spécialisations technologiques |
| `src/ai/diplomatic_ai.gd` | `initiative` réactivé comme tempo ; `hostility_bias` désolidarisé du score ; préférence de partenaires par identité ; rapport de force public dans le risque de guerre ; exposition commerciale pondérée par la puissance | différencier les personnalités et les coalitions |
| `src/domains/intelligence/intel_system.gd` | exposer `power_scores` (classement déjà public dans l'UI) | rapport de force sans secret |
| `src/domains/economy/demography_system.gd` | `food_ratio` dérivé à la volée des gisements de grain | sécurité alimentaire non constante, sans nouvel état |
| `src/domains/politics/political_system.gd` | `institution_trust` suit la satisfaction des groupes (inertie 0,004) | confiance non constante |
| `src/domains/victory/victory_system.gd` | revenu HDI = flux fiscal annuel + industrie, plus le stock cumulé | fin de la saturation à 1 pour tous ; **seuil 1,25 et 6 mois conservés** |
| `data/rules/phase6_rules.json` | science : travailleur 0,00002→0,000004, industrie 0,15→0,35 ; plafond 20→8 ; transfert 2→6 mois ; `donor_share` 0,5→0 ; seuil industrie 0,5→1,0 | éviter l'épuisement universel et la création monétaire dans la diffusion |
| `tests/unit/test_phase6.gd` | 8→12 tours pour l'achèvement d'une technologie | adaptation au nouveau plafond, assertion de découverte conservée |

**Préservé** : 32 effets technologiques, coûts/prérequis/délais, cache TechSystem de la
stabilisation 02, consentement commercial, victoire militaire non automatique, proposant du
pacte, mémoire bornée, sauvegarde v10, limite 180 ticks, MIL-01.

---

## 4. Tests ajoutés

`tests/unit/test_gameplay_maturity_04.gd` — **11 tests** : identité discriminante et stable,
aucun champ persisté, tempo `initiative`, trajectoires technologiques distinctes, allocation
industrielle différenciée, dispersion des composantes HDI, seuil 1,25/6 mois conservé,
reproductibilité par graine, reproductibilité après rechargement, préservation des systèmes.

**Suite complète : 317 tests réussis, 0 échec**, 3 suites UI, 0 erreur GDScript.
Export Godot validé, 41 JSON valides.

---

## 5. Campagnes comparatives (9 exécutées jusqu'à leur terme)

Dispersion entre les **22 États** (moyenne | écart-type | maximum) :

| Graine | Tours | Technologies | HDI | Fonds | 1re puissance |
|---|---:|---|---|---|---|
| 1914 | 120 | 4,23 \\| 2,98 \\| 9 | 0,482 \\| 0,012 | 28 904 \\| 48 049 | Autriche-Hongrie |
| 1914 | 240 | 9,64 \\| 5,36 \\| 17 | 0,509 \\| 0,022 | 70 080 \\| 116 115 | Russie |
| 1914 | 480 | 17,73 \\| 8,03 \\| **27** | 0,546 \\| 0,039 | 210 168 \\| 346 259 | Russie |
| 7 | 480 | 17,96 \\| 7,97 \\| **28** | 0,547 \\| 0,039 | 210 329 \\| 346 330 | Russie |
| 2026 | 480 | 17,41 \\| 7,61 \\| **26** | 0,545 \\| 0,037 | 210 330 \\| 346 365 | Russie |

**Avant / après :**

| Indicateur | Validation 03 | Maturity 04 |
|---|---:|---:|
| Technologies à T480 | 33 pour tous | **17,4–18,0 ± 8, max 26–28** |
| Écart-type HDI à T480 | ~0,01 | **~0,039** |
| Revenu HDI | saturé à 1 pour tous | dispersé, non plafonné |
| Classement T120 | figé | Autriche-Hongrie / Russie / Italie selon graine |
| Guerres actives | 1 | 1 (pas de cascade, pas de pacification artificielle) |

Les rejeux des 3 graines à 120 tours produisent des checksums identiques.

### Performance (matrice complète)

| Durée | ms/tour (moy.) | P95 | Pire tour | Mémoire |
|---:|---:|---:|---:|---:|
| 120 | 1 509 – 1 662 | 1 893 – 2 270 | 2 971 – 3 491 | 63 Mo |
| 240 | 1 888 – 2 131 | 2 620 – 3 164 | 3 095 – 3 428 | 67–68 Mo |
| 480 | 2 631 – 3 071 | 4 146 – 4 899 | 4 834 – 6 017 | 77–80 Mo |

Aucune campagne n'a dépassé le délai de 3 600 s ; la limite de 180 ticks est inchangée.

---

## 6. Distinction des états

| Élément | Conçu | Implémenté | Testé | Observé en campagne | Fonctionnel | Documenté |
|---|---|---|---|---|---|---|
| Identité dérivée non persistée | ✔ | ✔ | ✔ | ✔ | ✔ | ✔ |
| Différenciation des personnalités | ✔ | ✔ | ✔ | ✔ (tempo, ordres) | ✔ | ✔ |
| Spécialisations technologiques | ✔ | ✔ | ✔ | ✔ (17 ± 8) | ✔ | ✔ |
| Arbitrages économiques | ✔ | ✔ | ✔ | ✔ (naval vs continental) | ✔ | ✔ |
| Coalitions par complémentarité | ✔ | ✔ | ✔ | ✔ (classements variés) | ✔ | ✔ |
| HDI non saturé | ✔ | ✔ | ✔ | ✔ (sd 0,039) | ✔ | ✔ |
| Seuil 1,25 organique | — | conservé | ✔ | ✘ (non atteint) | partiel | ✔ |

---

## 7. Limitations / éléments non testés

- Aucune nation n'atteint encore 1,25 de HDI : la dispersion est réelle (0,039) mais le leader
  reste à ~0,59 contre une médiane de ~0,55. Le seuil n'a pas été abaissé, conformément à la mission.
- Le pacte universel n'a pas été signé en campagne (comportement IA, voir Validation 03).
- Pas d'inspection graphique dans cette mission (elle a été réalisée en Validation 03).
- Aucune campagne avec intervention humaine prolongée.
- Le champ `stocks` des profils économiques reste non consommé (choix délibéré : pas de bonus arbitraire).

---

## 8. Verdict final — **B**

**Progrès mesurables et significatifs, mais certaines trajectoires restent trop similaires.**

La convergence technologique est rompue (17 technologies en moyenne au lieu de 33, écart-type
8), les composantes HDI sont dispersées, les personnalités produisent des actions distinctes et
le classement varie selon les graines. Aucune régression détectée : 317 tests verts, sauvegardes
v10, MIL-01 et limite 180 ticks préservés. Le grade A est écarté car la victoire HDI organique
reste non démontrée et les personnalités de même catégorie partagent encore une partie de leurs
arbitrages.

---

**Fin de mission. Aucune nouvelle phase. En attente de validation.**
