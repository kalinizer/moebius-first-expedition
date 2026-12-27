import { FUSIONS } from "@/game/content/skills";

export function applyFusion(skills: Record<string, number>): {
  skills: Record<string, number>;
  gained: { id: string; name: string }[];
} {
  const next = { ...skills };
  const gained: { id: string; name: string }[] = [];
  for (const recipe of FUSIONS) {
    const a = next[recipe.a] ?? 0;
    const b = next[recipe.b] ?? 0;
    if (a >= recipe.needA && b >= recipe.needB && (next[recipe.id] ?? 0) <= 0) {
      next[recipe.id] = 1;
      gained.push({ id: recipe.id, name: recipe.name });
    }
  }
  return { skills: next, gained };
}
