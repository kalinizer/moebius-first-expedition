import type { CombatUnit } from "@/game/types";

/** Awake engravings change a single blow. Names match the catalog. */
export function engravedDamage(base: number, attacker: CombatUnit, defender: CombatUnit): number {
  let damage = base;
  if (attacker.engravingAwake) {
    switch (attacker.engraving) {
      case "Wind Arrow":
        if (attacker.archetype === "ranged") damage *= 1.28;
        break;
      case "Furnace Heart":
        if (attacker.hp < attacker.maxHp * 0.5) damage *= 1.35;
        break;
      case "Water King":
        damage *= 1.12;
        break;
      case "Glass Oath":
        if (attacker.refusal) damage *= 1.55;
        break;
      case "Sage Tears":
        damage += attacker.composure * 0.08;
        break;
      case "Night Market":
        if (defender.hp < defender.maxHp * 0.4) damage *= 1.2;
        break;
      case "Kiln Hand":
        damage += 4;
        break;
      case "Quiet Star":
        if (attacker.stress < 30) damage *= 1.15;
        break;
      default:
        break;
    }
  }
  if (defender.engravingAwake && defender.engraving === "Furnace Heart" && defender.hp < defender.maxHp * 0.4) {
    damage *= 0.85;
  }
  return Math.max(1, damage);
}

export function sagePulse(attacker: CombatUnit, allies: CombatUnit[]): void {
  if (!attacker.engravingAwake || attacker.engraving !== "Sage Tears") return;
  const hurt = allies
    .filter((unit) => unit.hp > 0 && unit.id !== attacker.id)
    .sort((a, b) => a.hp / a.maxHp - b.hp / b.maxHp)[0];
  if (!hurt) return;
  hurt.hp = Math.min(hurt.maxHp, hurt.hp + 6);
}
