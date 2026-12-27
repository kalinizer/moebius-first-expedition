import { useEffect, useRef, useState } from "react";
import { useGame } from "@/game/store";
import type { CombatUnit } from "@/game/types";

function drawUnit(ctx: CanvasRenderingContext2D, unit: CombatUnit, w: number, h: number) {
  const x = (unit.x / 100) * w;
  const y = (unit.y / 100) * h;
  const scale = unit.boss ? 1.6 : 1;
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(unit.facing, 1);
  if (unit.flash > 0) ctx.globalAlpha = 0.65;
  ctx.fillStyle = unit.side === "hero" ? "#38BDF8" : unit.boss ? "#F43F5E" : "#A16207";
  if (unit.hp <= 0) ctx.fillStyle = "#2B3544";
  ctx.fillRect(-8 * scale, -26 * scale, 16 * scale, 24 * scale);
  ctx.fillStyle = unit.side === "hero" ? "#E8EEF6" : "#FBBF24";
  ctx.fillRect(-6 * scale, -36 * scale, 12 * scale, 10 * scale);
  if (unit.anim === "weapon_swing" || unit.anim === "attack") {
    ctx.fillStyle = "#FBBF24";
    ctx.fillRect(8 * scale, -20 * scale, 14 * scale, 3 * scale);
  }
  ctx.restore();
  ctx.fillStyle = "#E8EEF6";
  ctx.font = "11px IBM Plex Mono, monospace";
  ctx.textAlign = "center";
  ctx.fillText(unit.name.split(" ")[0] ?? unit.name, x, y + 16);
  const ratio = Math.max(0, unit.hp / unit.maxHp);
  ctx.fillStyle = "#0E1218";
  ctx.fillRect(x - 16, y - 46, 32, 4);
  ctx.fillStyle = ratio < 0.15 ? "#F43F5E" : "#34D399";
  ctx.fillRect(x - 16, y - 46, 32 * ratio, 4);
  if (unit.refusal) {
    ctx.fillStyle = "#F43F5E";
    ctx.fillText(unit.refusal, x, y - 54);
  }
}

export function CombatStage() {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const combat = useGame((state) => state.combat);
  const combatTick = useGame((state) => state.combatTick);
  const setSlowMo = useGame((state) => state.setSlowMo);
  const issueArrow = useGame((state) => state.issueArrow);
  const rally = useGame((state) => state.rally);
  const evacuate = useGame((state) => state.evacuate);
  const focusFire = useGame((state) => state.focusFire);
  const useTonic = useGame((state) => state.useTonic);
  const [focus, setFocus] = useState<string | null>(null);
  const drag = useRef<{ x: number; y: number; px: number; py: number } | null>(null);

  useEffect(() => {
    let raf = 0;
    let last = performance.now();
    const loop = (now: number) => {
      const dt = Math.min(0.05, (now - last) / 1000);
      last = now;
      const live = useGame.getState().combat;
      if (live?.status === "live") useGame.getState().combatTick(dt);
      const canvas = canvasRef.current;
      const ctx = canvas?.getContext("2d");
      const current = useGame.getState().combat;
      if (canvas && ctx && current) {
        const parent = canvas.parentElement;
        if (parent) {
          const rect = parent.getBoundingClientRect();
          const dpr = Math.min(window.devicePixelRatio || 1, 2);
          if (canvas.width !== Math.floor(rect.width * dpr)) {
            canvas.width = Math.max(1, Math.floor(rect.width * dpr));
            canvas.height = Math.max(1, Math.floor(rect.height * dpr));
          }
          ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
          ctx.fillStyle = current.tint || "#1c1612";
          ctx.fillRect(0, 0, rect.width, rect.height);
          ctx.strokeStyle = "#3f2e22";
          for (let i = 0; i < 8; i++) ctx.strokeRect(20, 30 + i * 8, rect.width - 40, 2);
          ctx.fillStyle = "#3a2a1c";
          ctx.fillRect(rect.width * 0.62, 40, 18, rect.height - 80);
          if (current.rally) {
            ctx.strokeStyle = "#FBBF24";
            ctx.beginPath();
            ctx.arc((current.rally.x / 100) * rect.width, (current.rally.y / 100) * rect.height, 46, 0, Math.PI * 2);
            ctx.stroke();
          }
          if (current.portal) {
            ctx.fillStyle = "#34D399";
            ctx.fillRect((current.portal.x / 100) * rect.width - 10, (current.portal.y / 100) * rect.height - 24, 20, 48);
          }
          for (const unit of current.units) drawUnit(ctx, unit, rect.width, rect.height);
          ctx.fillStyle = current.slowMo ? "#38BDF8" : "transparent";
          ctx.globalAlpha = 0.08;
          ctx.fillRect(0, 0, rect.width, rect.height);
          ctx.globalAlpha = 1;
        }
      }
      raf = requestAnimationFrame(loop);
    };
    raf = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(raf);
  }, [combatTick]);

  if (!combat) return null;
  const squad = combat.units.filter((unit) => unit.side === "hero");
  const active = focus ?? squad.find((unit) => unit.hp > 0)?.heroId ?? null;

  const point = (event: React.PointerEvent<HTMLCanvasElement>) => {
    const rect = event.currentTarget.getBoundingClientRect();
    return {
      x: ((event.clientX - rect.left) / rect.width) * 100,
      y: ((event.clientY - rect.top) / rect.height) * 100,
      px: event.clientX,
      py: event.clientY,
    };
  };

  return (
    <div className="relative min-h-0 flex-1">
      <canvas
        ref={canvasRef}
        className="absolute inset-0 h-full w-full touch-none"
        onPointerDown={(event) => {
          if (combat.status !== "live") return;
          setSlowMo(true);
          const p = point(event);
          drag.current = p;
        }}
        onPointerUp={(event) => {
          if (combat.status !== "live") return;
          const start = drag.current;
          const p = point(event);
          setSlowMo(false);
          drag.current = null;
          if (!start) return;
          const moved = Math.hypot(event.clientX - start.px, event.clientY - start.py);
          if (moved > 18 && active) issueArrow(active, p.x, p.y);
          else rally(p.x, p.y);
        }}
        onPointerCancel={() => {
          setSlowMo(false);
          drag.current = null;
        }}
      />
      <div className="pointer-events-none absolute left-3 top-3 font-mono text-xs">
        <p className="text-cyan">{combat.title}</p>
        <p>{combat.objective} · {Math.max(0, combat.timeLeft).toFixed(0)}s · CE {Math.round(combat.ce)}</p>
        <p className="text-muted">{combat.slowMo ? "SLOW 0.25x" : "REALTIME"}</p>
      </div>
      <div className="absolute bottom-0 left-0 right-0 flex flex-wrap items-end gap-2 bg-bg/80 p-2">
        {squad.map((unit) => (
          <button
            key={unit.id}
            type="button"
            onClick={() => unit.heroId && setFocus(unit.heroId)}
            className={`min-h-12 min-w-12 border px-2 text-left font-mono text-xs ${unit.heroId === active ? "border-cyan" : "border-line"}`}
          >
            <span className="block">{unit.name.split(" ")[0]}</span>
            <span className={unit.hp <= 0 ? "text-crimson" : "text-emerald"}>{Math.max(0, Math.round(unit.hp))}</span>
          </button>
        ))}
        <button type="button" className="min-h-12 border border-gold px-3 text-gold" onClick={() => rally(30, 50)}>
          Rally 40
        </button>
        <button type="button" className="min-h-12 border border-cyan px-3" onClick={() => focusFire(70, 50)}>
          Focus 30
        </button>
        <button type="button" className="min-h-12 border border-violet px-3 text-violet" onClick={useTonic}>
          Tonic
        </button>
        <button type="button" className="min-h-12 border border-emerald px-3 text-emerald" onClick={evacuate}>
          Evacuate 80
        </button>
      </div>
      <ul className="pointer-events-none absolute right-3 top-3 max-w-xs font-mono text-xs text-muted">
        {combat.log.slice(-4).map((line, index) => (
          <li key={`${index}-${line}`}>{line}</li>
        ))}
      </ul>
    </div>
  );
}
