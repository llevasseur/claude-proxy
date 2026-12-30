import { mkdtemp, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import type { UsageLimitConfig } from '@agent-proxy/claude-core';
import { beforeEach, describe, expect, it } from 'vitest';
import type { JsonValue } from '../../proxy/json.ts';
import { buildUsage } from '../src/api.js';
import { clearArchivedUsageCache, clearLearnedCeilingsCache } from '../src/usage-history.js';
import { loadLiveUsage } from '../src/usage-live.js';

const NOW = new Date('2026-07-30T18:00:00.000Z');
const minsFromNow = (m: number): string => new Date(NOW.getTime() + m * 60_000).toISOString();

let logDir: string;

beforeEach(async () => {
  logDir = await mkdtemp(path.join(tmpdir(), 'usage-live-'));
  clearLearnedCeilingsCache();
  clearArchivedUsageCache();
});

async function write(doc: JsonValue): Promise<void> {
  await writeFile(path.join(logDir, 'usage-live.json'), JSON.stringify(doc), 'utf8');
}

describe('loadLiveUsage', () => {
  it('returns the percentages while the reading is fresh', async () => {
    await write({
      fetchedAt: minsFromNow(-1),
      payload: [{ kind: 'seven_day', percent: 7, resets_at: minsFromNow(60 * 24 * 7) }],
    });

    const got = await loadLiveUsage(logDir, NOW);
    expect(got.live.week?.utilization).toBeCloseTo(0.07, 5);
    expect(got.anchors.week).toBe(minsFromNow(60 * 24 * 7));
  });

  it('drops stale percentages but keeps the anchor', async () => {
    await write({
      fetchedAt: minsFromNow(-30),
      payload: [{ kind: 'seven_day', percent: 7, resets_at: minsFromNow(60 * 24 * 3) }],
    });

    const got = await loadLiveUsage(logDir, NOW);
    // Six-hour-old percentages would be wrong; the reset instant is still true.
    expect(got.live).toEqual({});
    expect(got.anchors.week).toBe(minsFromNow(60 * 24 * 3));
  });

  it('rolls a reset instant that has already passed forward a whole window', async () => {
    // Polled last week and never since: the same weekday/time, one week on.
    await write({
      fetchedAt: minsFromNow(-60 * 24 * 9),
      payload: [{ kind: 'seven_day', percent: 7, resets_at: minsFromNow(-60 * 24 * 2) }],
    });

    const got = await loadLiveUsage(logDir, NOW);
    expect(got.anchors.week).toBe(minsFromNow(60 * 24 * 5));
  });

  it('reads as absent when the proxy has never polled', async () => {
    expect(await loadLiveUsage(logDir, NOW)).toEqual({
      live: {},
      anchors: {},
      fetchedAt: null,
      fiveHourAbsentAt: null,
    });
  });

  it('survives a truncated or malformed file', async () => {
    await writeFile(path.join(logDir, 'usage-live.json'), '{not json', 'utf8');
    expect((await loadLiveUsage(logDir, NOW)).live).toEqual({});
  });
});

/** Capture one request, `minsAgo` old, optionally carrying rate-limit response headers. */
async function capture(minsAgo: number, rateLimit?: Record<string, string>): Promise<void> {
  const stamp = minsFromNow(-minsAgo);
  await writeFile(
    path.join(logDir, `${stamp.replace(/:/g, '-').replace('.', '-').replace('Z', '')}_anthropic.audit.json`),
    JSON.stringify({
      timestamp: stamp,
      model: 'claude-sonnet-5',
      endpoint: 'POST /v1/messages',
      statusCode: 200,
      tokens: { input: 1000, output: 0, cacheRead: 0, cacheCreation: 0, realInput: 0 },
      request: { toolCount: 0, toolsBytes: 0, systemBytes: 0, totalBytes: 0 },
      tools: [],
      ...(rateLimit && { rateLimit }),
    }),
    'utf8',
  );
}

describe('buildUsage — the 5-hour window Anthropic stopped reporting', () => {
  const weekly = { kind: 'weekly_all', group: 'weekly', percent: 7, resets_at: minsFromNow(60 * 24 * 3) };
  const session = { kind: 'session', group: 'session', percent: 0, resets_at: minsFromNow(200) };
  const dropped = { five_hour: null, limits: [weekly] };
  const headers5h = {
    'anthropic-ratelimit-unified-5h-utilization': '0.4',
    'anthropic-ratelimit-unified-5h-reset': minsFromNow(90),
  };
  const kinds = async (limits: UsageLimitConfig = {}) =>
    (await buildUsage(logDir, limits, NOW)).usage.windows.map((w) => `${w.kind}:${w.source}`);

  // Enough history for a learned ceiling.
  beforeEach(async () => {
    for (const hoursAgo of [32, 20, 8]) await capture(hoursAgo * 60);
    await capture(10);
  });

  it('shows no learned 5-hour meter when a fresh poll has only the weekly window', async () => {
    await write({ fetchedAt: minsFromNow(-1), payload: dropped });
    expect(await kinds()).toEqual(['week:live']);
  });

  it('shows no configured 5-hour meter either', async () => {
    await write({ fetchedAt: minsFromNow(-1), payload: dropped });
    expect(await kinds({ '5h': 10_000 })).toEqual(['week:live']);
  });

  it('stays hidden once that poll goes stale', async () => {
    await write({ fetchedAt: minsFromNow(-60), payload: dropped });
    expect(await kinds({ '5h': 10_000, week: 10_000 })).toEqual(['week:estimated']);
  });

  it('still shows a 5-hour window reported at 0%', async () => {
    await write({ fetchedAt: minsFromNow(-1), payload: { limits: [session, weekly] } });
    expect(await kinds()).toEqual(['5h:live', 'week:live']);
  });

  it('estimates when a stale poll did report the window', async () => {
    await write({ fetchedAt: minsFromNow(-60), payload: { limits: [session, weekly] } });
    expect(await kinds({ '5h': 10_000, week: 10_000 })).toEqual(['5h:estimated', 'week:estimated']);
  });

  it('estimates when no poll was ever written, or it cannot be read', async () => {
    expect(await kinds()).toEqual(['5h:learned']);
    await writeFile(path.join(logDir, 'usage-live.json'), '{not json', 'utf8');
    expect(await kinds()).toEqual(['5h:learned']);
  });

  it('ignores 5-hour headers captured before the poll that dropped the window', async () => {
    await capture(9, headers5h);
    await write({ fetchedAt: minsFromNow(-1), payload: dropped });
    expect(await kinds()).toEqual(['week:live']);
  });

  it('believes 5-hour headers captured after that poll', async () => {
    await capture(2, headers5h);
    await write({ fetchedAt: minsFromNow(-60), payload: dropped });
    expect(await kinds()).toEqual(['5h:headers']);
  });

  it('keeps believing them when a later request carries none', async () => {
    await capture(3, headers5h);
    await capture(2);
    await write({ fetchedAt: minsFromNow(-60), payload: dropped });
    expect(await kinds()).toEqual(['5h:learned']);
    expect(await kinds({ '5h': 10_000 })).toEqual(['5h:estimated']);
  });
});

describe('buildUsage — live source wired through', () => {
  it("shows Anthropic's figure instead of the estimate", async () => {
    const stamp = new Date(NOW.getTime() - 30 * 60_000).toISOString();
    await writeFile(
      path.join(logDir, `${stamp.replace(/:/g, '-').replace('.', '-').replace('Z', '')}_anthropic.audit.json`),
      JSON.stringify({
        timestamp: stamp,
        model: 'claude-sonnet-5',
        endpoint: 'POST /v1/messages',
        statusCode: 200,
        tokens: { input: 5_000_000, output: 0, cacheRead: 0, cacheCreation: 0, realInput: 0 },
        request: { toolCount: 0, toolsBytes: 0, systemBytes: 0, totalBytes: 0 },
        tools: [],
      }),
      'utf8',
    );
    await write({
      fetchedAt: minsFromNow(-1),
      payload: [{ kind: 'seven_day', percent: 7, resets_at: minsFromNow(60 * 24 * 7) }],
    });

    const { usage } = await buildUsage(logDir, { week: 10_000 }, NOW);
    const w = usage.windows.find((x) => x.kind === 'week');
    // The configured ceiling would have put this at 500x; Anthropic says 7%.
    expect(w?.source).toBe('live');
    expect(w?.utilization).toBeCloseTo(0.07, 5);
  });
});
