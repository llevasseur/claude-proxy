import type { SidecarRateLimitObservation, SidecarRateLimitWindow } from './types.ts';

/**
 * Codex subscription windows, read from the `x-codex-{primary,secondary}-*` response headers
 * ChatGPT-backend traffic carries. Nothing polls for them (ADR 0081), so a reading is as old
 * as the last request through the proxy.
 */

const PACE_EXHAUSTED = 0.995;
const PACE_AGGRESSIVE = 1;
const PACE_ON_PACE = 0.8;
const MINUTE_MS = 60_000;

type HeaderMap = Readonly<Record<string, string | undefined>>;

/** Live traffic sends an absent window as empty-string headers rather than omitting them. */
function headerNumber(headers: HeaderMap, name: string): number | null {
  const value = headers[name]?.trim();
  if (value === undefined || value.length === 0) return null;
  return Number(value);
}

function headerWindow(headers: HeaderMap, position: 'primary' | 'secondary'): SidecarRateLimitWindow | null {
  const percentUsed = headerNumber(headers, `x-codex-${position}-used-percent`);
  const minutes = headerNumber(headers, `x-codex-${position}-window-minutes`);
  const resetAt = headerNumber(headers, `x-codex-${position}-reset-at`);
  if (percentUsed === null || !Number.isFinite(percentUsed) || percentUsed < 0 || percentUsed > 100) return null;
  if (minutes === null || !Number.isSafeInteger(minutes) || minutes <= 0) return null;
  if (resetAt !== null && (!Number.isSafeInteger(resetAt) || resetAt <= 0)) return null;
  return Object.freeze({ percentUsed, limitWindowSeconds: minutes * 60, resetAtEpochSeconds: resetAt });
}

/**
 * The derived numbers of one response's limit headers, or null when no usable window is
 * present. A lone secondary window is kept as the primary: windows are told apart by length. Malformed input is absent, never a guess. Header names must be lowercase.
 */
export function parseRateLimitHeaders(headers: HeaderMap): SidecarRateLimitObservation | null {
  const primary = headerWindow(headers, 'primary');
  const secondary = headerWindow(headers, 'secondary');
  const first = primary ?? secondary;
  if (first === null) return null;
  const planType = headers['x-codex-plan-type']?.trim();
  return Object.freeze({
    planType: planType === undefined || planType.length === 0 ? null : planType,
    primary: first,
    secondary: primary === null ? null : secondary,
  });
}

export type UsagePaceStatus = 'safe' | 'on-pace' | 'aggressive' | 'exhausted';

export interface UsagePace {
  readonly status: UsagePaceStatus;
  readonly elapsed: number;
  readonly projected: number | null;
  readonly exhaustsInMs: number | null;
  readonly blurb: string;
}

/** The fields of claude's `/api/usage` window meter that its readers draw. */
export interface UsageWindowMeter {
  readonly kind: string;
  readonly label: string;
  readonly utilization: number;
  readonly resetsAt: string | null;
  /** `reset` when the window has refilled since the reading, so 0% is inferred. */
  readonly source: 'headers' | 'reset';
  readonly coverage: 1;
  readonly pace: UsagePace;
}

export interface UsageMeters {
  readonly windows: readonly UsageWindowMeter[];
  /** Why `windows` is empty; null when it is not. */
  readonly unavailable: string | null;
  readonly observedAt: string | null;
}

/** Windows are named by length: which one arrives as `primary` is not fixed. */
function windowName(seconds: number) {
  const near = (nominal: number): boolean => Math.abs(seconds - nominal) <= nominal * 0.1;
  if (near(18_000)) return { kind: '5h', label: '5-hour window' };
  if (near(604_800)) return { kind: 'week', label: 'Weekly window' };
  if (near(86_400)) return { kind: 'day', label: 'Daily window' };
  return { kind: `${seconds}s`, label: `${formatDuration(seconds * 1000)} window` };
}

function formatDuration(ms: number): string {
  const total = Math.max(0, Math.round(ms / MINUTE_MS));
  const days = Math.floor(total / 1440);
  const hours = Math.floor((total % 1440) / 60);
  const minutes = total % 60;
  if (days > 0) return hours > 0 ? `${days}d ${hours}h` : `${days}d`;
  if (hours > 0) return minutes > 0 ? `${hours}h ${minutes}m` : `${hours}h`;
  return `${minutes}m`;
}

function percent(fraction: number): string {
  return `${Math.round(fraction * 100)}%`;
}

/** The same rule claude's `assessPace` applies, so one word means one thing in both tabs. */
function assessPace(label: string, utilization: number, windowMs: number, untilResetMs: number | null): UsagePace {
  const elapsed = untilResetMs === null ? 0 : Math.min(1, Math.max(0, 1 - untilResetMs / windowMs));
  const resetPhrase = untilResetMs === null ? 'no reset time reported' : `resets in ${formatDuration(untilResetMs)}`;
  if (utilization >= PACE_EXHAUSTED) {
    return Object.freeze({
      status: 'exhausted',
      elapsed,
      projected: utilization,
      exhaustsInMs: 0,
      blurb: `${label} allowance is spent — ${resetPhrase}. Requests will be refused until it resets.`,
    });
  }
  if (elapsed === 0) {
    return Object.freeze({
      status: 'safe',
      elapsed,
      projected: null,
      exhaustsInMs: null,
      blurb: `${percent(utilization)} of the ${label} allowance used — too early in the window to judge the rate.`,
    });
  }
  const projected = utilization / elapsed;
  const exhaustsInMs = utilization > 0 ? ((1 - utilization) * elapsed * windowMs) / utilization : null;
  if (projected >= PACE_AGGRESSIVE) {
    const cap = exhaustsInMs === null ? 'before it resets' : `in about ${formatDuration(exhaustsInMs)}`;
    return Object.freeze({
      status: 'aggressive',
      elapsed,
      projected,
      exhaustsInMs,
      blurb: `Using the ${label} allowance faster than it refills — ${percent(utilization)} spent with ${percent(1 - elapsed)} of the window left, so you'd hit the cap ${cap}. Ease off to stay under it.`,
    });
  }
  const lead = projected >= PACE_ON_PACE ? `Tracking close to the ${label} limit` : `Well inside the ${label} limit`;
  return Object.freeze({
    status: projected >= PACE_ON_PACE ? 'on-pace' : 'safe',
    elapsed,
    projected,
    exhaustsInMs,
    blurb: `${lead} — ${percent(utilization)} used, projecting about ${percent(projected)} by the time it ${resetPhrase}.`,
  });
}

/** An allowance that has refilled. Its next window is not open yet, so there is no reset or pace. */
function refilledMeter(kind: string, label: string): UsageWindowMeter {
  return Object.freeze({
    kind,
    label,
    utilization: 0,
    resetsAt: null,
    source: 'reset',
    coverage: 1,
    pace: Object.freeze({
      status: 'safe',
      elapsed: 0,
      projected: null,
      exhaustsInMs: null,
      blurb: `The ${label} has reset, and no Codex request has come through since.`,
    }),
  });
}

/**
 * Meters for the newest reading. A window whose reset has passed counts as full: no request has
 * come through since, or there would be a newer reading. Without a reset instant, a window counts
 * as reset once the reading is older than the window is long.
 */
export function buildUsageMeters(
  reading: Readonly<{ timestamp: string; rateLimit: SidecarRateLimitObservation }> | null,
  now: Date,
): UsageMeters {
  if (reading === null) {
    return Object.freeze({
      windows: [],
      unavailable: 'No GPT limits seen yet. They arrive with the next Codex request through the proxy.',
      observedAt: null,
    });
  }
  const nowMs = now.getTime();
  const observedMs = Date.parse(reading.timestamp);
  const { primary, secondary } = reading.rateLimit;
  const seen = secondary === null ? [primary] : [primary, secondary];
  seen.sort((a, b) => a.limitWindowSeconds - b.limitWindowSeconds);
  const windows: UsageWindowMeter[] = [];
  for (const window of seen) {
    const windowMs = window.limitWindowSeconds * 1000;
    const { kind, label } = windowName(window.limitWindowSeconds);
    const resetMs = window.resetAtEpochSeconds === null ? null : window.resetAtEpochSeconds * 1000;
    if ((resetMs ?? observedMs + windowMs) <= nowMs) {
      windows.push(refilledMeter(kind, label));
      continue;
    }
    const utilization = window.percentUsed / 100;
    windows.push(
      Object.freeze({
        kind,
        label,
        utilization,
        resetsAt: resetMs === null ? null : new Date(resetMs).toISOString(),
        source: 'headers',
        coverage: 1,
        pace: assessPace(label, utilization, windowMs, resetMs === null ? null : resetMs - nowMs),
      }),
    );
  }
  return Object.freeze({ windows: Object.freeze(windows), unavailable: null, observedAt: reading.timestamp });
}
