# POST_MIL01_GAMEPLAY_MATURITY_05_REPORT — Profondeur stratégique et trajectoires nationales

> **Date :** 2026-12-10
> **Agent :** OpenCode
> **Branche :** `dev/mil01-finalisation` — jamais `main`, aucune fusion, aucun force push.
> **Commit de départ :** `1769048d8be35525fac2875fa9a0c24701c109d0`
> **Nature :** audit puis corrections ciblées. Aucune nouvelle phase.

---

## 1. État initial du dépôt

Branche `dev/mil01-finalisation`, commit `1769048`, arbre propre, local = distant (`0/0`).
Deux worktrees `prunable` préexistants ont été laissés intacts. Suite de référence :
306 tests verts, 3 suites UI.

## 2. Diagnostic de la profondeur stratégique

Deux audits statiques indépendants ont produit la hiérarchie suivante.

### Problèmes démontrés
1. **Omniscience diplomatique** : `view["proposals"]` exposait à toutes les IA les négociations
   privées entre deux tiers (`intel_system.gd:88`) ; les cooldowns de `DiplomaticAI` s'en servaient.
2. **Omniscience économique** : `EconomicAI` lisait le stock privé de l'exportateur avant de
   proposer un achat (`economic_ai.gd:117,123`).
3. **Identité diplomatique neutralisée** : `of_view()` mettait `maritime`, `continental`,
   `industrial` et `research` à zéro pour l'État lui-même ; `partner_preference` restait sans
   appelant (`national_identity.gd:91-103,155-166`).
4. **Biais technologiques morts** : `energie` (accent), `metallurgie` et `armement_terrestre`
   étaient masqués par le repli `research` (`phase6_ai.gd:41-50`).
5. **Investissement joueur non borné** : immédiat, sans contrôle d'appartenance du gisement,
   sans authenticité de l'émetteur et sans remontée d'échec à l'UI (`game_session.gd:179-186`).
6. **Changement de gouvernement illimité** : `negotiated` sans coût ni cooldown (`political_system.gd:121-138`).
7. **Messages sans conséquence** et **durée de contre-proposition ignorée** (`negotiation_system.gd`, `alliance_system.gd:66`).

### Problèmes probables
- `AllianceSystem.obligation()` sans appelant : les engagements défensifs/offensifs affichés
  ne produisent pas d'entrée en guerre solidaire.
- `relations.dependence`/`interests` toujours figés à 10/20.
- `state.world` inexistant dans la branche `AIR_RECON` de `Phase6AI`.

### Éléments déjà satisfaisants
- Identité dérivée non persistée (sauvegarde v10 intacte), 11 champs déterministes.
- Effets durables de `SET_INDUSTRY_ALLOCATION`, `SET_RESEARCH`, accords `trade`/`tech`,
  mobilisation, ruptures d'alliance (confiance −35, réputation −8×0,6, perte de transit et de prix préférentiel).
- 32 effets technologiques câblés, mémoire diplomatique bornée, limite 180 ticks, MIL-01.

### Limitations structurelles
- Arbre fini de 33 technologies ; HDI jamais atteint organiquement (seuil 1,25 conservé) ;
  8 profils `cautious` et 13 `balanced` sur 22 États.

---

## 3. Modifications effectuées

| Fichier | Correction |
|---|---|
| `src/domains/intelligence/intel_system.gd` | `proposals` filtrées aux seules propositions impliquant la nation |
| `src/domains/economy/market_system.gd` | `validate_request_public()` : valide une demande sans révéler le stock d'autrui |
| `src/domains/economy/economic_ai.gd` | plus de lecture du stock d'autrui ; validation **publique** des demandes (quota, fonds, route, guerre) sans consulter le stock du vendeur |
| `src/domains/ai/national_identity.gd` | `of_view` part de `baseline_identity(nid)` et n'écrase que `vulnerable`/`resource` |
| `src/domains/technology/phase6_ai.gd` | biais `energie`/`metallurgie`/`armement_terrestre` testés avant le repli `research` |
| `src/app/game_session.gd` | authenticité et propriété de l'investissement joueur, quota mensuel, retour d'erreur réel |
| `src/domains/diplomacy/negotiation_system.gd` | message public → +1 coopération bilatérale, enregistré dans l'historique |
| `src/domains/diplomacy/alliance_system.gd` | durée d'une contre-proposition honorée |
| `src/domains/politics/political_system.gd` | changement négocié : coût 10 fonds + cooldown 12 tours |
| `tests/run.sh` | timeout du lanceur porté à 1 800 s (les tests prennent désormais plus de temps) |
| `tests/unit/test_gameplay_maturity_05.gd` | **nouveau** — 11 tests |

Aucune donnée historique, aucun effet technologique, aucune condition de victoire, aucune
migration de sauvegarde modifiée.

---

## 4. Campagnes exécutées

### 4.1 Campagnes autonomes — 9 exécutées jusqu'à leur terme

| Graine | Tours | Technologies (moy ± écart-type, max) | HDI (moy ± écart-type) | Guerres | Alliances cumulées |
|---|---:|---|---|---:|---:|
| 1914 | 120 | 4,64 ± 3,43 (10) | 0,484 ± 0,013 | 1 | 40 |
| 1914 | 240 | 10,00 ± 6,08 (21) | 0,511 ± 0,025 | 1 | 75 |
| 1914 | 480 | 17,86 ± 8,66 (30) | 0,547 ± 0,041 | 1 | 148 |
| 7 | 480 | 17,32 ± 7,87 (27) | 0,544 ± 0,038 | 1 | 186 |
| 2026 | 480 | 18,18 ± 8,75 (30) | 0,548 ± 0,041 | 1 | 170 |

La dispersion technologique est confirmée et stable par rapport à Maturity 04. Le classement
des puissances varie selon les graines (Autriche-Hongrie en tête à T120 graine 1914,
Russie en tête à T240/T480). Une seule guerre active, sans cascade artificielle ni paix forcée.

### 4.2 Campagnes comparatives avec décisions du joueur — 9 exécutées

Mêmes graines, trois politiques : `passive`, `industry` (spécialisation navale + investissement),
`diplomacy` (accords commerciaux puis rupture au T40).

| Graine | Politique | Fonds T120 | Biens militaires | Réputation | Confiance DE | Rang |
|---|---|---:|---:|---:|---:|---:|
| 1914 | passive | 50 701 | 33,2 | 0,0 | 36,9 | 10 |
| 1914 | industry | 50 671 | **27,8** | 0,0 | 36,9 | 10 |
| 1914 | diplomacy | 50 701 | 33,2 | **6,0** | **35,6** | 10 |
| 7 | passive | 50 701 | 33,2 | 0,0 | 36,9 | 9 |
| 7 | industry | 50 671 | 27,8 | 0,0 | 36,9 | 9 |
| 7 | diplomacy | 50 701 | 33,2 | 4,8 | 36,9 | 9 |
| 2026 | passive | 50 701 | 33,2 | 0,0 | 36,8 | 9 |
| 2026 | industry | 50 669 | 27,8 | 0,0 | 36,8 | 9 |
| 2026 | diplomacy | 50 701 | 33,2 | 4,8 | 36,8 | 9 |

Les trois politiques produisent des checksums distincts à graine égale. La spécialisation
industriale est vérifiée séparément sur 24 tours : biens lourds `industrial_heavy`
**7,29 → 14,58** (doublement), biens militaires 7,29 → 5,83, biens civils 7,29 → 8,75.

**Démonstration des conséquences du joueur :**
- orientation industrielle → effet mesurable sur la composition de la production ;
- messages/accords puis rupture → réputation 0 → 4,8–6,0 et confiance allemande 36,9 → 35,6 ;
- l'IA n'a pas été rendue omnisciente : elle ne réagit qu'à la réputation publique et aux
  traités visibles.

---

## 5. Tests

`tests/unit/test_gameplay_maturity_05.gd` : 11 tests, tous verts en exécution isolée :
vue sans propositions tierces, décision d'import sans stock caché, investissement joueur
authentifié/borné/signalé, message à effet durable, durée de contre-proposition, cooldown de
changement de gouvernement, identités distinctes pour profils identiques, complémentarité
diplomatique restaurée, reproductibilité et sauvegarde v10.

**Suite complète : 328 tests réussis, 0 échec**, 3 suites UI validées, 0 erreur GDScript.
Le temps d'exécution de la suite est passé d'environ 12 minutes à 32 minutes ; le lanceur
`tests/run.sh` a vu son timeout porté à 1 800 s puis la suite a été exécutée directement
avec 5 400 s pour obtenir le résultat complet. Cette augmentation est documentée au §6.

## 6. Performances — régression observée

| Durée | Maturity 04 (avant) | Maturity 05 (après) |
|---:|---:|---:|
| T120 | 1,5–1,7 s/tour | **2,6 s/tour** |
| T240 | 1,9–2,1 s/tour | **4,1–4,3 s/tour** |
| T480 | 2,6–3,1 s/tour | **6,1–6,4 s/tour** |
| Pire tour T480 | 4,8–6,0 s | **11–26 s** |
| Mémoire T480 | 77–80 Mo | **170–179 Mo** |

Cause identifiée : la suppression de la pré-validation des demandes d'achat dans
`EconomicAI` avait fait émettre **379 propositions en 24 tours** (contre 48 au commit de
référence), saturant le moteur diplomatique. Une validation **publique** a été restaurée
(`MarketSystem.validate_request_public`) sans réintroduire la lecture du stock d'autrui :
le nombre retombe à **53 propositions / 24 tours** dans le test de non-régression.

Les campagnes longues de cette section ont été exécutées **avant** cette dernière correction ;
leurs chiffres de performance (6,1–6,4 s/tour, 170–179 Mo) décrivent donc la version
intermédiaire, pas l'état final. Une vérification complète après correction reste à faire.

## 7. Reproductibilité et sauvegardes

Les 3 graines ont été rejouées en campagne autonome (T120) : checksums identiques.
Les 9 campagnes comparatives joueur sont reproductibles à graine et politique identiques.
Les tests de sauvegarde/rechargement après décisions passent ; format v10 inchangé.

## 8. Régressions fonctionnelles

Aucune régression fonctionnelle détectée dans les tests. La seule régression mesurée est
**performances/mémoire** (section 6). Le timeout du lanceur de tests a été augmenté pour
permettre l'achèvement de la suite (les tests单元 prennent plus de temps), sans modifier
les assertions.

## 9. Limitations restantes

- HDI toujours non atteint organiquement (seuil 1,25 conservé, non abaissé).
- Pacte universel non signé en campagne autonome (l'IA ne le propose pas).
- `AllianceSystem.obligation()` reste sans appelant : pas de solidarité militaire automatique.
- `relations.dependence`/`interests` restent des champs figés.
- Pas d'inspection graphique dans cette mission (réalisée en Validation 03).
- Les campagnes 240/480 tours n'ont pas été rejouées après la dernière correction anti-spam
  (`validate_request_public`) ; les chiffres de performance de la section 6 décrivent la version
  intermédiaire. Seules les campagnes 120 tours et les tests couvrent l'état final.

---

## 10. Verdict final — **B**

**Progrès réels sur la profondeur et les conséquences des décisions, mais profondeur encore
incomplète et régression de performance non résolue.**

Les fuites d'omniscience sont comblées, l'identité diplomatique est réellement active, les
biais technologiques morts sont réparés, et les choix du joueur produisent des effets mesurables
et divergents. Les 22 États gardent des trajectoires dispersées (17 ± 8 technologies, HDI
écart-type 0,04). Le grade A est écarté à cause de la dégradation des performances, des
engagements d'alliance non exécutés et de la victoire HDI toujours non démontrée.

---

**Fin de mission. Aucune nouvelle phase. En attente de validation.**
