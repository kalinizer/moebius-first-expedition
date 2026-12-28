import { BookOpen, Coins, Gem, Hammer, Package } from "lucide-react";
import { BOOKS, RECIPES } from "@/game/content/recipes";
import { SKILLS } from "@/game/content/skills";
import { useGame } from "@/game/store";
import { Hint, OverlayShell, ResChip, SectionLabel, cx } from "@/components/game/ui";

const STATIONS: Record<string, string> = {
  alchemy: "Alchemy Bench",
  smithy: "Smithy",
  yard: "Training Yard",
  altar: "Composition Altar",
};

const MATERIALS = [
  { key: "scrap", label: "Scrap" },
  { key: "timber", label: "Timber" },
  { key: "reagent", label: "Reagent" },
  { key: "essence", label: "Essence" },
] as const;

const HERO_RECIPES = new Set(["tower_buckler", "ash_shaft", "mend_kit"]);

function skillName(id: string): string {
  return SKILLS.find((skill) => skill.id === id)?.name ?? id;
}

export function CraftPanel() {
  const overlay = useGame((state) => state.overlay);
  const craftItem = useGame((state) => state.craftItem);
  const buyBook = useGame((state) => state.buyBook);
  const closeOverlay = useGame((state) => state.closeOverlay);
  const hero = useGame((state) => state.heroes.find((entry) => entry.id === state.selectedHeroId && entry.alive));
  const gold = useGame((state) => state.gold);
  const gems = useGame((state) => state.gems);
  const bag = useGame((state) => state.bag);
  const library = useGame((state) => state.library);
  if (overlay !== "craft") return null;

  return (
    <OverlayShell
      eyebrow="Lower courtyard"
      title="Workshops"
      icon={<Hammer size={24} className="text-gold" aria-hidden="true" />}
      onClose={closeOverlay}
      closeLabel="Close workshops"
      size="max-w-2xl"
    >
      <div className="flex flex-wrap items-center gap-2">
        <ResChip icon={<Coins size={13} />} label="Gold" value={gold.toLocaleString()} tone="text-gold" />
        <ResChip icon={<Gem size={13} />} label="Gems" value={gems} tone="text-cyan" />
        {MATERIALS.map((material) => (
          <span key={material.key} className="m-chip">
            <Package size={12} aria-hidden="true" />
            <span className="text-muted">{material.label}</span>
            <span className={cx("font-semibold", bag[material.key] > 0 ? "text-fg" : "text-muted")}>{bag[material.key]}</span>
          </span>
        ))}
        <span className="m-chip">
          <span className="text-muted">Pages</span>
          <span className={cx("font-semibold", bag.pages > 0 ? "text-violet" : "text-muted")}>{bag.pages}</span>
        </span>
        <span className="m-chip">
          <span className="text-muted">Tonics</span>
          <span className={cx("font-semibold", bag.tonics > 0 ? "text-emerald" : "text-muted")}>{bag.tonics}</span>
        </span>
      </div>
      <p className="mt-3 text-sm text-muted">
        {hero ? (
          <>
            Hands: <span className="font-semibold text-fg">{hero.name}</span> · {hero.weapon}
          </>
        ) : (
          "No hero selected — gear, kits and books need a hero."
        )}
      </p>

      <div className="mt-4">
        <SectionLabel right={`${RECIPES.length} recipes`}>Recipes</SectionLabel>
        <ul className="grid gap-2">
          {RECIPES.map((recipe) => {
            const missing = MATERIALS.filter((material) => bag[material.key] < recipe[material.key]);
            const goldShort = Math.max(0, recipe.gold - gold);
            const needsHero = HERO_RECIPES.has(recipe.id) && !hero;
            const nothingToMend = recipe.id === "mend_kit" && Boolean(hero) && hero !== undefined && hero.injuries.length === 0;
            const blocked = goldShort > 0 || missing.length > 0 || needsHero || nothingToMend;
            const reason = needsHero
              ? "Select a hero first"
              : nothingToMend
                ? "No injuries to mend"
                : goldShort > 0
                  ? `Need ${goldShort} more gold`
                  : missing.length > 0
                    ? `Missing ${missing.map((material) => `${material.label.toLowerCase()}`).join(", ")}`
                    : null;
            return (
              <li key={recipe.id} className={cx("m-card p-3", blocked && "opacity-80")}>
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div className="min-w-0 flex-1 basis-52">
                    <p className="flex flex-wrap items-baseline gap-x-2 gap-y-1">
                      <span className="font-display text-xl font-semibold uppercase leading-none tracking-wide text-fg">
                        {recipe.name}
                      </span>
                      <span className="font-mono text-[11px] uppercase tracking-wider text-muted">
                        {STATIONS[recipe.station] ?? recipe.station}
                      </span>
                    </p>
                    <p className="mt-1.5 text-sm leading-snug text-muted">{recipe.blurb}</p>
                    <div className="mt-2 flex flex-wrap gap-1.5">
                      <span
                        className={cx(
                          "m-chip",
                          gold >= recipe.gold ? "border-gold/40 text-gold" : "border-crimson/50 text-crimson",
                        )}
                      >
                        {recipe.gold}g
                      </span>
                      {MATERIALS.filter((material) => recipe[material.key] > 0).map((material) => {
                        const ok = bag[material.key] >= recipe[material.key];
                        return (
                          <span
                            key={material.key}
                            className={cx("m-chip", ok ? "border-line text-fg" : "border-crimson/50 text-crimson")}
                          >
                            {material.label} {recipe[material.key]}
                            <span className="text-muted">/ {bag[material.key]}</span>
                          </span>
                        );
                      })}
                    </div>
                  </div>
                  <div className="flex shrink-0 flex-col items-stretch gap-1 sm:items-end">
                    <button
                      type="button"
                      disabled={blocked}
                      title={reason ?? `Craft ${recipe.name}`}
                      onClick={() => craftItem(recipe.id)}
                      className="m-btn m-btn-sm m-btn-gold w-full sm:w-auto"
                    >
                      Craft
                    </button>
                    {reason ? <p className="text-right font-mono text-[11px] text-crimson">{reason}</p> : null}
                  </div>
                </div>
              </li>
            );
          })}
        </ul>
      </div>

      <div className="mt-5">
        <SectionLabel right={`${bag.pages} page${bag.pages === 1 ? "" : "s"} in stock`}>Combat shop · skill books</SectionLabel>
        <ul className="grid gap-2">
          {BOOKS.map((book) => {
            const studied = hero ? library.includes(book.id + hero.id) : false;
            const gemShort = Math.max(0, book.gems - gems);
            const pageShort = Math.max(0, book.pages - bag.pages);
            const blocked = !hero || studied || gemShort > 0 || pageShort > 0;
            const reason = !hero
              ? "Select a hero to study"
              : studied
                ? "Already studied by this hero"
                : gemShort > 0
                  ? `Need ${gemShort} more gems`
                  : pageShort > 0
                    ? `Need ${pageShort} bound page${pageShort === 1 ? "" : "s"}`
                    : null;
            return (
              <li key={book.id} className={cx("m-card p-3", blocked && "opacity-80")}>
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div className="min-w-0 flex-1 basis-52">
                    <p className="flex flex-wrap items-baseline gap-x-2 gap-y-1">
                      <span className="font-display text-xl font-semibold uppercase leading-none tracking-wide text-fg">
                        {book.name}
                      </span>
                      <span className="m-chip border-cyan/40 text-cyan">
                        <BookOpen size={12} aria-hidden="true" /> +{book.amount} {skillName(book.skill)}
                      </span>
                    </p>
                    <p className="mt-1.5 text-sm leading-snug text-muted">{book.blurb}</p>
                    <div className="mt-2 flex flex-wrap gap-1.5">
                      <span className={cx("m-chip", gems >= book.gems ? "text-cyan" : "border-crimson/50 text-crimson")}>
                        {book.gems} gems
                      </span>
                      <span
                        className={cx(
                          "m-chip",
                          bag.pages >= book.pages ? "border-violet/40 text-violet" : "border-crimson/50 text-crimson",
                        )}
                      >
                        {book.pages} page · have {bag.pages}
                      </span>
                    </div>
                  </div>
                  <div className="flex shrink-0 flex-col items-stretch gap-1 sm:items-end">
                    <button
                      type="button"
                      disabled={blocked}
                      title={reason ?? `Study ${book.name}`}
                      onClick={() => buyBook(book.id)}
                      className="m-btn m-btn-sm m-btn-cyan w-full sm:w-auto"
                    >
                      Study
                    </button>
                    {reason ? <p className="text-right font-mono text-[11px] text-crimson">{reason}</p> : null}
                  </div>
                </div>
              </li>
            );
          })}
        </ul>
      </div>

      <Hint className="mt-3">Scrap, timber, reagent and essence drop from tower victories. Pages come from boss floors or the Altar.</Hint>
    </OverlayShell>
  );
}
