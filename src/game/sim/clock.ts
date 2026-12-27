/** In-world clock. Hours wrap at midnight; extra hours become days. */

const HOURS_PER_DAY = 24;

export function clockLabel(day: number, hour: number): string {
  const padded = String(Math.trunc(hour)).padStart(2, "0");
  return `Day ${day} · ${padded}:00`;
}

export function advanceHours(
  day: number,
  hour: number,
  hours: number,
): { day: number; hour: number } {
  const total = hour + hours;
  const extraDays = Math.floor(total / HOURS_PER_DAY);
  const nextHour = mod(total, HOURS_PER_DAY);
  return { day: day + extraDays, hour: nextHour };
}

function mod(value: number, modulus: number): number {
  return ((value % modulus) + modulus) % modulus;
}
