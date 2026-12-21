class_name CombatEngine
extends RefCounted

## Moteur de combat autonome — partie 1+2 (initiative, frappes, aggro, dégâts, 6 rounds, fuite).
## Fonctions static uniquement.

## Précharge pour que class_name Combatant soit dispo sous --script / preload.
const _CombatantScript := preload("res://scripts/combat/combatant.gd")

const MAX_ROUNDS := 6
const ASSASSIN_AGGRO_FACTOR := 5.0
const RDPS_STUNNED_AGGRO_FACTOR := 5.0
const DODGE_MAX_PERCENT := 100.0
const ARMOR_MAX_PERCENT := 100.0


## Esquive % = max(0, agi_cible − agi_attaquant), borné 0..100.
static func dodge_percent(attacker: Combatant, target: Combatant) -> float:
	return clampf(target.agilite() - attacker.agilite(), 0.0, DODGE_MAX_PERCENT)


## Dégâts de base : Magie/Énergie si magicien, sinon Force.
static func base_damage(attacker: Combatant) -> float:
	var cl: String = Combatant.normalize_class(attacker.classe)
	if cl == "magicien":
		return attacker.energie()
	return attacker.force


## Armure % bornée 0..100 (négatif → 0).
static func armor_percent(target: Combatant) -> float:
	return clampf(target.armure, 0.0, ARMOR_MAX_PERCENT)


## Résolution d'un coup : esquive → base → armure % → bouclier flat.
## Un seul arrondi final au plus proche (round) puis int ; ne modifie pas target.hp
## (seulement shield_used_this_round si le bouclier est consommé).
static func resolve_hit(
	attacker: Combatant,
	target: Combatant,
	rng: RandomNumberGenerator
) -> Dictionary:
	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()

	var dodge_pct: float = dodge_percent(attacker, target)
	var dodge_roll: Variant = null
	var dodged: bool = false
	var armor_pct: float = armor_percent(target)
	var base: float = base_damage(attacker)
	var damage_stat: String = (
		"magie" if Combatant.normalize_class(attacker.classe) == "magicien" else "force"
	)
	var after_armor: float = 0.0
	var after_shield: float = 0.0
	var shield_used: bool = false
	var shield_ignored_by_assassin: bool = false
	var shield_value: float = target.bouclier

	## 1. Esquive — RNG consommé uniquement si dodge_pct > 0.
	if dodge_pct > 0.0:
		dodge_roll = local_rng.randf() * 100.0
		if float(dodge_roll) < dodge_pct:
			dodged = true
			return {
				"damage": 0,
				"dodged": true,
				"dodge_pct": dodge_pct,
				"dodge_roll": dodge_roll,
				"base_damage": base,
				"armor_pct": armor_pct,
				"after_armor": 0.0,
				"shield_value": shield_value,
				"shield_used": false,
				"shield_ignored_by_assassin": false,
				"damage_stat": damage_stat,
			}

	## 2. Dégâts de base
	## 3. Armure %
	after_armor = base * (1.0 - armor_pct / 100.0)
	after_shield = after_armor

	## 4. Bouclier flat (1× / round) — Assassin ignore et ne consomme pas.
	var atk_class: String = Combatant.normalize_class(attacker.classe)
	if atk_class == "assassin":
		if target.bouclier > 0.0:
			shield_ignored_by_assassin = true
	elif target.bouclier > 0.0 and not target.shield_used_this_round:
		after_shield = maxf(0.0, after_armor - target.bouclier)
		target.shield_used_this_round = true
		shield_used = true

	## 5. Arrondi unique au plus proche, à la fin ; jamais négatif.
	var damage: int = maxi(0, int(round(after_shield)))

	return {
		"damage": damage,
		"dodged": false,
		"dodge_pct": dodge_pct,
		"dodge_roll": dodge_roll,
		"base_damage": base,
		"armor_pct": armor_pct,
		"after_armor": after_armor,
		"shield_value": shield_value,
		"shield_used": shield_used,
		"shield_ignored_by_assassin": shield_ignored_by_assassin,
		"damage_stat": damage_stat,
	}


static func compute_damage(attacker: Combatant, target: Combatant, rng: RandomNumberGenerator) -> int:
	return int(resolve_hit(attacker, target, rng)["damage"])


static func effective_aggro(attacker: Combatant, target: Combatant) -> float:
	var base: float = maxf(0.0, target.aggro)
	var atk_class: String = Combatant.normalize_class(attacker.classe)
	var tgt_class: String = Combatant.normalize_class(target.classe)
	if atk_class == "assassin":
		if tgt_class == "tank":
			base /= ASSASSIN_AGGRO_FACTOR
		elif tgt_class == "magicien" or tgt_class == "rdps" or tgt_class == "support":
			base *= ASSASSIN_AGGRO_FACTOR
		## mdps / assassin : inchangé
	elif atk_class == "rdps":
		if target.stunned:
			base *= RDPS_STUNNED_AGGRO_FACTOR
	return base


static func target_candidates(attacker: Combatant, combatants: Array) -> Array:
	var result: Array = []
	for c in combatants:
		var other: Combatant = c as Combatant
		if other == null:
			continue
		if other.team == attacker.team:
			continue
		if not other.is_active():
			continue
		result.append(other)
	return result


static func pick_target_from_roll(attacker: Combatant, candidates: Array, roll: float) -> Combatant:
	var n: int = candidates.size()
	if n == 0:
		return null
	var weights: Array = []
	var total: float = 0.0
	for c in candidates:
		var w: float = maxf(0.0, effective_aggro(attacker, c as Combatant))
		weights.append(w)
		total += w
	## Toutes aggro à 0 : renvoie le premier candidat (choix simple, déterministe).
	if total <= 0.0:
		return candidates[0] as Combatant
	var clamped: float = clampf(roll, 0.0, total)
	## Si roll était >= total avant clamp, on reste dans [0, total] ;
	## le parcours utilise cumul > roll — pour roll == total après clamp
	## (roll hors borne haute), on veut le dernier : clamp à total - epsilon
	## n'est pas nécessaire car on itère et le dernier seuil couvre.
	## Spec : roll ∈ [0, total) ; hors bornes → clampé.
	if clamped >= total:
		clamped = total - 0.0000001
		if clamped < 0.0:
			clamped = 0.0
	var cumul: float = 0.0
	for i in range(n):
		cumul += float(weights[i])
		if cumul > clamped:
			return candidates[i] as Combatant
	return candidates[n - 1] as Combatant


static func pick_target(
	attacker: Combatant,
	combatants: Array,
	rng: RandomNumberGenerator
) -> Combatant:
	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()
	var candidates: Array = target_candidates(attacker, combatants)
	var n: int = candidates.size()
	if n == 0:
		return null
	if n == 1:
		## Un seul candidat : renvoyé SANS consommer le RNG.
		return candidates[0] as Combatant
	var total: float = 0.0
	for c in candidates:
		total += maxf(0.0, effective_aggro(attacker, c as Combatant))
	if total > 0.0:
		var roll: float = local_rng.randf_range(0.0, total)
		return pick_target_from_roll(attacker, candidates, roll)
	return candidates[local_rng.randi_range(0, n - 1)] as Combatant


static func initiative_order(
	combatants: Array,
	round_number: int,
	initiative_provider: Callable = Callable()
) -> Array:
	## Tri stable décroissant : (initiative desc, index d'origine asc).
	var indexed: Array = []
	for i in range(combatants.size()):
		var c: Combatant = combatants[i] as Combatant
		if c == null or not c.is_active():
			continue
		var init_val: float
		if initiative_provider.is_valid():
			init_val = float(initiative_provider.call(c, round_number))
		else:
			init_val = c.initiative
		indexed.append({"c": c, "init": init_val, "idx": i})
	indexed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ai: float = float(a["init"])
		var bi: float = float(b["init"])
		if ai != bi:
			return ai > bi
		return int(a["idx"]) < int(b["idx"])
	)
	var result: Array = []
	for entry in indexed:
		result.append(entry["c"])
	return result


static func _has_active_team(combatants: Array, team: String) -> bool:
	for c in combatants:
		var combatant: Combatant = c as Combatant
		if combatant != null and combatant.team == team and combatant.is_active():
			return true
	return false


static func _active_ids(combatants: Array, team: String) -> Array:
	var ids: Array = []
	for c in combatants:
		var combatant: Combatant = c as Combatant
		if combatant != null and combatant.team == team and combatant.is_active():
			ids.append(combatant.id)
	return ids


static func _collect_dead_ids(combatants: Array) -> Array:
	var ids: Array = []
	for c in combatants:
		var combatant: Combatant = c as Combatant
		if combatant != null and not combatant.is_alive():
			ids.append(combatant.id)
	return ids


static func _collect_fled_ids(combatants: Array) -> Array:
	var ids: Array = []
	for c in combatants:
		var combatant: Combatant = c as Combatant
		if combatant != null and combatant.fled:
			ids.append(combatant.id)
	return ids


static func _end_reason(combatants: Array) -> String:
	var allies: bool = _has_active_team(combatants, Combatant.TEAM_ALLY)
	var enemies: bool = _has_active_team(combatants, Combatant.TEAM_ENEMY)
	if not allies and not enemies:
		return "no_one_left"
	if not enemies:
		return "allies_won"
	if not allies:
		return "enemies_won"
	return ""


static func _reset_shields(combatants: Array) -> void:
	for c in combatants:
		var combatant: Combatant = c as Combatant
		if combatant != null:
			combatant.shield_used_this_round = false


static func _combatant_snapshot(combatants: Array) -> Array:
	var out: Array = []
	for c in combatants:
		var combatant: Combatant = c as Combatant
		if combatant == null:
			continue
		var snap: Dictionary = {
			"id": combatant.id,
			"name": combatant.display_name,
			"team": combatant.team,
			"classe": combatant.classe,
			"hp": combatant.hp,
			"max_hp": combatant.max_hp,
			"fled": combatant.fled,
			"alive": combatant.is_alive(),
		}
		if combatant.affilie:
			snap["affilie"] = true
		out.append(snap)
	return out


## Snapshot UI avant le round 1 (état initial des combattants).
static func _initial_combatants_snapshot(combatants: Array) -> Array:
	var out: Array = []
	for c in combatants:
		var combatant: Combatant = c as Combatant
		if combatant == null:
			continue
		var snap: Dictionary = {
			"id": combatant.id,
			"name": combatant.display_name,
			"team": combatant.team,
			"hero_class": combatant.classe,
			"classe": combatant.classe,
			"hp": combatant.hp,
			"max_hp": combatant.max_hp,
			"shield": combatant.bouclier,
			"aggro": combatant.aggro,
			"portrait_path": combatant.portrait_path,
			"stunned": combatant.stunned,
		}
		if combatant.affilie:
			snap["affilie"] = true
		out.append(snap)
	return out


## Segments d'aggro pour l'UI : ordre = target_candidates.
## weight = max(0, effective_aggro) ; ratios cumulés sur le total.
## Si total ≤ 0 → segments égaux (1/n chacun).
##
## aggro_roll_ratio (stocké sur l'action strike) :
## - tirage pondéré (n>1, total>0) → roll / total ∈ [0, 1) ;
## - sinon (candidat unique, ou total ≤ 0 tirage uniforme) → milieu du segment cible.
## Toujours dans le segment de la cible : start_ratio ≤ ratio < end_ratio
## (ou ratio == end_ratio pour un segment de largeur 1 en fin de barre).
static func build_aggro_segments(attacker: Combatant, candidates: Array) -> Array:
	var n: int = candidates.size()
	var segments: Array = []
	if n == 0:
		return segments
	var weights: Array = []
	var total: float = 0.0
	for cand in candidates:
		var c: Combatant = cand as Combatant
		var w: float = maxf(0.0, effective_aggro(attacker, c))
		weights.append(w)
		total += w
	var cumul: float = 0.0
	for i in range(n):
		var c2: Combatant = candidates[i] as Combatant
		var w2: float = float(weights[i])
		var start_ratio: float
		var end_ratio: float
		if total <= 0.0:
			start_ratio = float(i) / float(n)
			end_ratio = float(i + 1) / float(n)
		else:
			start_ratio = cumul / total
			cumul += w2
			end_ratio = cumul / total
		segments.append({
			"id": c2.id,
			"name": c2.display_name,
			"weight": w2,
			"start_ratio": start_ratio,
			"end_ratio": end_ratio,
		})
	return segments


static func _aggro_roll_ratio(
	segments: Array,
	target_id: String,
	roll: Variant,
	total_aggro: float,
	weighted_draw: bool
) -> float:
	var target_seg: Dictionary = {}
	for seg in segments:
		var sd: Dictionary = seg as Dictionary
		if str(sd.get("id", "")) == target_id:
			target_seg = sd
			break
	if target_seg.is_empty():
		return 0.0
	var start_r: float = float(target_seg.get("start_ratio", 0.0))
	var end_r: float = float(target_seg.get("end_ratio", 1.0))
	if weighted_draw and roll != null and total_aggro > 0.0:
		var ratio: float = float(roll) / total_aggro
		## Garde-fou : rester dans le segment cible (bornes inclusives côté haut si largeur 1).
		if end_r <= start_r + 0.0000001:
			return start_r
		if ratio < start_r:
			return start_r
		if ratio >= end_r:
			## Segment final de largeur 1 : autorise == end_ratio ; sinon borne haute ouverte.
			if end_r >= 1.0 - 0.0000001:
				return clampf(ratio, start_r, end_r)
			return end_r - 0.0000001
		return ratio
	return (start_r + end_r) * 0.5


static func _make_action(
	actor_id: String,
	kind: String,
	target_id: String = "",
	damage: int = 0,
	target_hp_after: int = 0,
	candidates_total_aggro: float = 0.0,
	roll: Variant = null,
	reason: String = ""
) -> Dictionary:
	return {
		"actor": actor_id,
		"kind": kind,
		"target": target_id,
		"damage": damage,
		"target_hp_after": target_hp_after,
		"candidates_total_aggro": candidates_total_aggro,
		"roll": roll,
		"reason": reason,
	}


static func _make_strike_action(
	actor_id: String,
	target_id: String,
	damage: int,
	hp_before: int,
	hp_after: int,
	candidates_total_aggro: float,
	roll: Variant,
	hit: Dictionary,
	injected: bool,
	aggro_segments: Array = [],
	aggro_roll_ratio: float = 0.0,
	target_stunned: bool = false,
	target_fled: bool = false
) -> Dictionary:
	var action: Dictionary = _make_action(
		actor_id,
		"strike",
		target_id,
		damage,
		hp_after,
		candidates_total_aggro,
		roll,
		""
	)
	action["hp_before"] = hp_before
	action["hp_after"] = hp_after
	action["aggro_segments"] = aggro_segments
	action["aggro_roll_ratio"] = aggro_roll_ratio
	action["target_stunned"] = target_stunned
	action["target_fled"] = target_fled
	if injected:
		action["dodged"] = false
		action["shield_used"] = false
		action["shield_ignored_by_assassin"] = false
		action["dodge_pct"] = 0.0
		action["base_damage"] = 0.0
		action["armor_pct"] = 0.0
		action["damage_stat"] = ""
	else:
		action["dodged"] = bool(hit.get("dodged", false))
		action["shield_used"] = bool(hit.get("shield_used", false))
		action["shield_ignored_by_assassin"] = bool(hit.get("shield_ignored_by_assassin", false))
		action["dodge_pct"] = float(hit.get("dodge_pct", 0.0))
		action["base_damage"] = float(hit.get("base_damage", 0.0))
		action["armor_pct"] = float(hit.get("armor_pct", 0.0))
		action["damage_stat"] = str(hit.get("damage_stat", ""))
	return action


static func run_combat(
	combatants: Array,
	rng: RandomNumberGenerator = null,
	options: Dictionary = {}
) -> Dictionary:
	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()

	var injected_fn: Callable = Callable()
	var use_injected_damage: bool = false
	if options.has("damage_fn"):
		injected_fn = options.get("damage_fn") as Callable
		use_injected_damage = injected_fn.is_valid()

	var initiative_provider: Callable = options.get("initiative_provider", Callable()) as Callable
	var on_round_start: Callable = options.get("on_round_start", Callable()) as Callable
	var max_rounds: int = mini(MAX_ROUNDS, int(options.get("max_rounds", MAX_ROUNDS)))
	if max_rounds < 1:
		max_rounds = 0

	var rounds_log: Array = []
	var all_fled_this_combat: Array = []
	var rounds_played: int = 0
	## Snapshot UI avant toute mutation de round.
	var initial_combatants: Array = _initial_combatants_snapshot(combatants)

	for round_number in range(1, max_rounds + 1):
		## Fin avant d'ouvrir le round si un camp n'a plus de combattant actif.
		var early: String = _end_reason(combatants)
		if early != "":
			break

		## Reset bouclier en début de round (avant on_round_start et tri d'initiative).
		_reset_shields(combatants)

		if on_round_start.is_valid():
			on_round_start.call(round_number, combatants)

		var order: Array = initiative_order(combatants, round_number, initiative_provider)
		var order_ids: Array = []
		var initiative_map: Dictionary = {}
		for c in order:
			var combatant: Combatant = c as Combatant
			order_ids.append(combatant.id)
			if initiative_provider.is_valid():
				initiative_map[combatant.id] = float(initiative_provider.call(combatant, round_number))
			else:
				initiative_map[combatant.id] = combatant.initiative

		var actions: Array = []
		var fled_this_round: Array = []
		var combat_ended_mid_round: bool = false

		for actor_variant in order:
			var actor: Combatant = actor_variant as Combatant
			## a. plus actif (mort ou fui pendant ce round) → ignoré
			if not actor.is_active():
				continue

			## b. fuite si can_flee ; sinon stun skip ; sinon désarmé ; sinon frappe
			if actor.can_flee():
				actor.fled = true
				actions.append(_make_action(actor.id, "flee", "", 0, actor.hp, 0.0, null, "threshold"))
				fled_this_round.append(actor.id)
				all_fled_this_combat.append(actor.id)
			elif actor.stunned:
				actions.append(_make_action(actor.id, "stunned_skip"))
			elif not actor.can_attack():
				actions.append(_make_action(actor.id, "disarmed_skip"))
			else:
				## c. frappe une fois
				var candidates: Array = target_candidates(actor, combatants)
				var total_aggro: float = 0.0
				for cand in candidates:
					total_aggro += maxf(0.0, effective_aggro(actor, cand as Combatant))

				if candidates.is_empty():
					actions.append(_make_action(actor.id, "no_target"))
				else:
					var roll_value: Variant = null
					var target: Combatant = null
					if candidates.size() == 1:
						target = candidates[0] as Combatant
					elif total_aggro > 0.0:
						var roll: float = local_rng.randf_range(0.0, total_aggro)
						roll_value = roll
						target = pick_target_from_roll(actor, candidates, roll)
					else:
						var idx: int = local_rng.randi_range(0, candidates.size() - 1)
						target = candidates[idx] as Combatant

					if target == null:
						actions.append(_make_action(actor.id, "no_target"))
					else:
						var segments: Array = build_aggro_segments(actor, candidates)
						var weighted_draw: bool = (
							candidates.size() > 1 and total_aggro > 0.0 and roll_value != null
						)
						var roll_ratio: float = _aggro_roll_ratio(
							segments, target.id, roll_value, total_aggro, weighted_draw
						)
						var hp_before: int = target.hp
						var damage: int = 0
						var hit: Dictionary = {}
						if use_injected_damage:
							var raw_damage: int = int(injected_fn.call(actor, target, local_rng))
							damage = maxi(0, raw_damage)
						else:
							hit = resolve_hit(actor, target, local_rng)
							damage = maxi(0, int(hit.get("damage", 0)))
						target.hp = maxi(0, target.hp - damage)
						## Fuite immédiate si sous seuil (même règle qu'avant ; flag UI sur le strike).
						var will_flee: bool = target.is_alive() and target.can_flee()
						actions.append(
							_make_strike_action(
								actor.id,
								target.id,
								damage,
								hp_before,
								target.hp,
								total_aggro,
								roll_value,
								hit,
								use_injected_damage,
								segments,
								roll_ratio,
								target.stunned,
								will_flee
							)
						)
						## d. fuite immédiate de la cible si sous seuil après dégâts
						if will_flee:
							target.fled = true
							actions.append(
								_make_action(target.id, "flee", "", 0, target.hp, 0.0, null, "threshold")
							)
							fled_this_round.append(target.id)
							all_fled_this_combat.append(target.id)

			## e. fin anticipée si un camp n'a plus d'actif
			var mid: String = _end_reason(combatants)
			if mid != "":
				combat_ended_mid_round = true
				break

		rounds_played = round_number
		rounds_log.append({
			"round": round_number,
			"order": order_ids,
			"initiative": initiative_map,
			"actions": actions,
			"fled": fled_this_round,
		})

		if combat_ended_mid_round:
			break

	var end_reason: String = _end_reason(combatants)
	if end_reason == "":
		end_reason = "max_rounds"

	return {
		"rounds_played": rounds_played,
		"end_reason": end_reason,
		"rounds": rounds_log,
		"fled": _collect_fled_ids(combatants),
		"dead": _collect_dead_ids(combatants),
		"survivors": {
			"ally": _active_ids(combatants, Combatant.TEAM_ALLY),
			"enemy": _active_ids(combatants, Combatant.TEAM_ENEMY),
		},
		"combatants": _combatant_snapshot(combatants),
		"initial_combatants": initial_combatants,
	}
