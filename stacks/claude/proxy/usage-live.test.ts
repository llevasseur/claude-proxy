/**
 * Unit tests for the live usage poll. Zero-dependency — Node's built-in runner,
 * which strips the types itself.
 *
 * Run:  node --test proxy/usage-live.test.ts
 */

import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import type { JsonValue } from './json.ts';
import {
  BACKOFF_CAP_MS,
  type FetchLike,
  hasAuth,
  initialSchedule,
  LIVE_USAGE_FILE,
  nextPoll,
  noteAuth,
  type PollOutcome,
  parseRetryAfter,
  pollOnce,
  pollUsage,
  resetAuth,
} from './usage-live.ts';

const tmpDir = (): string => fs.mkdtempSync(path.join(os.tmpdir(), 'usage-live-'));
const readOut = (dir: string): { fetchedAt?: string; payload?: unknown } =>
  JSON.parse(fs.readFileSync(path.join(dir, LIVE_USAGE_FILE), 'utf8'));

const okFetch =
  (payload: JsonValue): FetchLike =>
  async () => ({ ok: true, status: 200, json: async () => payload });

test('remembers an OAuth bearer and ignores an API key', () => {
  resetAuth();
  noteAuth({ 'x-api-key': 'sk-ant-secret' });
  assert.equal(hasAuth(), false, 'an api-key account has real headers instead');

  noteAuth({ authorization: 'Bearer oauth-token', 'anthropic-beta': 'oauth-2025-04-20' });
  assert.equal(hasAuth(), true);
});

test('sends the remembered credentials and writes only the numbers', async () => {
  resetAuth();
  noteAuth({ authorization: 'Bearer oauth-token', 'anthropic-beta': 'oauth-2025-04-20' });
  const dir = tmpDir();
  const calls: { url: string; headers: Record<string, string> }[] = [];
  const wrote = await pollOnce(dir, async (url, init) => {
    calls.push({ url, headers: init?.headers ?? {} });
    return { ok: true, status: 200, json: async () => [{ kind: 'five_hour', percent: 10 }] };
  });

  assert.equal(wrote, true);
  const call = calls[0];
  if (!call) throw new Error('the poll never called fetch');
  assert.equal(call.url, 'https://api.anthropic.com/api/oauth/usage');
  assert.equal(call.headers.authorization, 'Bearer oauth-token');
  assert.equal(call.headers['anthropic-beta'], 'oauth-2025-04-20');

  const out = readOut(dir);
  assert.deepEqual(out.payload, [{ kind: 'five_hour', percent: 10 }]);
  assert.ok(out.fetchedAt);
  // The credential must never reach disk.
  assert.equal(fs.readFileSync(path.join(dir, LIVE_USAGE_FILE), 'utf8').includes('oauth-token'), false);
});

test('writes nothing until a request has handed it a token', async () => {
  resetAuth();
  const dir = tmpDir();
  assert.equal(await pollOnce(dir, okFetch([])), false);
  assert.equal(fs.existsSync(path.join(dir, LIVE_USAGE_FILE)), false);
});

test('keeps the last good reading when a poll fails', async () => {
  resetAuth();
  noteAuth({ authorization: 'Bearer oauth-token' });
  const dir = tmpDir();
  await pollOnce(dir, okFetch([{ kind: 'seven_day', percent: 7 }]));

  // A stale reading still carries the reset instant the estimate anchors to,
  // so a failure must not clear it.
  assert.equal(await pollOnce(dir, async () => ({ ok: false, status: 500, json: async () => ({}) })), false);
  assert.deepEqual(readOut(dir).payload, [{ kind: 'seven_day', percent: 7 }]);

  assert.equal(
    await pollOnce(dir, async () => {
      throw new Error('network down');
    }),
    false,
  );
  assert.deepEqual(readOut(dir).payload, [{ kind: 'seven_day', percent: 7 }]);
});

const MIN = 60_000;
const http = (status: number, retryAfterMs: number | null = null, bearer = 'Bearer a'): PollOutcome => ({
  kind: 'http',
  status,
  retryAfterMs,
  bearer,
});

test('reports the status and Retry-After of a refused poll', async () => {
  resetAuth();
  noteAuth({ authorization: 'Bearer oauth-token' });
  const outcome = await pollUsage(tmpDir(), async () => ({
    ok: false,
    status: 429,
    headers: { get: (name: string) => (name === 'retry-after' ? '120' : null) },
    json: async () => ({}),
  }));
  assert.deepEqual(outcome, { kind: 'http', status: 429, retryAfterMs: 120_000, bearer: 'Bearer oauth-token' });
});

test('reads Retry-After as seconds or as an HTTP date', () => {
  const now = Date.parse('2026-12-13T12:00:00Z');
  assert.equal(parseRetryAfter('30', now), 30_000);
  assert.equal(parseRetryAfter('Sun, 13 Dec 2026 12:05:00 GMT', now), 5 * MIN);
  assert.equal(parseRetryAfter('Sun, 13 Dec 2026 11:00:00 GMT', now), 0);
  assert.equal(parseRetryAfter('soon', now), null);
  assert.equal(parseRetryAfter(null, now), null);
});

test('backs a 429 off by doubling up to the cap, and logs the streak once', () => {
  let schedule = initialSchedule();
  const delays: number[] = [];
  const logs: (string | null)[] = [];
  for (let i = 0; i < 8; i++) {
    const step = nextPoll(schedule, http(429), MIN);
    schedule = step.schedule;
    delays.push(step.delayMs);
    logs.push(step.log);
  }
  const cap = BACKOFF_CAP_MS;
  assert.deepEqual(delays, [2 * MIN, 4 * MIN, 8 * MIN, 16 * MIN, cap, cap, cap, cap]);
  assert.match(logs[0] ?? '', /HTTP 429/);
  assert.deepEqual(logs.slice(1), [null, null, null, null, null, null, null]);
});

test('waits at least as long as Retry-After asks', () => {
  assert.equal(nextPoll(initialSchedule(), http(429, 20 * MIN), MIN).delayMs, 20 * MIN);
  // A short Retry-After never undercuts the backoff.
  assert.equal(nextPoll(initialSchedule(), http(429, 1000), MIN).delayMs, 2 * MIN);
});

test('a success resets the backoff and says it recovered', () => {
  let schedule = initialSchedule();
  for (let i = 0; i < 3; i++) schedule = nextPoll(schedule, http(429), MIN).schedule;
  const step = nextPoll(schedule, { kind: 'ok' }, MIN);
  assert.equal(step.delayMs, MIN);
  assert.deepEqual(step.schedule, initialSchedule());
  assert.equal(step.log, 'usage poll recovered');
  assert.equal(nextPoll(step.schedule, { kind: 'ok' }, MIN).log, null, 'a quiet success logs nothing');
});

test('a 401 pauses on that bearer instead of backing off', () => {
  const step = nextPoll(initialSchedule(), http(401, null, 'Bearer stale'), MIN);
  assert.equal(step.schedule.rejectedBearer, 'Bearer stale');
  assert.equal(step.schedule.failures, 0);
  assert.equal(step.delayMs, MIN);
  assert.match(step.log ?? '', /paused/);
  assert.equal(nextPoll(step.schedule, http(401, null, 'Bearer stale'), MIN).log, null);
});

test('a status change logs again', () => {
  const first = nextPoll(initialSchedule(), http(429), MIN);
  const second = nextPoll(first.schedule, http(503), MIN);
  assert.match(second.log ?? '', /HTTP 503/);
  assert.equal(second.schedule.failures, 2);
});
