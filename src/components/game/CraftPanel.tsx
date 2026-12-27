import { X } from "lucide-react";
import { BOOKS, RECIPES } from "@/game/content/recipes";
import { useGame } from "@/game/store";

export function CraftPanel() {
  const overlay = useGame((state) => state.overlay);
  const craftItem = useGame((state) => state.craftItem);
  const buyBook = useGame((state) => state.buyBook);
  const closeOverlay = useGame((state) => state.closeOverlay);
  const hero = useGame((state) => state.heroes.find((entry) => entry.id === state.selectedHeroId && entry.alive));
  if (overlay !== "craft") return null;

  return (
    <section className="absolute inset-0 z-30 overflow-y-auto bg-bg/80 p-3">
      <div className="mx-auto w-full max-w-2xl border border-line bg-surface p-4">
        <div className="flex items-center justify-between">
          <h2 className="font-display text-3xl">Workshops</h2>
          <button type="button" onClick={closeOverlay} className="min-h-12 min-w-12 border border-line" aria-label="Close workshops">
            <X className="mx-auto" size={18} />
          </button>
        </div>
        <p className="mt-1 text-sm text-muted">{hero ? `Hands: ${hero.name}` : "Select a hero for gear, kits, and books."}</p>
        <ul className="mt-4 grid gap-2">
          {RECIPES.map((recipe) => (
            <li key={recipe.id}>
              <button type="button" onClick={() => craftItem(recipe.id)} className="min-h-12 w-full border border-line px-3 text-left">
                <span className="font-display text-xl">{recipe.name}</span>
                <span className="ml-2 font-mono text-xs text-gold">{recipe.gold}g</span>
                <span className="mt-1 block text-xs text-muted">{recipe.blurb}</span>
              </button>
            </li>
          ))}
        </ul>
        <h3 className="mt-6 font-display text-2xl">Combat shop</h3>
        <ul className="mt-2 grid gap-2">
          {BOOKS.map((book) => (
            <li key={book.id}>
              <button type="button" onClick={() => buyBook(book.id)} className="min-h-12 w-full border border-line px-3 text-left">
                <span className="font-display text-xl">{book.name}</span>
                <span className="ml-2 font-mono text-xs text-cyan">{book.gems} gems · 1 page</span>
                <span className="mt-1 block text-xs text-muted">{book.blurb}</span>
              </button>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}
