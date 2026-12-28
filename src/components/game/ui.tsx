import type { ReactNode } from "react";
import { Info, X } from "lucide-react";

/** Join conditional class names without pulling in a dependency. */
export function cx(...parts: Array<string | false | null | undefined>): string {
  return parts.filter(Boolean).join(" ");
}

export function clampPct(value: number, max = 100): number {
  if (!Number.isFinite(value) || max <= 0) return 0;
  return Math.max(0, Math.min(100, (value / max) * 100));
}

export function stars(count: number): string {
  return "★".repeat(Math.max(1, Math.min(7, Math.round(count))));
}

export function firstName(name: string): string {
  return name.split(" ")[0] || name;
}

export function formatClock(totalSeconds: number): string {
  const safe = Math.max(0, totalSeconds);
  const minutes = Math.floor(safe / 60);
  const seconds = Math.floor(safe % 60);
  return `${minutes}:${seconds.toString().padStart(2, "0")}`;
}

const OBJECTIVE_LABELS: Record<string, string> = {
  annihilation: "Annihilation",
  siege: "Siege Defense",
  escort: "Escort",
  infiltrate: "Infiltration",
  subjugation: "Boss Subjugation",
  boss: "Boss Subjugation",
};

export function objectiveLabel(objective: string): string {
  return OBJECTIVE_LABELS[objective] ?? objective.charAt(0).toUpperCase() + objective.slice(1);
}

export const TERRACE_NAMES: Record<number, string> = {
  1: "Lower Courtyard",
  2: "Middle Terrace",
  3: "High Keep",
};

export const STATION_NAMES: Record<string, string> = {
  idle: "Idle",
  training: "Training Yard",
  smithy: "Smithy",
  mess: "Mess Hall",
  alchemy: "Alchemy Bench",
  tactics: "Tactical Post",
  infirmary: "Infirmary",
};

type MeterProps = {
  label: string;
  value: number;
  max?: number;
  tone?: string;
  display?: string;
  title?: string;
};

/** Compact labelled progress bar used across dossier, squad cards and forecasts. */
export function Meter({ label, value, max = 100, tone = "bg-cyan", display, title }: MeterProps) {
  const pct = clampPct(value, max);
  return (
    <div title={title} className="min-w-0">
      <div className="flex items-baseline justify-between gap-2 font-mono text-xs leading-none">
        <span className="truncate text-muted">{label}</span>
        <span className="shrink-0 text-fg">{display ?? `${Math.round(value)}`}</span>
      </div>
      <div className="m-bar mt-1.5">
        <span className={cx("m-bar-fill", tone)} style={{ width: `${pct}%` }} />
      </div>
    </div>
  );
}

type OverlayShellProps = {
  eyebrow?: string;
  title: string;
  icon?: ReactNode;
  onClose: () => void;
  closeLabel: string;
  children: ReactNode;
  size?: string;
  align?: "center" | "bottom";
};

/** Shared modal frame: scrollable body, fixed header, 48 px close target. */
export function OverlayShell({
  eyebrow,
  title,
  icon,
  onClose,
  closeLabel,
  children,
  size = "max-w-2xl",
  align = "center",
}: OverlayShellProps) {
  return (
    <section
      role="dialog"
      aria-modal="true"
      aria-label={title}
      className={cx(
        "m-anim-fade absolute inset-0 z-40 flex justify-center bg-bg/80 backdrop-blur-sm",
        align === "bottom" ? "items-end sm:items-center sm:p-4 md:p-6" : "items-center p-3 md:p-6",
      )}
    >
      <div
        className={cx(
          "m-panel m-anim-rise",
          size,
          align === "bottom" ? "max-h-[90%] rounded-b-none sm:rounded-b-xl" : "max-h-full",
        )}
      >
        <header className="m-panel-head">
          <div className="min-w-0">
            {eyebrow ? <p className="m-eyebrow truncate">{eyebrow}</p> : null}
            <h2 className={cx("m-title flex min-w-0 items-center gap-2", eyebrow && "mt-1")}>
              {icon ? <span className="shrink-0">{icon}</span> : null}
              <span className="truncate">{title}</span>
            </h2>
          </div>
          <button type="button" onClick={onClose} className="m-iconbtn" aria-label={closeLabel}>
            <X size={20} />
          </button>
        </header>
        <div className="m-panel-body">{children}</div>
      </div>
    </section>
  );
}

/** Small inline explanatory line (blocked reasons, hints, footnotes). */
export function Hint({
  children,
  tone = "text-muted",
  className,
}: {
  children: ReactNode;
  tone?: string;
  className?: string;
}) {
  return (
    <p className={cx("flex items-start gap-1.5 text-xs leading-snug", tone, className)}>
      <Info size={13} className="mt-0.5 shrink-0" aria-hidden="true" />
      <span className="min-w-0">{children}</span>
    </p>
  );
}

/** Resource chip used in panel headers so costs can be compared with stock. */
export function ResChip({
  icon,
  label,
  value,
  tone = "text-fg",
  short = false,
}: {
  icon: ReactNode;
  label: string;
  value: string | number;
  tone?: string;
  short?: boolean;
}) {
  return (
    <span className="m-chip">
      <span className="text-muted" aria-hidden="true">
        {icon}
      </span>
      {short ? null : <span className="text-muted">{label}</span>}
      <span className={cx("font-semibold", tone)}>{value}</span>
    </span>
  );
}

/** Section eyebrow inside a panel body. */
export function SectionLabel({ children, right }: { children: ReactNode; right?: ReactNode }) {
  return (
    <div className="mb-2 flex items-baseline justify-between gap-2">
      <h3 className="font-mono text-xs font-medium uppercase tracking-[0.18em] text-muted">{children}</h3>
      {right ? <span className="font-mono text-xs text-muted">{right}</span> : null}
    </div>
  );
}
