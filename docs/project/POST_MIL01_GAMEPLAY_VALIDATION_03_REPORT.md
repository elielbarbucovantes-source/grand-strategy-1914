# POST_MIL01_GAMEPLAY_VALIDATION_03_REPORT — Validation en conditions réelles

> **Date :** 2026-12-01
> **Agent :** OpenCode
> **Branche :** `dev/mil01-finalisation` — jamais `main`, aucune fusion, aucun force push,
> aucune suppression de branche, aucune réécriture d'historique.
> **Commit de départ :** `6809662b4fa3ca08437d33efbf4d31daa8f8d55e`
> **Nature :** mission de VALIDATION principalement. Une seule correction d'interface a été
> jugée indispensable (menu principal décalé/tronqué), démontrée graphiquement.

---

## 1. État initial

- Branche `dev/mil01-finalisation`, commit `6809662b`, arbre propre, local = distant (`0/0`).
- Deux worktrees `prunable` préexistants (`/tmp/opencode/baseline2`, `baseline_wt`) ont été
  **laissés intacts** (aucune suppression de branche ni de worktree).
- Suite de référence au départ : 306 tests, 3 suites UI, 0 erreur GDScript.

## 2. Méthodologie

- **Headless** : 3 graines × 120/240/480 tours pour HDI ; campagne intégrée ; pacte universel
  proposé par le joueur ; tests complets.
- **Graphique réel** : Godot 4.7.2 lancé avec `DISPLAY=:0`, résolutions **1600×900** et
  **1280×720**, captures PNG via `RenderingServer.frame_post_draw` + `get_texture().get_image()`.
- Scripts de validation conservés hors dépôt dans `/tmp/opencode/`.
- Toutes les campagnes ont été exécutées jusqu'à leur terme ; aucune n'est présentée comme
  validée si elle a été interrompue.

---

## 3. Périmètre A — Victoire HDI

### Observations (3 graines × 480 tours)

| Graine | Meilleur ratio | Tour | Leader | Score médian à T480 | Ratio à T480 | Victoire |
|---|---:|---:|---|---:|---:|---|
| 1914 | 1,0905 | 111 | Autriche-Hongrie | — | — | non |
| 7 | 1,0898 | 114 | Autriche-Hongrie | 0,7726 | 1,0352 | non |
| 2026 | 1,0882 | 185 | Russie | 0,7670 | 1,0428 | non |

Le seuil **1,25 maintenu six mois** n'a jamais été atteint organiquement. La série maximale
observée est **0 mois**. Le seuil n'a **pas** été abaissé.

### Cause précise — condition structurellement très difficile, pas mathématiquement impossible

À T480, tous les États ont **33 technologies** (l'arbre complet), une stabilité de 100 et des
stocks monétaires de l'ordre de 2,2 millions. Les composantes du HDI convergent donc vers
leurs plafonds : score ~0,795–0,800 pour le leader, médiane ~0,767–0,773. Le ratio
`leader / médiane` plafonne mécaniquement autour de **1,04–1,09**.

La formule elle-même est saine et corrigée (P5 Stabilization 02 : `avg_food` sans +1 fantôme,
revenu par habitant, reset de série). Les tests unitaires démontrent qu'un État réellement
supérieur **peut** atteindre 1,25 et le maintenir six mois, et qu'une chute réinitialise la
série. Ce qui manque en campagne, ce n'est pas la formule : c'est une **différenciation
suffisante entre États** après diffusion technologique universelle.

**Conclusion : condition difficile et cohérente, non accessible spontanément dans ce protocole.**
Aucune correction de gameplay appliquée (le seuil devait être conservé).

---

## 4. Périmètre B — Traité universel

Campagne avec proposition joueur (`Orders.propose_universal`), graine 1914, 30 tours,
**aucune acceptation forcée** : les 21 États répondent via `PeaceSystem.tick_universal`.

| Échéance | Réponses | Oui | Non | Statut |
|---|---:|---:|---:|---|
| T6 | 5 | 5 | 0 | negotiating |
| T11 | 10 | 9 | 1 | negotiating |
| T20 | 19 | 13 | 6 | negotiating |
| T29 | 21 | 14 | 7 | **rejected** |

- Les **22 États participent** (proposant + 21).
- Chaque signature nécessite une décision IA individuelle, enregistrée dans l'historique avec
  motif (`confiance suffisante` / `méfiance ou situation défavorable`).
- Aucun traité universel signé : le blocage vient du **comportement diplomatique de l'IA**
  (7 refus), pas d'une condition technique. L'occupation n'a pas bloqué la négociation au départ.
- Les règles préservées ont été revérifiées par les tests unitaires : tous les États doivent
  signer, proposant = vainqueur quel que soit l'ordre, consentement réel, historique conservé.
- Aucune campagne n'a vu l'IA **proposer** le pacte (l'IA ne l'émet pas) : le pacte reste une
  action joueur. Ce comportement est documenté comme limitation.

---

## 5. Périmètre C — Inspection graphique réelle

Mode graphique (`DISPLAY=:0`), Godot 4.7.2, captures en `docs/project/captures/` :

| Résolution | Menu | Carte | 13 pages | Résultat |
|---|---|---|---|---|
| 1600×900 | ✔ | ✔ | ✔ | menu corrigé, centré et complet |
| 1280×720 | ✔ | ✔ | ✔ | menu centré, panneau adaptatif 460 px |

**Inspecté visuellement :**
- **Menu** : titre, sélection de puissance, scénario, mois, « Nouvelle partie », chargement de
  sauvegarde, crédits. Défaut corrigé : le panneau était décalé et tronqué à droite.
- **Carte** : 90 régions, frontières, couleurs par État, capitales (étoiles), 17 calques,
  barre supérieure et barre d'état lisibles.
- **Diplomatie** : relations chiffrées, boutons d'action, négociations, traités, pacte, historique.
- **Économie** : stocks, besoins industriels, prix, commerce, dépendances, expéditions.
- **Armée** : source des effets MIL-01, effectifs, posture, mobilisation.
- **Recherche** : arbre, technologies disponibles, boutons « Lancer » et « Proposer ».
- **Victoire** : trois conditions, classement des puissances, variations.

**Défauts visuels observés (mineurs, non bloquants, non corrigés hors menu) :**
- Page Économie : la section « Modèle C (VALIDÉ) » affiche `produit <null> ; accessible <null> ;
  livré <null>` (données « À DÉFINIR » du scénario). Texte trompeur déjà identifié (audit P-17).
- Quelques `RichTextLabel` à `fit_content` se chevauchent légèrement lors de rafraîchissements
  rapides (pages Armée/Diplomatie), sans perte d'information.
- Titre de fenêtre contenant « prototype » (`main.gd`), mention héritée.
- Page Victoire : la composante « armée » du score vaut 100 pour quasiment tous les États au
  départ (échelle saturée), ce qui réduit la discrimination de cet indicateur.

**Correction appliquée (une seule) :** `src/ui/main.gd` — le menu utilise désormais un
`CenterContainer` pleine fenêtre. Avant : `set_anchors_and_offsets_preset(PRESET_CENTER)` appelé
avant que la taille du panneau soit calculée → coin supérieur gauche placé au centre de l'écran
→ panneau débordant à droite. Après : centrage correct attesté par les captures aux deux
résolutions. Un test de non-régression structurel a été ajouté à `tests/ui_smoke.gd`.

---

## 6. Périmètre D — Observation intégrée

Campagne tout-IA, graine 1914, 240 tours, sans intervention du joueur :

| Tour | Guerres | Batailles | Fonds | Technologies | Livraisons | Transferts | Alliances |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 24 | 2 | 14 | 101 642 | 55 | 3 | 6 | 7 |
| 60 | 1 | 55 | 275 860 | 169 | 5 | 31 | 18 |
| 120 | 1 | 116 | 637 436 | 320 | 5 | 47 | 36 |
| 180 | 1 | 176 | 1 115 794 | 420 | 8 | 54 | 50 |
| 240 | 1 | 236 | 1 741 107 | 454 | 8 | 57 | 73 |

Comportements observés :
- Le monde évolue **sans intervention du joueur** : économie, recherche, commerce, transferts,
  alliances, batailles et trahisons (2 sur la période) sont actifs.
- Une **seule guerre** reste active de T24 à T240 : la cascade de 137 guerres de l'audit a
  disparu, sans pour autant pacifier artificiellement le monde (les batailles se poursuivent).
- Aucune crise intérieure active, aucun pacte universel, aucune victoire.
- 407 propositions d'accord sur 240 tours : l'activité diplomatique reste abondante.

---

## 7. Résultats des tests et reproductibilité

- Suite complète : **306 tests réussis, 0 échec**, 3 suites UI, 0 erreur GDScript (résultat final
  confirmé en fin de mission).
- 9 campagnes de la mission précédente rejouées : toutes reproductibles.
- Les trois campagnes HDI de cette mission ont été rejouées dans le même processus : empreintes
  identiques.
- Campagnes exécutées ici : 3 × 480 tours (HDI), 1 × 30 tours (pacte), 1 × 240 tours
  (intégrée), plus les 30 captures graphiques.

## 8. Problèmes découverts

1. **Menu principal décalé/tronqué** — confirmé graphiquement aux deux résolutions, corrigé,
   testé (structure) et reverifié visuellement.
2. **HDI inatteignable organiquement** — confirmé par 3 campagnes de 480 tours ; conserve le
   seuil ; cause : convergence des indicateurs (tous les États à 33 technologies).
3. **Pacte universel non conclu** — confirmé : 7 refus sur 21 ; cause : comportement IA.
4. Défauts UI mineurs listés au §5, non corrigés (hors périmètre ou sans impact fonctionnel).

## 9. Compatibilité et préservation

Aucun fichier de gameplay modifié hormis `src/ui/main.gd` (interface). Sauvegardes, migration
v10, protocole de consentement commercial, victoire militaire non automatique, proposant du
pacte, mémoire bornée, 32 effets technologiques, alliances et limite de 180 ticks : inchangés et
couvertes par les tests existants. Export Godot validé.

## 10. Limitations / éléments non testés

- Aucune campagne avec intervention humaine prolongée (le pacte est la seule action joueur
  testée en campagne).
- Pas d'inspection graphique d'une bataille MIL-01 en cours (les captures sont en campagne
  stratégique) ; l'interface tactique est couverte par `battle_ui_smoke.gd` en headless.
- Pas de mesure de consommation mémoire OS réelle pendant l'inspection graphique.
- Le pacte universel n'a pas pu être observé signé en campagne, seulement en tests unitaires.

---

## 11. Verdict final — **B**

**Jeu fonctionnel, grandes mécaniques démontrées en campagne et interface inspectée
graphiquement, mais deux conditions majeures restent insuffisamment démontrées en conditions
réelles** : la victoire HDI (structurellement convergente) et la conclusion du pacte universel
(refus IA). Le grade A est écarté pour ces deux raisons. Le grade C est écarté : aucune
défaillance critique, 306 tests verts, 0 erreur GDScript, campagnes stables et reproductibles,
interface lisible et navigable aux deux résolutions.

**Distinction :** menu corrigé = conçu, implémenté, testé, inspecté graphiquement, fonctionnel.
HDI et pacte = conçus, implémentés, testés automatiquement, **observés en campagne comme non
réalisés**, fonctionnels au niveau unitaire mais non démontrés en conditions réelles.

---

**Fin de mission. Aucune nouvelle phase. En attente de validation.**
