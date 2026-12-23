extends RefCounted
class_name Ability

enum TargetType {
	SINGLE_ENEMY,     # Target one enemy
	SINGLE_ALLY,      # Target one ally (or self)
	CONE_ENEMY,       # Cone AoE in front
	CIRCLE_ENEMY,     # Circle AoE around target point
	CIRCLE_ALLY,      # Heal AoE around self/target
	SELF,             # Affects only caster
	LEAP,             # Caster leaps to location
	LINE_ENEMY,       # Piercing line
	ALL_ALLIES,       # All allies on map
}

enum EffectType {
	DAMAGE,
	HEAL,
	SHIELD,           # Absorb shield
	TAUNT,            # Force enemy to attack caster
	STUN,
	SLOW,
	ROOT,             # Can't move, can attack
	FEAR,             # Target flees
	BLEED,            # DoT
	BURN,             # DoT fire
	LIFESTEAL,
	BUFF_ATTACK_SPEED,
	BUFF_DAMAGE,
	BUFF_ARMOR,
	DEBUFF_ARMOR,
	DEBUFF_ACCURACY,
	REVIVE,
	SUMMON,
	REVEAL_MAP,
	CRIT_CHANCE_BUFF,
	DAMAGE_REFLECT,
	INVINCIBLE,       # Can't die / floor at 1HP
	UNTARGETABLE,
	INTERRUPT,        # Interrupts spell cast
	STEAL_HEALTH,     # Channel that takes HP from enemy
	KNOCK_BACK,
}

var id: String = ""
var display_name: String = ""
var description: String = ""
var level_required: int = 1
var cooldown: float = 5.0
var current_cooldown: float = 0.0  # runtime countdown

var target_type: TargetType = TargetType.SINGLE_ENEMY
var effect_type: EffectType = EffectType.DAMAGE
var base_value: float = 0.0       # damage / heal / shield amount
var is_percent: bool = false      # DAMAGE: base_value is a share of the target's remaining health; HEAL: of its max health
var duration: float = 0.0         # seconds for DoT / buff / CC
var radius: float = 0.0           # AoE radius
var stacks: int = 1               # max stack count
var secondary_effect: EffectType = EffectType.DAMAGE  # optional secondary

# Runtime
var is_ready: bool = true

func tick_cooldown(delta: float):
	if not is_ready:
		current_cooldown -= delta
		if current_cooldown <= 0.0:
			current_cooldown = 0.0
			is_ready = true

func trigger():
	is_ready = false
	current_cooldown = cooldown

func cooldown_fraction() -> float:
	if is_ready: return 1.0
	return 1.0 - (current_cooldown / cooldown)

# ─────────────────────────────────────────────────────────────────────────
#  Factory methods — one per ability
# ─────────────────────────────────────────────────────────────────────────

static func make(id_str: String, name: String, desc: String, lvl: int, cd: float,
				  tt: TargetType, et: EffectType, val: float,
				  dur: float = 0.0, rad: float = 0.0) -> Ability:
	var a = Ability.new()
	a.id = id_str; a.display_name = name; a.description = desc
	a.level_required = lvl; a.cooldown = cd
	a.target_type = tt; a.effect_type = et
	a.base_value = val; a.duration = dur; a.radius = rad
	return a

## The spec gives this ability as a fixed percentage of health: it doesn't grow with level (#236).
func percent() -> Ability:
	is_percent = true
	return self

# ── MAGE ──────────────────────────────────────────────────────────────────
static func mage_dps_abilities() -> Array:
	return [
		make("fireblast","Fireblast","Small fire damage to single target.",
			1, 5.0, TargetType.SINGLE_ENEMY, EffectType.DAMAGE, 35.0),
		make("protective_shield","Protective Shield","Absorb shield = 30% of Mage max HP.",
			3, 15.0, TargetType.SELF, EffectType.SHIELD, 0.0, 0.0),
		make("fireballs","Fireballs","Larger fire damage to up to 3 targets.",
			5, 10.0, TargetType.CIRCLE_ENEMY, EffectType.DAMAGE, 55.0, 0.0, 120.0),
		make("icy_wind","Icy Wind","Ice damage cone + slow.",
			7, 15.0, TargetType.CONE_ENEMY, EffectType.DAMAGE, 40.0, 3.0, 150.0),
		make("lightning_storm","Lightning Storm","Electric damage to player-controlled circle.",
			10, 20.0, TargetType.CIRCLE_ENEMY, EffectType.DAMAGE, 60.0, 4.0, 160.0),
	]

# ── KNIGHT ────────────────────────────────────────────────────────────────
static func knight_tank_abilities() -> Array:
	return [
		make("iron_gaze","Iron Gaze","Force target to attack you for 3s.",
			1, 8.0, TargetType.SINGLE_ENEMY, EffectType.TAUNT, 0.0, 3.0),
		make("kinetic_redirect","Kinetic Redirection","Convert 30% incoming damage into a shield.",
			3, 15.0, TargetType.SELF, EffectType.SHIELD, 0.30, 6.0),
		make("pummel","Pummel","Strike interrupting enemy spells.",
			5, 8.0, TargetType.SINGLE_ENEMY, EffectType.INTERRUPT, 25.0),
		make("inspiring_warcry","Inspiring Warcry","Grant 15% max HP to nearby allies for 10s.",
			7, 30.0, TargetType.CIRCLE_ALLY, EffectType.BUFF_ARMOR, 0.15, 10.0, 180.0),
		make("stand_ground","Stand Ground","50% damage reduction + immovable for 6s.",
			10, 45.0, TargetType.SELF, EffectType.BUFF_ARMOR, 0.50, 6.0),
	]

static func knight_dps_abilities() -> Array:
	return [
		make("sundering_strike","Sundering Strike","Heavy hit, reduces enemy armor 10% for 5s.",
			1, 4.0, TargetType.SINGLE_ENEMY, EffectType.DAMAGE, 50.0, 5.0),
		make("whirlwind_arc","Whirlwind Arc","Spinning strike hits all enemies in 5-yard radius.",
			3, 6.0, TargetType.CIRCLE_ENEMY, EffectType.DAMAGE, 40.0, 0.0, 100.0),
		make("bloodlust_leap","Bloodlust Leap","Leap to target, damage + slow on landing.",
			5, 12.0, TargetType.LEAP, EffectType.DAMAGE, 60.0, 2.0),
		make("cull_the_weak","Cull the Weak","Double damage if target below 30% HP.",
			7, 10.0, TargetType.SINGLE_ENEMY, EffectType.DAMAGE, 70.0),
		make("avatar_of_war","Avatar of War","+25% attack speed for 15s.",
			10, 60.0, TargetType.SELF, EffectType.BUFF_ATTACK_SPEED, 0.25, 15.0),
	]

# ── PALADIN ───────────────────────────────────────────────────────────────
static func paladin_tank_abilities() -> Array:
	return [
		make("blinding_flare","Blinding Flare","AoE taunt + accuracy debuff.",
			1, 8.0, TargetType.CIRCLE_ENEMY, EffectType.TAUNT, 0.0, 4.0, 140.0),
		make("solar_aegis","Solar Aegis","Reflective burn shield for 3s.",
			3, 15.0, TargetType.SELF, EffectType.DAMAGE_REFLECT, 0.0, 3.0),
		make("hammer_of_dawn","Hammer of Dawn","4-second stun.",
			5, 20.0, TargetType.SINGLE_ENEMY, EffectType.STUN, 30.0, 4.0),
		make("aura_retribution","Aura of Retribution","Reflect 20% damage for 10s.",
			7, 40.0, TargetType.SELF, EffectType.DAMAGE_REFLECT, 0.20, 10.0),
		make("beacon_immortality","Beacon of Immortality","Can't drop below 1 HP for 10s.",
			10, 90.0, TargetType.SELF, EffectType.INVINCIBLE, 0.0, 10.0),
	]

static func paladin_dps_abilities() -> Array:
	return [
		make("solar_brand","Solar Brand","Stack burn explosion.",
			1, 2.0, TargetType.SINGLE_ENEMY, EffectType.BURN, 15.0, 3.0),
		make("sun_spear","Sun-Spear","Piercing line damage.",
			3, 8.0, TargetType.LINE_ENEMY, EffectType.DAMAGE, 55.0),
		make("radiant_blast","Radiant Blast","AoE damage + knockback.",
			5, 12.0, TargetType.CIRCLE_ENEMY, EffectType.DAMAGE, 50.0, 0.0, 130.0),
		make("searing_chains","Searing Chains","DoT + root for 4s.",
			7, 20.0, TargetType.SINGLE_ENEMY, EffectType.ROOT, 20.0, 4.0),
		make("daybreak","Daybreak","Large AoE damage + 20% lifesteal.",
			10, 75.0, TargetType.CIRCLE_ENEMY, EffectType.DAMAGE, 90.0, 0.0, 200.0),
	]

static func paladin_healer_abilities() -> Array:
	return [
		make("ray_mending","Ray of Mending","Quick beam heal.",
			1, 2.0, TargetType.SINGLE_ALLY, EffectType.HEAL, 35.0),
		make("purify_soul","Purify Soul","Remove debuff + heal.",
			3, 6.0, TargetType.SINGLE_ALLY, EffectType.HEAL, 40.0),
		make("solar_burst","Solar Burst","AoE heal around caster.",
			5, 12.0, TargetType.CIRCLE_ALLY, EffectType.HEAL, 45.0, 0.0, 160.0),
		make("shield_of_grace","Shield of Grace","Absorb shield + heal on break.",
			7, 18.0, TargetType.SINGLE_ALLY, EffectType.SHIELD, 80.0, 0.0),
		make("nova_of_life","Nova of Life","Instant 40% heal all nearby champions.",
			10, 60.0, TargetType.CIRCLE_ALLY, EffectType.HEAL, 0.40, 0.0, 250.0).percent(),
	]

# ── PRIEST ────────────────────────────────────────────────────────────────
static func priest_healer_abilities() -> Array:
	return [
		make("star_mend","Star-Mend","Heal + 10% buff to next heal (stacks 3x).",
			1, 2.0, TargetType.SINGLE_ALLY, EffectType.HEAL, 30.0),
		make("celestial_barrier","Celestial Barrier","Absorb shield that restores health on break.",
			3, 10.0, TargetType.SINGLE_ALLY, EffectType.SHIELD, 90.0),
		make("astral_projection","Astral Projection","Leave body, heal +50% for 5s.",
			5, 25.0, TargetType.SELF, EffectType.BUFF_DAMAGE, 0.50, 5.0),
		make("halo_serenity","Halo of Serenity","Expanding heal wave + knockback ring.",
			7, 18.0, TargetType.CIRCLE_ALLY, EffectType.HEAL, 55.0, 0.0, 200.0),
		make("cosmic_rebirth","Cosmic Rebirth","Revive a dead champion at 50% HP.",
			10, 120.0, TargetType.SINGLE_ALLY, EffectType.REVIVE, 0.50),
	]

static func priest_dps_abilities() -> Array:
	return [
		make("void_singularity","Void Singularity","Summons orb that does low damage.",
			1, 5.0, TargetType.SINGLE_ENEMY, EffectType.DAMAGE, 20.0),
		make("gaze_abyss","Gaze of the Abyss","4-second stun.",
			3, 20.0, TargetType.SINGLE_ENEMY, EffectType.STUN, 0.0, 4.0),
		make("eclipse_flare","Eclipse Flare","Depletes 50% of enemy's remaining health.",
			5, 10.0, TargetType.SINGLE_ENEMY, EffectType.DAMAGE, 0.50).percent(),
		make("dark_matter","Dark Matter","AoE explosion on target death.",
			7, 20.0, TargetType.CIRCLE_ENEMY, EffectType.DAMAGE, 65.0, 0.0, 150.0),
		make("supernova","Supernova","Massive damage + 5s no spellcasting.",
			10, 60.0, TargetType.SINGLE_ENEMY, EffectType.DAMAGE, 120.0, 5.0),
	]

# ── WARLOCK ───────────────────────────────────────────────────────────────
static func warlock_dps_abilities() -> Array:
	return [
		make("void_bolt","Void Bolt","Magic damage + 3s DoT.",
			1, 3.0, TargetType.SINGLE_ENEMY, EffectType.BLEED, 25.0, 3.0),
		make("essence_leech","Essence Leech","4s channel: steal HP from enemy.",
			3, 10.0, TargetType.SINGLE_ENEMY, EffectType.STEAL_HEALTH, 15.0, 4.0),
		make("shadow_rift","Shadow Rift","AoE damage + movement slow zone.",
			5, 15.0, TargetType.CIRCLE_ENEMY, EffectType.DAMAGE, 45.0, 5.0, 150.0),
		make("haunting_terror","Haunting Terror","Target flees 4s + resets Void Bolt.",
			7, 25.0, TargetType.SINGLE_ENEMY, EffectType.FEAR, 0.0, 4.0),
		make("apocalypse","Apocalypse","Summon Void Lord for 20s (damage scales with level).",
			10, 90.0, TargetType.SELF, EffectType.SUMMON, 0.0, 20.0),
	]

# ── ARCHER ────────────────────────────────────────────────────────────────
static func archer_dps_abilities() -> Array:
	return [
		make("piercing_shot","Piercing Shot","Ignores 10% armor per level (max 50%).",
			1, 3.0, TargetType.SINGLE_ENEMY, EffectType.DAMAGE, 40.0),
		make("barbed_arrow","Barbed Arrow","Bleed DoT for 10s, stacks 3x.",
			3, 5.0, TargetType.SINGLE_ENEMY, EffectType.BLEED, 12.0, 10.0),
		make("volley_thorns","Volley of Thorns","AoE damage + 40% slow for 4s.",
			5, 12.0, TargetType.CIRCLE_ENEMY, EffectType.SLOW, 35.0, 4.0, 160.0),
		make("disengage","Disengage","Jump back + smoke bomb removes aggro.",
			7, 15.0, TargetType.SELF, EffectType.UNTARGETABLE, 0.0, 2.0),
		make("rain_of_fire","Rain of Fire","Salvo of arrows + 20% damage debuff.",
			10, 60.0, TargetType.CIRCLE_ENEMY, EffectType.DAMAGE, 80.0, 5.0, 200.0),
	]

# ── ROGUE ─────────────────────────────────────────────────────────────────
static func rogue_dps_abilities() -> Array:
	return [
		make("phase_strike","Phase Strike","Quick hit + +2% crit for 10s (stacks 3x).",
			1, 2.0, TargetType.SINGLE_ENEMY, EffectType.CRIT_CHANCE_BUFF, 30.0, 10.0),
		make("mirror_image","Mirror Image","Decoy mimics attacks 5s: -aggro, +50% dmg.",
			3, 15.0, TargetType.SELF, EffectType.BUFF_DAMAGE, 0.50, 5.0),
		make("smoke_weave","Smoke Weave","Untargetable 2s + 100% damage on next hit.",
			5, 18.0, TargetType.SELF, EffectType.UNTARGETABLE, 1.00, 2.0),
		make("paralytic_toxin","Paralytic Toxin","Next 3 hits slow enemy attack speed 30%.",
			7, 12.0, TargetType.SINGLE_ENEMY, EffectType.SLOW, 0.30, 6.0),
		make("thousand_cuts","Thousand Cuts","Omnislash AoE around Rogue.",
			10, 75.0, TargetType.CIRCLE_ENEMY, EffectType.DAMAGE, 100.0, 0.0, 120.0),
	]

# ── TREANT ────────────────────────────────────────────────────────────────
static func treant_tank_abilities() -> Array:
	return [
		make("deep_roots","Deep Roots","Immovable + 20% damage reduction for 4s.",
			1, 8.0, TargetType.SELF, EffectType.BUFF_ARMOR, 0.20, 4.0),
		make("thundering_stomp","Thundering Stomp","AoE damage + gain nearby enemy aggro.",
			3, 12.0, TargetType.CIRCLE_ENEMY, EffectType.TAUNT, 40.0, 0.0, 140.0),
		make("sapping_thorns","Sapping Thorns","Damage reflect + slow attackers.",
			5, 15.0, TargetType.SELF, EffectType.DAMAGE_REFLECT, 0.0, 6.0),
		make("canopy_shield_bash","Canopy Shield Bash","Stun all enemies in front for 4s.",
			7, 25.0, TargetType.CONE_ENEMY, EffectType.STUN, 45.0, 4.0, 160.0),
		make("ancient_fortitude","Ancient Fortitude","8s 90% damage reduction + lifesteal.",
			10, 60.0, TargetType.SELF, EffectType.BUFF_ARMOR, 0.90, 8.0),
	]

static func treant_dps_abilities() -> Array:
	return [
		make("branch_whip","Branch Whip","Long-range melee damage.",
			1, 3.0, TargetType.SINGLE_ENEMY, EffectType.DAMAGE, 45.0),
		make("splinter_burst","Splinter Burst","Medium range AoE damage burst.",
			3, 8.0, TargetType.CIRCLE_ENEMY, EffectType.DAMAGE, 50.0, 0.0, 130.0),
		make("grasping_vines","Grasping Vines","Pull target back + root 2s.",
			5, 12.0, TargetType.SINGLE_ENEMY, EffectType.ROOT, 30.0, 2.0),
		make("photosynthetic_rage","Photosynthetic Rage","+attack speed & damage for 10s.",
			7, 30.0, TargetType.SELF, EffectType.BUFF_ATTACK_SPEED, 0.40, 10.0),
		make("timber_fall","Timber Fall","Massive damage + rectangle stun 5s.",
			10, 45.0, TargetType.CIRCLE_ENEMY, EffectType.STUN, 90.0, 5.0, 180.0),
	]

static func treant_healer_abilities() -> Array:
	return [
		make("soothing_pollen","Soothing Pollen","HoT for 6s, stacks 3x.",
			1, 4.0, TargetType.SINGLE_ALLY, EffectType.HEAL, 10.0, 6.0),
		make("gift_seed","Gift of the Seed","Heal triggers when target drops below 50%.",
			3, 15.0, TargetType.SINGLE_ALLY, EffectType.HEAL, 60.0),
		make("earths_respiration","Earth's Respiration","Large AoE ground heal for 4s.",
			5, 18.0, TargetType.CIRCLE_ALLY, EffectType.HEAL, 20.0, 4.0, 180.0),
		make("barkskin_blessing","Barkskin Blessing","+25% armor + HoT for 8s.",
			7, 20.0, TargetType.SINGLE_ALLY, EffectType.BUFF_ARMOR, 0.25, 8.0),
		make("great_awakening","Great Awakening","Summon 3 healing saplings for 12s.",
			10, 120.0, TargetType.SELF, EffectType.SUMMON, 4.0, 12.0),  # base_value: one sapling's heal per second
	]

# ─────────────────────────────────────────────────────────────────────────
#  Build ability list for a champion class + role + level
# ─────────────────────────────────────────────────────────────────────────
static func get_abilities_for(champion_class: int, role: String, level: int) -> Array:
	var all: Array = []
	match champion_class:
		0:  # MAGE
			all = mage_dps_abilities()
		1:  # KNIGHT
			if role == "Tank":    all = knight_tank_abilities()
			else:                 all = knight_dps_abilities()
		2:  # PALADIN
			if role == "Tank":    all = paladin_tank_abilities()
			elif role == "DPS":   all = paladin_dps_abilities()
			else:                 all = paladin_healer_abilities()
		3:  # PRIEST
			if role == "Healer":  all = priest_healer_abilities()
			else:                 all = priest_dps_abilities()
		4:  # WARLOCK
			all = warlock_dps_abilities()
		5:  # ARCHER
			all = archer_dps_abilities()
		6:  # ROGUE
			all = rogue_dps_abilities()
		7:  # TREANT
			if role == "Tank":    all = treant_tank_abilities()
			elif role == "DPS":   all = treant_dps_abilities()
			else:                 all = treant_healer_abilities()
	# Filter to unlocked abilities
	return all.filter(func(a): return a.level_required <= level)
