import fs from 'node:fs';
import path from 'node:path';
import type { JsonValue } from './json.ts';
import type { HeaderBag } from './wire.ts';

/**
 * Anthropic's own usage figures, polled and written next to the logs.
 *
 * The endpoint needs the user's OAuth token, which this proxy already forwards, so
 * the poll lives here and only the resulting numbers reach disk. The token is never
 * written, logged, or exported.
 */

const USAGE_URL = 'https://api.anthropic.com/api/oauth/usage';

/** File the server reads. Writing it also wakes the existing log-dir SSE watcher. */
export const LIVE_USAGE_FILE = 'usage-live.json';

/**
 * Just enough of `fetch` to poll with — so a test can hand over a stub without
 * building a whole `Response`. `globalThis.fetch` satisfies it.
 */
export type FetchLike = (
  url: string,
  init?: { headers?: Record<string, string>; signal?: AbortSignal },
) => Promise<{
  ok: boolean;
  status: number;
  json: () => Promise<JsonValue>;
  headers?: { get: (name: string) => string | null };
}>;

/** `globalThis.fetch` as a {@link FetchLike}, whose `json()` promises a `JsonValue`. */
const nativeFetch: FetchLike = async (url, init) => {
  const res = await globalThis.fetch(url, init);
  // SAFETY: `res.json()` is `JSON.parse` of the response text, so every value it can
  // settle to is a `JsonValue`; it is typed `unknown` only because a body may be any.
  return { ok: res.ok, status: res.status, headers: res.headers, json: () => res.json() as Promise<JsonValue> };
};

/** One forwarded credential, as the poll and a keep-alive ping both need it. */
interface Credentials {
  authorization: string;
  beta: string | undefined;
}

/** Newest forwarded credentials, in memory only. What the usage poll authenticates with. */
let auth: Credentials | null = null;

/**
 * The newest bearer seen for each `account_uuid`, in memory only.
 *
 * A keep-alive ping reads this rather than the credential captured with its own entry.
 * A warm entry exists precisely because its session went quiet, so the bearer stored
 * alongside it ages with nothing to refresh it — while another session live on the same
 * account keeps this one current. Measured on one archived day: 52 distinct sessions on
 * a single account, and never a gap above 29.2 minutes against a 50-minute ping
 * interval. See ADR 0076.
 *
 * Never written, logged, or exported as a value — only {@link bearerForAccount} reads
 * it, and a proxy restart clears it.
 */
const byAccount = new Map<string, Credentials>();

/**
 * Remember the OAuth bearer off a forwarded request. API keys are ignored: the
 * endpoint is OAuth-only, and an `x-api-key` account has real headers instead.
 *
 * `account` is `metadata.user_id.account_uuid` when the caller has it, and widens this
 * from one global bearer to one per account without changing what the poll sees: the
 * global is still set on every call, so a caller that passes no account behaves exactly
 * as it did before the account-keyed store existed.
 */
export function noteAuth(headers: HeaderBag | undefined | null, account: string | null = null): void {
  const raw = headers?.authorization ?? headers?.Authorization;
  const value = Array.isArray(raw) ? raw[0] : raw;
  if (value === undefined || !/^Bearer\s+\S/i.test(value)) return;
  const beta = headers?.['anthropic-beta'];
  const credentials: Credentials = { authorization: value, beta: Array.isArray(beta) ? beta.join(', ') : beta };
  auth = credentials;
  if (account) byAccount.set(account, credentials);
}

/** Test seam. */
export function resetAuth(): void {
  auth = null;
  byAccount.clear();
}

export function hasAuth(): boolean {
  return auth !== null;
}

/**
 * The newest bearer held for one account, or null when none is held for it.
 *
 * **There is no cross-account fallback, and an entry with no account of its own gets
 * nothing.** Borrowing a different account's token is the objection ADR 0076 scopes
 * against, so falling back to the global {@link auth} here would reintroduce exactly
 * what the scoping exists to prevent. An entry that gets null stops and reports
 * `no-credential` rather than pinging with a token that was never its own.
 */
export function bearerForAccount(account: string | null): string | null {
  if (!account) return null;
  return byAccount.get(account)?.authorization ?? null;
}

/** What one poll came to. `bearer` names the credential an HTTP answer was given for. */
export type PollOutcome =
  | { kind: 'ok' }
  | { kind: 'no-credential' }
  | { kind: 'http'; status: number; retryAfterMs: number | null; bearer: string }
  | { kind: 'error'; message: string };

/**
 * `Retry-After` in milliseconds: delta-seconds or an HTTP date, null when absent or
 * unreadable. A date already past reads as zero.
 */
export function parseRetryAfter(value: string | null | undefined, now: number = Date.now()): number | null {
  if (value == null) return null;
  const trimmed = value.trim();
  if (/^\d+$/.test(trimmed)) return Number(trimmed) * 1000;
  const at = Date.parse(trimmed);
  return Number.isNaN(at) ? null : Math.max(0, at - now);
}

/** The headers the usage endpoint is asked with. */
type UsageHeaders = { authorization: string; 'content-type': string; 'anthropic-beta'?: string };

/** Poll once and write `<logDir>/usage-live.json` on success, reporting what happened. */
export async function pollUsage(logDir: string, fetchImpl: FetchLike = nativeFetch): Promise<PollOutcome> {
  if (!auth) return { kind: 'no-credential' };
  const bearer = auth.authorization;
  const headers: UsageHeaders = { authorization: bearer, 'content-type': 'application/json' };
  if (auth.beta) headers['anthropic-beta'] = auth.beta;
  let payload: JsonValue;
  try {
    const res = await fetchImpl(USAGE_URL, { headers, signal: AbortSignal.timeout(5000) });
    if (!res.ok) {
      return {
        kind: 'http',
        status: res.status,
        retryAfterMs: parseRetryAfter(res.headers?.get('retry-after')),
        bearer,
      };
    }
    payload = await res.json();
  } catch (cause) {
    // Never interpolate the error's request context — it can carry the token.
    return { kind: 'error', message: errorMessage(cause) };
  }
  try {
    fs.mkdirSync(logDir, { recursive: true });
    const dest = path.join(logDir, LIVE_USAGE_FILE);
    const tmp = `${dest}.tmp`;
    fs.writeFileSync(tmp, JSON.stringify({ fetchedAt: new Date().toISOString(), payload }));
    fs.renameSync(tmp, dest);
    return { kind: 'ok' };
  } catch (cause) {
    return { kind: 'error', message: `write failed: ${errorMessage(cause)}` };
  }
}

/**
 * Poll once, as {@link pollUsage}, answering only whether a reading was written. A failed
 * poll leaves the previous file alone — a stale reading still carries a usable reset instant.
 */
export async function pollOnce(logDir: string, fetchImpl: FetchLike = nativeFetch): Promise<boolean> {
  return (await pollUsage(logDir, fetchImpl)).kind === 'ok';
}

/** Where the schedule stands between polls. */
export interface PollSchedule {
  /** Consecutive failures that back the interval off. */
  failures: number;
  /** A bearer the endpoint answered 401 to. No poll is sent while it is still the newest one. */
  rejectedBearer: string | null;
  /** The last status logged, so a run of identical failures logs once. */
  lastLogged: string | null;
}

export const initialSchedule = (): PollSchedule => ({ failures: 0, rejectedBearer: null, lastLogged: null });

export const BACKOFF_CAP_MS = 30 * 60_000;
/** A `Retry-After` past this is treated as this; nothing here should go quiet for a day. */
const RETRY_AFTER_CAP_MS = 6 * 60 * 60_000;

/** What {@link nextPoll} decides: the next schedule, the wait before the next tick, and at most one line to log. */
export interface PollStep {
  schedule: PollSchedule;
  delayMs: number;
  log: string | null;
}

/**
 * Advance the schedule by one poll's outcome.
 *
 * A 401 pauses rather than backs off: retrying a rejected token can never succeed, and the
 * only cure is a fresh bearer arriving through {@link noteAuth}. Every other failure doubles
 * the wait from `intervalMs` up to {@link BACKOFF_CAP_MS}, stretched further by a `Retry-After`.
 * Without that, a 429 retried every minute keeps the rate limit's window full for good.
 */
export function nextPoll(schedule: PollSchedule, outcome: PollOutcome, intervalMs: number): PollStep {
  if (outcome.kind === 'no-credential') return { schedule, delayMs: intervalMs, log: null };
  if (outcome.kind === 'ok') {
    const log = schedule.lastLogged ? 'usage poll recovered' : null;
    return { schedule: initialSchedule(), delayMs: intervalMs, log };
  }
  const status = outcome.kind === 'http' ? `HTTP ${outcome.status}` : outcome.message;
  const fresh = status !== schedule.lastLogged;
  if (outcome.kind === 'http' && outcome.status === 401) {
    const next = { failures: 0, rejectedBearer: outcome.bearer, lastLogged: status };
    const log = fresh ? 'usage poll paused: HTTP 401, waiting for a fresh token' : null;
    return { schedule: next, delayMs: intervalMs, log };
  }
  const failures = schedule.failures + 1;
  const backoff = Math.min(intervalMs * 2 ** failures, BACKOFF_CAP_MS);
  const retryAfter =
    outcome.kind === 'http' && outcome.retryAfterMs != null ? Math.min(outcome.retryAfterMs, RETRY_AFTER_CAP_MS) : 0;
  const delayMs = Math.max(backoff, retryAfter);
  const next = { failures, rejectedBearer: null, lastLogged: status };
  const log = fresh ? `usage poll failed: ${status}, backing off (next in ${Math.round(delayMs / 1000)}s)` : null;
  return { schedule: next, delayMs, log };
}

/** A caught value is `unknown`; this is the message it would have shown. */
function errorMessage(cause: unknown): string {
  if (cause instanceof Error) return cause.message;
  // SAFETY: claims only that `message` may be there — `?.` covers a `null` throw and
  // the fallback covers a value carrying no message.
  return (cause as { message?: string } | null)?.message ?? 'unknown error';
}

/**
 * Poll every `intervalMs` for as long as the proxy runs, backing off on failure and pausing
 * on a rejected token (see {@link nextPoll}). Unref'd, so it never holds the process open.
 */
export function startUsagePolling(
  logDir: string,
  { intervalMs = 60_000, fetchImpl }: { intervalMs?: number; fetchImpl?: FetchLike } = {},
): () => void {
  let schedule = initialSchedule();
  let timer: ReturnType<typeof setTimeout> | null = null;
  let stopped = false;
  const arm = (delayMs: number) => {
    if (stopped) return;
    timer = setTimeout(tick, delayMs);
    timer.unref?.();
  };
  const tick = async () => {
    // Paused on a 401 until a request hands over a different bearer: a cheap check, no request.
    if (schedule.rejectedBearer !== null && auth?.authorization === schedule.rejectedBearer) {
      arm(intervalMs);
      return;
    }
    const outcome = await pollUsage(logDir, fetchImpl ?? nativeFetch);
    const step = nextPoll(schedule, outcome, intervalMs);
    schedule = step.schedule;
    if (step.log) console.warn(`[agent-proxy] ${step.log}`);
    arm(step.delayMs);
  };
  arm(intervalMs);
  return () => {
    stopped = true;
    if (timer) clearTimeout(timer);
  };
}
