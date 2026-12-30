import { priceByCategory } from './pricing.ts';
import { DEFAULT_REPORT_TIMEZONE, formatReportDate } from './today.ts';
import type { SanitizedAuditSidecarV1 } from './types.ts';

/** One day in the shape of claude's `/api/trends` digests, so the notch reads both alike. */
export interface DayDigest {
  readonly date: string;
  readonly requestCount: number;
  readonly tokens: Readonly<{
    input: number;
    output: number;
    cacheRead: number;
    cacheCreation: number;
    /** All input, cached or not. */
    realInput: number;
  }>;
  readonly cost: Readonly<{ input: number; output: number; cacheWrite: number; cacheRead: number; total: number }>;
  readonly models: Readonly<Record<string, number>>;
  /** Requests whose model has no catalogue price. Their cost is missing from `cost`. */
  readonly unpricedRequests: number;
}

interface Totals {
  requestCount: number;
  freshInput: number;
  cachedInput: number;
  output: number;
  costInput: number;
  costCached: number;
  costOutput: number;
  costTotal: number;
  unpriced: number;
  readonly models: Map<string, number>;
}

function emptyTotals(): Totals {
  return {
    requestCount: 0,
    freshInput: 0,
    cachedInput: 0,
    output: 0,
    costInput: 0,
    costCached: 0,
    costOutput: 0,
    costTotal: 0,
    unpriced: 0,
    models: new Map(),
  };
}

function add(totals: Totals, event: SanitizedAuditSidecarV1): void {
  const { usage } = event;
  totals.requestCount += 1;
  totals.freshInput += usage.inputTokens - usage.cachedInputTokens;
  totals.cachedInput += usage.cachedInputTokens;
  totals.output += usage.outputTokens;
  totals.models.set(event.model, (totals.models.get(event.model) ?? 0) + 1);
  if (event.cost === null) {
    // A refused request spent nothing, so no price is missing.
    if (usage.totalTokens > 0) totals.unpriced += 1;
    return;
  }
  const amount = Number(event.cost.amountUsd);
  totals.costTotal += amount;
  // The recorded amount stands even when the catalogue has moved since: the split only
  // apportions it.
  const split = priceByCategory(event.model, usage);
  const sum = split === null ? 0 : split.input + split.cachedInput + split.output;
  if (split === null || sum === 0) {
    totals.costInput += amount;
    return;
  }
  totals.costInput += (amount * split.input) / sum;
  totals.costCached += (amount * split.cachedInput) / sum;
  totals.costOutput += (amount * split.output) / sum;
}

/** Digests by report day, oldest first. Days without a request are absent. */
export function buildDayDigests(
  events: readonly SanitizedAuditSidecarV1[],
  timeZone = DEFAULT_REPORT_TIMEZONE,
): readonly DayDigest[] {
  const days = new Map<string, Totals>();
  for (const event of events) {
    const date = formatReportDate(Date.parse(event.timestamp), timeZone);
    const totals = days.get(date) ?? emptyTotals();
    days.set(date, totals);
    add(totals, event);
  }
  return Object.freeze(
    [...days]
      .sort(([a], [b]) => (a < b ? -1 : 1))
      .map(([date, totals]) =>
        Object.freeze({
          date,
          requestCount: totals.requestCount,
          tokens: Object.freeze({
            input: totals.freshInput,
            output: totals.output,
            cacheRead: totals.cachedInput,
            cacheCreation: 0,
            realInput: totals.freshInput + totals.cachedInput,
          }),
          cost: Object.freeze({
            input: totals.costInput,
            output: totals.costOutput,
            cacheWrite: 0,
            cacheRead: totals.costCached,
            total: totals.costTotal,
          }),
          models: Object.freeze(Object.fromEntries(totals.models)),
          unpricedRequests: totals.unpriced,
        }),
      ),
  );
}
