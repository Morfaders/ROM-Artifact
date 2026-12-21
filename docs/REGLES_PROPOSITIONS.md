# Règles — propositions en attente (ROM Artifact)

Ce fichier note des propositions d'Anthony. Les propositions validées sont marquées comme telles ; le reste n'est pas encore tranché.

## Consommation de nourriture et Cargo du personnage

Deux propositions d'Anthony, notées côte à côte.

### Proposition 1 (historique, non retenue)
- Consommation de nourriture du personnage = `floor((Vitalité + Armure + Bouclier) / 10)` (arrondi au chiffre inférieur).
- Cargo = `consommation × 12`.

### Proposition 2 — validée par Anthony (12/12/2026) et implémentée
- Consommation de nourriture du personnage = `ceil((Vitalité + Armure + Bouclier) / 10)` (arrondi au chiffre supérieur) ; correction Anthony 12/12/2026 : « apres divisé par 10, il faut arroundir vers le haut, pas vers le bas ».
- **Cargo de base** = `floor((Vitalité + Armure + Bouclier) × 1,2)` ; les bonus (`cargo_bonus` : Gourde +10, actions de groupe +5) s'ajoutent au-dessus.
- Validation Anthony (verbatim) : « oui c'est normal, les valeur de base était beaucoup trop grande. la ce sera bien, au pire j'ajusterai la formule plus tard »

### État du code (12/12/2026)
- Nourriture affichée = production de base (0) − `ceil((V+A+B)/10)` (`scripts/stats/hero_stats.gd`).
- Cargo = `floor((V+A+B)×1,2)` + `cargo_bonus`.
- Armure et Bouclier sont encore à 0 (valeurs temporaires).

## Famine (malus temporaire)

Règle validée par Anthony ([t1977u] + appel vocal, « bien ») — correction / validation du 12/12/2026.

### Conditions
- **+1 stack** par tour où le groupe n’a pas assez de nourriture pour couvrir sa consommation : `balance < 0` et `food_stock + balance < 0` (le stock ne couvre pas). Le stock passe alors à 0.
- **−1 stack** par tour où le groupe peut manger (stock + balance ≥ 0, y compris balance == 0 ou > 0) : `famine_stacks = max(0, famine_stacks - 1)`.
- Maximum **10 stacks** (−50 %). Remis à 0 au démarrage de campagne. Les stacks suivent le héros s’il change de groupe.

### Effet
- **−5 % par stack** sur les **6 stats primaires** uniquement : Vitalité, Dextérité, Force, Magie, Intelligence, Charisme.
- **Pas d’autre pénalité** (pas de perte de PV, pas d’effet inventé).
- Les **stats dérivées** (initiative, aggro, nourriture, cargo, armure, bouclier, hp_max) sont calculées à partir des primaires **sans famine** — la Famine ne réduit ni la consommation ni le Cargo (évite une boucle de rétroaction).

### Affichage
- Icône `res://assets/icons/status/icon_famine_white.png` sur la fiche personnage quand `famine_stacks > 0` (`Famine ×N (−X %)`).

## Repas (consommable, pas un item)

Règle validée par Anthony ([t1990u] + appel vocal).

- **Repas n’est pas un item** : à l’activation, l’effet (+10 % PV et +10 % endurance, plafonné) s’applique immédiatement à la cible.
- Pas d’ajout dans `Hero.item_slots`, pas d’affichage sur la fiche ni dans les bandeaux d’items sous les portraits.
- Carte de catégorie `UPGRADE` (conservée) ; une fois utilisée, elle ne réapparaît plus (`used_card_ids`, voir « Cartes utilisées »).
- Activable même si les emplacements d’items de la cible sont pleins.
- **Gourde** reste un vrai item persistant (`grants_item`, `item_slots`, bandeaux / fiche) ; la carte Gourde suit la même règle d’usage unique.

## Cartes utilisées

Règle validée par Anthony ([t1999u] + appel vocal) — RM129.

- Une carte **action** (GROUP_ACTION) ou **bonus** (Repas, Gourde, etc.) **réellement utilisée** pendant un tour **ne réapparaît plus** au tour suivant ni plus tard (`PlayerGroup.used_card_ids`).
- **Utilisation** = résolution / activation réussie (`activate_card` / étape 2 de `resolve_turn`). Une verte seulement mise en attente puis **annulée** (clic sur le slot) n’est **pas** utilisée : elle revient en main.
- Les flags de tour (`group_action_used_this_turn`, `bonus_used_this_turn`, `consumed_group_action_id`, `Hero.bonus_action_used_this_turn`) sont remis à zéro en fin de tour pour permettre de jouer une **autre** carte ; `used_card_ids` n’est **pas** vidé.
- Remise à zéro de `used_card_ids` **uniquement** au redémarrage de campagne (`restart_campaign` / nouvelle campagne). Sauvegardé par groupe ; ancienne sauvegarde sans le champ → aucun usage mémorisé.
- Chaque groupe a son propre `used_card_ids` (pas de partage entre groupes).

## Présélection du personnage cible (demande Anthony)

- À l’ouverture de la fiche carte (`card_detail_panel`) et à chaque changement de carte (flèches ← / →), si la carte `needs_target`, le **premier personnage éligible** du groupe actif est présélectionné (ordre des héros ; jusqu’à `max_targets` si > 1).
- Éligibilité = `GameState.can_activate_card(card, -1, [i])` (action bonus libre ; emplacement d’item libre si `grants_item` ; etc.). Aucun héros non éligible n’est présélectionné.
- Si au moins une cible est présélectionnée, le bouton « Activer » est immédiatement actif et le statut passe à « Disponible ». Aucun éligible → aucune sélection, bouton désactivé.
- Le joueur peut toujours cliquer un autre portrait pour changer (ou désélectionner) ; pas de nouvelle règle de jeu.

## 1 action bonus par membre du groupe par tour

Règle RM130.

- Chaque héros dispose d’**une** action bonus par tour (`Hero.bonus_action_used_this_turn`).
- Quand une carte BONUS (Repas, Gourde, etc.) est activée avec succès sur un héros cible, l’action bonus de **ce héros** est consommée. Refus si déjà consommée : **« Action bonus déjà utilisée ce tour »** (`can_activate_card` / panneau détail).
- Carte bonus sans cible : appliquée au **premier** héros du groupe dont l’action bonus est encore disponible ; s’il n’y en a aucun → même refus.
- Les BONUS payants en or suivent la même limite par héros.
- Remise à disponible pour **tous** les héros de tous les groupes à chaque nouveau tour (`reset_card_turn_flags` / `resolve_turn`) et au `restart_campaign`.
- Sauvegardé par héros ; ancienne sauvegarde sans le champ → disponible (`false`).
- UI : médaillon doré `badge_bonus_orange.png` (`BonusReadyTriangle`, même asset que la pastille des cartes BONUS) centré juste au-dessus de chaque portrait occupé dès le Tour 1. État « ready » = centre orange ; après consommation = même forme/bordure dorée, centre noir (`badge_bonus_orange_used.png`, `bonus_state` = `"used"`). Retour orange au tour suivant / `restart_campaign`. Slot vide : pas de logo.

## Espace du gardien réservé en permanence

Règle RM130 ([pt2011u]).

- L’espace bas-gauche pour le portrait gardien est **toujours** réservé (`GuardianLeftReserve` dans `BottomHBox`), que le gardien soit choisi ou non.
- Largeur = taille de portrait préférée + marge ; identique avant et après le choix du gardien (et après `restart_campaign`).
- La disposition de `GroupControls` / `PortraitRow` / `TurnColumn` ne doit pas bouger quand le gardien apparaît.

## Résolution du tour

Pipeline unique `GameState.resolve_turn()` (Anthony, RM127) — source unique pour « Tour suivant » et « Lancer ».

### Ordre
1. **Étape 1 — Nourriture** : consommation de stock + Famine pour chaque groupe (bilan calculé **avant** l’action du tour).
2. **Étape 2 — Carte action** : si une verte est en attente, elle est **résolue** (effet appliqué ; plus annulée en fin de tour). Types : COMBAT (déclenchement immédiat après l’action, même tour), DEPLACEMENT (`advance()`), STATS (effet seul), GARDIEN (choix unique).
3. **Étape combat** (si carte Combat résolue, ou `scheduled_combat` d’une ancienne save) : enregistrée dans `last_turn_resolution_steps` au moment du combat.
4. Clôture : `turn += 1`, création éventuelle de la carte combat du gardien (RM134, une fois), reset des flags cartes, items « turn », signaux, sauvegarde.

### Boutons
- **Tour suivant** (`NextTurnButton`) : appelle `resolve_turn()` (nourriture + carte) ; ouvre l’overlay si `combat_result` non vide.
- **Lancer** : appelle `resolve_turn()` puis `advance()` pour changer de lieu — sauf si la carte résolue était un **DEPLACEMENT** (déjà avancé dans l’étape 2, pas de double déplacement), ou si un combat vient d’être lancé (overlay ouvert, lieu inchangé).
- Les bonus (Repas, Gourde…) restent activés immédiatement, hors pipeline.

## Gardiens

Textes et bonus Anthony ([t1983u]) — actions vertes de l’Église (cartes `show_plus_badge`).

- Effet du gardien (RM134 / RM135, Anthony) : une fois le gardien choisi et affiché en bas à gauche, au début du tour suivant il crée une carte de combat **selon le gardien choisi** (une seule fois) ajoutée aux cartes action ; c’est son seul effet pour l’instant. Fée : « L'Ombre du ciel » (`combat_gardien_fee`), combat contre le hibou et le caillou, illustration `assets/cards/combat_fee_hibou.png`. Chouette et Caillou : placeholder en attendant Anthony.

### Textes (panneau détail)
- **Chouette** (`veillee`) : « Hoot Hoot ! (Sagesse, concis) / [tap, tap] (et nourriture !) » — **Charisme +10**, **Nourriture -1** (porteur)
- **Fée** (`priere_collective`) : « Élégante et magique… / N'hésite même pas… » — **Intelligence +10**, **Magie +5**
- **Caillou magique** (`marche_forcee`) : « Ceci est un caillou… » (2 lignes) — **Intelligence −1**, **Croyance +10**

### Règle d’application (retenue — RM127 / RM128)
- Le gardien s’applique seulement quand l’action de groupe est **résolue** (étape 2 de `resolve_turn` / `activate_card`). Une carte mise en attente puis annulée manuellement n’applique rien ; en fin de tour / Lancer, une verte en attente est **résolue** (plus annulée).
- **Item persistant** : à la résolution, un item normal `guardian_<id>` (1 slot, `lifetime = persistent`, comme la Gourde) est placé sur le **premier héros du groupe actif ayant un slot libre**, sinon sur un autre héros d’un autre groupe. S’il n’y a aucune place, `guardian_id` reste posé et l’item est ajouté dès qu’un slot se libère (sans doublon). Visible dans la fiche et le bandeau sous le portrait.
- Bonus/malus sur le **héros qui porte l’item** uniquement ; un héros sans l’item ne reçoit rien. Si le porteur change (retrait / autre héros), les stats sont recalculées.
- **Choix unique et définitif** en début de partie (Caillou magique / Chouette / Fée). Une fois `guardian_id` posé, les 3 cartes gardiennes ne sont plus en main ni activables (« Gardien déjà choisi »). Pas de remplacement. `restart_campaign` remet `guardian_id` à vide (items réinitialisés avec les héros).
- Affiché en permanence en **bas à gauche** (`GuardianAdvisor`) : **image seule** (pas de cadre, nom ni infobulle au survol), taille proportionnelle à la hauteur de fenêtre (`clamp(vh × 0,22, 160, 260)`, ≈ 240 px à 1080) ; API conseils `show_advice` / `clear_advice` (pas de texte inventé tant qu’Anthony n’en a pas fourni). L’emplacement est **pré-réservé** (`GuardianLeftReserve`) même avant le choix du gardien.
- Stocké dans `GameState.guardian_id` (`fee` / `chouette` / `caillou`) **et** dans `item_slots` du porteur, sauvegardés ; absent ou invalide → aucun gardien. Ancienne sauvegarde avec `guardian_id` seul → item ajouté une fois au chargement.
- Stats : la Famine multiplie les primaires **sans** le gardien ; le bonus/malus de gardien s’ajoute ensuite en plat (`maxf(0, …)` si négatif), source = catalogue `scripts/stats/guardian_bonuses.gd` (pas de double comptage avec `stat_bonuses` de l’item).
- **Croyance du Caillou** : +10 dérivé tant que le porteur a l’item Caillou (`GameState.effective_croyance`) ; n’écrit pas `hero.croyance` (valeur brute conservée / sauvegardée) ; borné −100…100.

## Combat — partie 1 (moteur)

Proposition Anthony (RM-136) — moteur autonome `scripts/combat/` (`Combatant`, `CombatEngine`).

### Initiative
- Recalculée **à chaque round** (valeur lue à l’appel, éventuellement via `initiative_provider`).
- Ordre **décroissant** ; à égalité : **ordre d’entrée** du tableau (tri stable).
- Morts et fuis exclus de l’ordre.

### Frappes
- **1 frappe** par combattant **actif et non étourdi** par round.
- Étourdissement : entrée `stunned_skip` (ne frappe pas, ne peut pas fuir).
- Dégâts : formule partie 2 (`resolve_hit`) ; remplaçable via `options.damage_fn` (tests).

### Ciblage (aggro)
- Pondéré sur les adversaires **actifs** (vivants, non fuis) ; les étourdis restent ciblables.
- Modificateurs selon la classe de l’**attaquant** :
  - **Assassin** : cible tank ÷ 5 ; cible magicien / R DPS / support × 5 ; mdps et assassin inchangés.
  - **R DPS** : cible étourdie × 5 (toute classe).
- Aggro négative comptée 0.

### Durée
- Maximum **6 rounds** (`MAX_ROUNDS`) ; `options.max_rounds` borné à 6.
- Fin anticipée si un camp n’a plus de combattant actif : `allies_won` / `enemies_won` / `no_one_left` ; sinon `max_rounds`.

### Fuite
- Sous le seuil de classe (arithmétique entière stricte `hp * 100 < max_hp * pct`) :
  - **Tank** : &lt; 20 % des PV max
  - **Fighter** = classe **mdps** du code : &lt; 30 % — *à confirmer par Anthony*
  - **Autres** (assassin, rdps, magicien, support, inconnue) : &lt; 40 %
- Impossible si **étourdi**.
- Le combattant qui fuit quitte le combat (`fled = true`) : plus d’ordre, plus ciblable.
- Fuite possible au début de son tour **ou** immédiatement après avoir reçu des dégâts sous le seuil.

## Combat — partie 2

Proposition Anthony (RM-137) — résolution des dégâts + branchement « L'Ombre du ciel ».

### Correspondances de stats (*à confirmer par Anthony*)
- **Agilité** = `dexterite` (esquive).
- **Énergie** = `magie` (dégâts du magicien).

### Formule d’un coup (`CombatEngine.resolve_hit`) — ordre exact
1. **Esquive** : `dodge_pct = clamp(agi_cible − agi_attaquant, 0, 100)`. Si `dodge_pct > 0`, tirage `rng.randf() * 100` ; si `roll < dodge_pct` → 0 dégât, bouclier **non** consommé. Si `dodge_pct = 0`, le RNG n’est pas consommé.
2. **Base** : Magie/Énergie si classe `magicien`, sinon Force.
3. **Armure %** : `after_armor = base × (1 − clamp(armure, 0, 100) / 100)`.
4. **Bouclier flat** (1× par round, reset en début de round) : `max(0, after_armor − bouclier)` ; consommé même s’il absorbe tout. **Assassin** : ignore le bouclier et **ne le consomme pas**.
5. **Arrondi unique** au plus proche (`round`) à la fin ; jamais négatif. `compute_damage` = `int(resolve_hit[…]["damage"])`.

### Profils ennemis de départ (*ajustables par Anthony*)
- **Hibou** (`assassin`) : max_hp 25, vit 10 / for 20 / dex 40 / int 20 / mag 10 / cha 10, armure 0, bouclier 0 → initiative 50, aggro 55.
- **Caillou** (`tank`) : max_hp 25, vit 40 / for 15 / dex 5 / int 0 / mag 0 / cha 0, armure 20, bouclier 5 → initiative 45, aggro 300.
- Initiative / aggro dérivées comme `HeroStats` (`floor(vit+dex)` ; somme des 6 × multiplicateur de classe).

### Branchement « L'Ombre du ciel »
- Carte `combat_gardien_fee` : au **même tour** que sa résolution (Next Turn ou Lancer), après l’étape action, `GameState` lance `CombatEngine.run_combat` (alliés = héros du `group_id` ; ennemis = Hibou + Caillou). Ordre des étapes : `food` → `action` → `combat`. Pas de programmation au tour suivant. Groupe vide/introuvable → moteur avec 0 allié (`enemies_won`, pas de crash).
- Résultat dans `last_combat_result` et `resolve_turn()["combat_result"]` (non sauvegardé ; remis à `{}` au restart). Next Turn et Lancer ouvrent l’overlay si `combat_result` non vide ; Lancer ne change pas de lieu dans ce cas.
- Autres cartes combat (placeholders) : même déclenchement immédiat (`combat_started`), pas de moteur / `combat_result` vide.
- Anciennes sauvegardes avec `scheduled_combat` : le combat programmé se lance encore au début du tour prévu (après nourriture).
- **PV héros non répercutés** pour l’instant (TODO Anthony) — le moteur travaille sur des `Combatant` autonomes.

## Combat — interface (RM-138 / RM-140)

Overlay plein écran (`CombatOverlay`) par-dessus le décor du lieu (voile semi-transparent, trou bas pour laisser lisibles les portraits héros) ; bloque la souris jusqu’à « Continuer ». La main de cartes (`CardHand`) est masquée pendant l’overlay et restaurée à la fermeture.

### Disposition
- **Haut** (sous le titre du lieu) : label discret `Round X / 6` centré, puis portraits ennemis centrés (Hibou, Caillou) à la **même taille que les portraits héros** (`PortraitCrop` 96×96, ou taille du rect d’ancre), puis barre d’aggro ennemie segmentée **sous** le bas des cartes ennemies (noms / PV / statut inclus) avec marge `ENEMY_BAR_GAP` = **20 px**. Elle ne chevauche jamais un portrait ennemi.
- **Bas** : portraits alliés = **portraits existants** de la `PortraitRow` (pas de doublon dans l’overlay). L’overlay dessine par-dessus : highlight doré, bouclier, badge Étourdi, voile « En fuite » / « Vaincu », **logo de fuite** (`combat_fuite.png`, médaillon doré ~54 px centré) tant que le combattant a fui, et **logo de mort** (`combat_mort.png`, même gabarit, alliés et ennemis) dès qu’un combattant est vaincu (0 PV) — jamais sur un fuyard. **Une seule barre de PV par héros** : l’overlay ne crée plus de ProgressBar alliée ; il pilote la vraie `%HpBar` du `PortraitSlot` (ratio) pendant le combat, puis **restaure** valeur / min / max / visible à la fermeture (stamina intacte). Barre d’aggro alliée au-dessus de la rangée avec `ALLY_BAR_GAP` = **36 px** (dégagée au-dessus des triangles bonus ~27 px).
- **Triangle d’action bonus = « a déjà joué ce round »** : mêmes assets que hors combat (`badge_bonus_orange.png` / `_used.png`, 24 px). Début de round : tous les combattants **actifs** (vivants, non fuis) ont le badge **ready** (orange). Après une action du round (`strike`, `stunned_skip`, `flee`, `no_target`) : badge **used** (sombre) ; vaincu ou en fuite : badge **masqué** (ennemis et héros pendant le combat). Héros : l’overlay pilote le vrai `BonusReadyTriangle` du `PortraitSlot` (ancres) ; ennemis : le même triangle au-dessus de leur portrait (sous `Round X / 6`, sans chevaucher la barre d’aggro — marge ennemie ≥ 18 px). À la fermeture : restauration de l’état d’origine des badges héros puis `refresh_bonus_triangle()`.
- **Aucun texte** dans les barres d’aggro. PV ennemis **7 px** (`PortraitStatBars.HP_BAR_HEIGHT`).
- **Barres d’aggro (RM-148)** : hauteur **15 px**, cadre biseauté (fond sombre encastré, bordure or sombre, liseré clair en haut, ombre en bas), dégradé tube et flux d’énergie par couleur de classe (`aggro_energy_bar.gdshader`, filaments, séparateurs nets), curseur clair qui dépasse la barre.
- Couleurs de classe (`HeroSheetContent.CLASS_COLORS`, créées RM-140, ajustables) : tank bleu, mdps orange, rdps jaune, assassin violet, magicien cyan, support vert clair.
- Au repos, chaque barre d’aggro montre l’**aggro de base** des combattants actifs du camp. Positions recalculées au resize / après construction des combattants.
- **Alignement RM-138 v4** : les deux barres (ennemie et alliée) ont la **même position X gauche** et la **même largeur**, centrées horizontalement sur l’overlay (`size.x / 2`), indépendamment de la rangée de portraits alliés. Largeur commune = max(formule 60 %, largeur de la rangée alliée).

### Séquence animée d’une frappe (1→5)
Durées de base (~2–2,5× plus lentes qu’avant ; divisées par `playback_speed` ; exposées via `get_base_timings()`) : highlight **0,55 s** ; maj barre adverse **0,45 s** + lecture **0,30 s** ; balayage curseur **0,85 s** + pause **0,35 s** ; projectile **0,45 s** (0,25+0,20) ; lecture impact **0,75 s** ; pause entre rounds **0,60 s** ; étourdi / fuite / aucune cible **~0,9 s**.
1. **Highlight** doré sur le portrait de l’acteur.
2. La barre d’aggro du camp **adverse** s’anime vers `aggro_segments` (poids = `effective_aggro` vus par **cet** attaquant — Assassin / R DPS vs étourdi).
3. Curseur lumineux balaye puis s’arrête à `aggro_roll_ratio` (dans le segment cible).
4. Projectile acteur → curseur → portrait cible (centre du rect PortraitSlot pour les alliés) : VFX d’attaque par classe (`assets/vfx/combat/vfx_*.png`, ~76 px) — tank/fighter mêlée, assassin/rdps/support orientés, mage orbe radial.
5. Impact : dégâts / « Esquive ! » / bouclier / vaincu ; si `dodged`, VFX `vfx_dodge.png` (rubans argent-cyan) sur le portrait cible (fondu + léger glissement) ; si `shield_used` (et non esquivé), VFX `vfx_block_shield.png` (puis fondu) ; si l’attaquant est **Assassin** et non esquivé, VFX `vfx_impact_dagger.png` centré sur le portrait cible + effet de frappe (flash acier, squash, recul/rebond) sur le portrait visible (ancre alliée ou slot ennemi), sans résidu après impact / skip. La fuite reste une action `flee` séparée (`target_fled` sur le strike est informatif).

Après la frappe, la barre adverse **revient aux proportions d’aggro de base** avant l’action suivante (lisibilité du prochain highlight).

### Textures de combat
- Cadrages exacts (cartes 768×1152 → AtlasTexture 768×768) : **Caillou** `Rect2(0, 138, 768, 768)`, **Hibou** `Rect2(0, 189, 768, 768)`, **Fée** `Rect2(0, 39, 768, 768)` (`COMBAT_PORTRAIT_CROPS`).
- **Hibou** : `res://assets/cards/combat_fee_hibou.png` ; **Caillou** : `res://assets/cards/combat_caillou.png`.
- Fallback si texture absente : panneau sombre + initiale du nom.
