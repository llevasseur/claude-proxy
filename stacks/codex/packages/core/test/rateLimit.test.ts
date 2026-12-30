import { describe, expect, it } from 'vitest';
import { buildDayDigests, buildUsageMeters, estimateUsageCost, parseRateLimitHeaders } from '../src/index.ts';
import type { SanitizedAuditSidecarV1, SidecarRateLimitObservation } from '../src/types.ts';

const now = new Date('2026-12-30T12:00:00.000Z');
const HOUR = 3600;
const epoch = (secondsFromNow: number): number => now.getTime() / 1000 + secondsFromNow;

/** The header set a live ChatGPT Plus response carried on 2026-12-30, percentages aside. */
const liveHeaders = {
  'x-codex-active-limit': 'premium',
  'x-codex-plan-type': 'plus',
  'x-codex-primary-used-percent': '42.5',
  'x-codex-primary-window-minutes': '300',
  'x-codex-primary-reset-after-seconds': '17462',
  'x-codex-primary-reset-at': '1798657616',
  'x-codex-secondary-used-percent': '10',
  'x-codex-secondary-window-minutes': '10080',
  'x-codex-secondary-reset-at': '1799244416',
};

function reading(rateLimit: Partial<SidecarRateLimitObservation>, timestamp = '2026-12-30T11:00:00.000Z') {
  return {
    timestamp,
    rateLimit: {
      planType: 'plus',
      primary: { percentUsed: 20, limitWindowSeconds: 18_000, resetAtEpochSeconds: epoch(2.5 * HOUR) },
      secondary: { percentUsed: 60, limitWindowSeconds: 604_800, resetAtEpochSeconds: epoch(84 * HOUR) },
      ...rateLimit,
    },
  };
}

describe('limit headers', () => {
  it('reads both windows and the plan', () => {
    expect(parseRateLimitHeaders(liveHeaders)).toEqual({
      planType: 'plus',
      primary: { percentUsed: 42.5, limitWindowSeconds: 18_000, resetAtEpochSeconds: 1_798_657_616 },
      secondary: { percentUsed: 10, limitWindowSeconds: 604_800, resetAtEpochSeconds: 1_799_244_416 },
    });
  });

  it('treats empty-string headers as an absent window', () => {
    expect(
      parseRateLimitHeaders({
        ...liveHeaders,
        'x-codex-secondary-used-percent': '',
        'x-codex-secondary-window-minutes': '',
        'x-codex-secondary-reset-at': '',
      })?.secondary,
    ).toBeNull();
  });

  it.each([
    ['no headers', {}],
    ['a percentage over 100', { ...liveHeaders, 'x-codex-primary-used-percent': '101' }],
    ['a non-numeric percentage', { ...liveHeaders, 'x-codex-primary-used-percent': 'lots' }],
    ['a missing window length', { ...liveHeaders, 'x-codex-primary-window-minutes': undefined }],
    ['a zero window length', { ...liveHeaders, 'x-codex-primary-window-minutes': '0' }],
    ['a malformed reset', { ...liveHeaders, 'x-codex-primary-reset-at': '-5' }],
  ])('reads nothing from %s', (_label, headers) => {
    const lone = { ...headers, 'x-codex-secondary-used-percent': '' };
    expect(parseRateLimitHeaders(lone)).toBeNull();
  });

  it('keeps a lone secondary window', () => {
    expect(parseRateLimitHeaders({ ...liveHeaders, 'x-codex-primary-used-percent': '' })).toMatchObject({
      primary: { percentUsed: 10, limitWindowSeconds: 604_800 },
      secondary: null,
    });
  });
});

describe('usage meters', () => {
  it('paces each window against its elapsed share', () => {
    const meters = buildUsageMeters(reading({}), now);
    expect(meters).toMatchObject({ unavailable: null, observedAt: '2026-12-30T11:00:00.000Z' });
    expect(meters.windows).toMatchObject([
      { kind: '5h', utilization: 0.2, pace: { status: 'safe', elapsed: 0.5, projected: 0.4 } },
      { kind: 'week', utilization: 0.6, pace: { status: 'aggressive', elapsed: 0.5, projected: 1.2 } },
    ]);
  });

  it('names windows by length, whichever position they arrive in', () => {
    const { primary, secondary } = reading({}).rateLimit;
    if (secondary === null) throw new Error('the fixture carries both windows');
    const meters = buildUsageMeters(reading({ primary: secondary, secondary: primary }), now);
    expect(meters.windows.map((window) => window.kind)).toEqual(['5h', 'week']);
  });

  it('reports a spent allowance', () => {
    const primary = { percentUsed: 100, limitWindowSeconds: 18_000, resetAtEpochSeconds: epoch(HOUR) };
    expect(buildUsageMeters(reading({ primary }), now).windows[0]?.pace.status).toBe('exhausted');
  });

  it('shows a window that has reset since the reading as full', () => {
    const primary = { percentUsed: 90, limitWindowSeconds: 18_000, resetAtEpochSeconds: epoch(-1) };
    const meters = buildUsageMeters(reading({ primary }), now);
    expect(meters.windows).toMatchObject([
      { kind: '5h', utilization: 0, resetsAt: null, source: 'reset', pace: { status: 'safe', projected: null } },
      { kind: 'week', utilization: 0.6, source: 'headers' },
    ]);
  });

  it('explains an empty panel', () => {
    expect(buildUsageMeters(null, now)).toMatchObject({
      windows: [],
      unavailable: expect.stringContaining('No GPT limits seen yet'),
    });
  });

  it('treats a window with no reset time as reset once the reading outlives it', () => {
    const primary = { percentUsed: 90, limitWindowSeconds: 18_000, resetAtEpochSeconds: null };
    const old = buildUsageMeters(reading({ primary, secondary: null }, '2026-12-29T11:00:00.000Z'), now);
    expect(old).toMatchObject({ unavailable: null, windows: [{ kind: '5h', utilization: 0, source: 'reset' }] });
  });
});

describe('day digests', () => {
  const event = (timestamp: string, model: string, cost: SanitizedAuditSidecarV1['cost']): SanitizedAuditSidecarV1 => ({
    schemaVersion: 1,
    recordId: timestamp,
    timestamp,
    model,
    endpoint: '/backend-api/codex/responses',
    responseStatus: 200,
    requestId: null,
    usage: {
      inputTokens: 1_000_000,
      cachedInputTokens: 500_000,
      outputTokens: 100_000,
      reasoningOutputTokens: 0,
      totalTokens: 1_100_000,
    },
    cost,
    costUnavailableReason: cost === null ? { code: 'unknown-model', model } : null,
    rateLimit: null,
  });
  const usd = (amountUsd: string) => ({ currency: 'USD' as const, amountUsd, catalogueVersion: 'test' });

  it('groups by report day and splits the recorded cost across its parts', () => {
    const digests = buildDayDigests(
      [
        event('2026-12-30T03:00:00.000Z', 'gpt-5', usd('3.375')),
        event('2026-12-30T15:00:00.000Z', 'gpt-5', usd('1.6875')),
      ],
      'America/New_York',
    );
    expect(digests.map((digest) => digest.date)).toEqual(['2026-12-29', '2026-12-30']);
    // Twice the catalogue price: the recorded amount wins and only its split is derived.
    expect(digests[0]?.cost.total).toBeCloseTo(3.375);
    expect(digests[0]?.cost.input).toBeCloseTo(1.25);
    expect(digests[0]?.cost.cacheRead).toBeCloseTo(0.125);
    expect(digests[0]?.cost.output).toBeCloseTo(2);
    expect(digests[1]?.tokens).toEqual({
      input: 500_000,
      output: 100_000,
      cacheRead: 500_000,
      cacheCreation: 0,
      realInput: 1_000_000,
    });
  });

  it('counts requests it could not price instead of hiding them', () => {
    const [digest] = buildDayDigests([event('2026-12-30T15:00:00.000Z', 'gpt-99', null)]);
    expect(digest).toMatchObject({ requestCount: 1, unpricedRequests: 1, models: { 'gpt-99': 1 } });
    expect(digest?.cost.total).toBe(0);
  });

  it('prices a refused request at nothing, whatever its model', () => {
    const usage = { inputTokens: 0, cachedInputTokens: 0, outputTokens: 0, reasoningOutputTokens: 0, totalTokens: 0 };
    expect(estimateUsageCost('gpt-99', usage)).toMatchObject({ cost: { amountUsd: '0.000000' } });
  });
});
