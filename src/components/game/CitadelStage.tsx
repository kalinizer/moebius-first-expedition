import { useEffect, useRef } from "react";
import { PADS } from "@/game/content/facilities";
import { useGame } from "@/game/store";
import type { FacilityId, Hero } from "@/game/types";

const W = 960;
const H = 540;

function drawHero(ctx: CanvasRenderingContext2D, x: number, y: number, hero: Hero, selected: boolean) {
  const [skin, hair, cloth, accent] = hero.palette;
  if (selected) {
    ctx.strokeStyle = "#38BDF8";
    ctx.strokeRect(x - 16, y - 52, 32, 58);
  }
  ctx.fillStyle = cloth;
  ctx.fillRect(x - 10, y - 28, 20, 24);
  ctx.fillStyle = skin;
  ctx.fillRect(x - 7, y - 40, 14, 12);
  ctx.fillStyle = hair;
  ctx.fillRect(x - 8, y - 46 - hero.look.hair, 16, 8 + hero.look.hair);
  ctx.fillStyle = accent;
  ctx.fillRect(x + 8 * (hero.look.body % 2 === 0 ? 1 : -1), y - 26, 3, 16);
  if (hero.stress >= 70) {
    ctx.fillStyle = "#F43F5E";
    ctx.fillRect(x + 10, y - 48, 5, 5);
  }
  if (hero.isAnomaly) {
    ctx.strokeStyle = "#A78BFA";
    ctx.strokeRect(x - 12, y - 48, 24, 14);
  }
  ctx.fillStyle = "#E8EEF6";
  ctx.font = "12px IBM Plex Mono, monospace";
  ctx.textAlign = "center";
  ctx.fillText(hero.name.split(" ")[0] ?? hero.name, x, y + 10);
  ctx.fillStyle = "#FBBF24";
  ctx.fillText("★".repeat(hero.star), x, y + 22);
}

export function CitadelStage() {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const heroes = useGame((state) => state.heroes);
  const selectedHeroId = useGame((state) => state.selectedHeroId);
  const log = useGame((state) => state.log);
  const selectHero = useGame((state) => state.selectHero);
  const openOverlay = useGame((state) => state.openOverlay);
  const startExpedition = useGame((state) => state.startExpedition);
  const advanceShift = useGame((state) => state.advanceShift);
  const assignStation = useGame((state) => state.assignStation);
  const setTerrace = useGame((state) => state.setTerrace);
  const fuseStones = useGame((state) => state.fuseStones);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext("2d");
    if (!ctx) return;
    const parent = canvas.parentElement;
    if (!parent) return;

    const paint = () => {
      const rect = parent.getBoundingClientRect();
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      canvas.width = Math.max(1, Math.floor(rect.width * dpr));
      canvas.height = Math.max(1, Math.floor(rect.height * dpr));
      canvas.style.width = `${rect.width}px`;
      canvas.style.height = `${rect.height}px`;
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      const sx = rect.width / W;
      const sy = rect.height / H;
      ctx.fillStyle = "#0E1218";
      ctx.fillRect(0, 0, rect.width, rect.height);
      const bands = [
        { y: 36, h: 132, color: "#243044" },
        { y: 188, h: 142, color: "#3a332c" },
        { y: 350, h: 170, color: "#3f2e22" },
      ];
      for (const band of bands) {
        ctx.fillStyle = band.color;
        ctx.fillRect(24 * sx, band.y * sy, (W - 48) * sx, band.h * sy);
      }
      ctx.fillStyle = "#6b7280";
      ctx.fillRect(430 * sx, 160 * sy, 100 * sx, 40 * sy);
      ctx.fillRect(430 * sx, 320 * sy, 100 * sx, 36 * sy);
      for (const pad of PADS) {
        ctx.strokeStyle = "#2B3544";
        ctx.strokeRect(pad.x * sx, pad.y * sy, pad.w * sx, pad.h * sy);
        ctx.fillStyle = "#8B9BB0";
        ctx.font = "12px IBM Plex Mono, monospace";
        ctx.textAlign = "left";
        ctx.fillText(pad.label, pad.x * sx + 8, pad.y * sy + 18);
      }
      const living = heroes.filter((hero) => hero.alive);
      const counts = { 1: 0, 2: 0, 3: 0 };
      for (const hero of living) {
        const slot = counts[hero.terrace]++;
        const y = hero.terrace === 3 ? 130 : hero.terrace === 2 ? 300 : 500;
        const x = 80 + (slot % 8) * 100;
        drawHero(ctx, x * sx, y * sy, hero, hero.id === selectedHeroId);
      }
    };
    paint();
    const observer = new ResizeObserver(paint);
    observer.observe(parent);
    return () => observer.disconnect();
  }, [heroes, selectedHeroId]);

  const hit = (clientX: number, clientY: number) => {
    const canvas = canvasRef.current;
    const parent = canvas?.parentElement;
    if (!parent) return;
    const rect = parent.getBoundingClientRect();
    const x = ((clientX - rect.left) / rect.width) * W;
    const y = ((clientY - rect.top) / rect.height) * H;
    const living = heroes.filter((hero) => hero.alive);
    const counts = { 1: 0, 2: 0, 3: 0 };
    for (const hero of living) {
      const slot = counts[hero.terrace]++;
      const hy = hero.terrace === 3 ? 130 : hero.terrace === 2 ? 300 : 500;
      const hx = 80 + (slot % 8) * 100;
      if (Math.abs(x - hx) < 22 && y < hy + 24 && y > hy - 52) {
        selectHero(hero.id);
        return;
      }
    }
    for (const pad of PADS) {
      if (x < pad.x || y < pad.y || x > pad.x + pad.w || y > pad.y + pad.h) continue;
      if (pad.id === "expedition") startExpedition();
      else if (pad.id === "plaza") openOverlay("summon");
      else if (pad.id === "smithy") openOverlay("smithy");
      else if (pad.id === "synthesis") openOverlay("synthesis");
      else if (pad.id === "promotion") openOverlay("promotion");
      else if (pad.id === "archive") openOverlay("memorial");
      else if (pad.id === "mess") openOverlay("gift");
      else if (pad.id === "yard" && selectedHeroId) assignStation(selectedHeroId, "training");
      else if (pad.id === "quarters" && selectedHeroId) setTerrace(selectedHeroId, 3);
      return;
    }
  };

  const rail: { label: string; run: () => void }[] = [
    { label: "Shift", run: advanceShift },
    { label: "Summon", run: () => openOverlay("summon") },
    { label: "Tower", run: () => openOverlay("tower") },
    { label: "Craft", run: () => openOverlay("craft") },
    { label: "Bonds", run: () => openOverlay("relations") },
    { label: "Codex", run: () => openOverlay("codex") },
    { label: "Memorial", run: () => openOverlay("memorial") },
    { label: "Synthesis", run: () => openOverlay("synthesis") },
    { label: "Promotion", run: () => openOverlay("promotion") },
    { label: "Smithy", run: () => openOverlay("smithy") },
    { label: "Gift", run: () => openOverlay("gift") },
    { label: "Altar", run: fuseStones },
  ];

  return (
    <div className="relative min-h-0 flex-1">
      <div
        className="absolute inset-0 bottom-16"
        onPointerDown={(event) => hit(event.clientX, event.clientY)}
      >
        <canvas ref={canvasRef} className="h-full w-full touch-none" />
      </div>
      <p className="pointer-events-none absolute bottom-16 left-3 right-3 truncate font-mono text-xs text-muted">
        {log[log.length - 1]?.text ?? "The citadel is listening."}
      </p>
      <div className="absolute inset-x-0 bottom-0 flex gap-2 overflow-x-auto border-t border-line bg-bg/90 p-2">
        {rail.map((item) => (
          <button
            key={item.label}
            type="button"
            onClick={item.run}
            className="min-h-12 shrink-0 rounded-lg border border-line bg-surface px-4 font-display text-lg text-fg"
          >
            {item.label}
          </button>
        ))}
      </div>
    </div>
  );
}

export type { FacilityId };
