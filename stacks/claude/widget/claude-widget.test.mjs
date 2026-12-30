import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { test } from 'node:test';
import vm from 'node:vm';

// The widget is one file a person pastes into Scriptable, so it cannot import or export.
// Run it in a context that defines `claudeWidgetExports`, which makes it hand over its pure
// helpers instead of drawing; the top-level `await` needs the async wrapper.
const source = readFileSync(join(import.meta.dirname, 'claude-widget.js'), 'utf8');
const context = vm.createContext({ claudeWidgetExports: {} });
await vm.runInContext(`(async () => {\n${source}\n})()`, context);
const w = context.claudeWidgetExports;

const fixtures = join(import.meta.dirname, '..', 'notch', 'Fixtures');
const usage = JSON.parse(readFileSync(join(fixtures, 'usage.json'), 'utf8'));
const trends = JSON.parse(readFileSync(join(fixtures, 'trends-7d.json'), 'utf8'));

test('base URL: the widget parameter wins, trailing slashes dropped', () => {
  assert.equal(w.resolveBaseUrl('https://mac.tail.ts.net:8443/', 'https://x'), 'https://mac.tail.ts.net:8443');
  assert.equal(w.resolveBaseUrl('  ', 'https://fallback:8443'), 'https://fallback:8443');
  assert.equal(w.resolveBaseUrl(null, 'https://fallback:8443'), 'https://fallback:8443');
});

test('the Parameter names a provider, a base URL, or both', () => {
  const parsed = (parameter) => {
    const { provider, base } = w.parseParameter(parameter);
    return [provider.title, base];
  };
  const [claudeUrl, gptUrl] = [8443, 8444].map((port) => `https://your-mac.your-tailnet.ts.net:${port}`);
  assert.deepEqual(parsed(null), ['Claude', claudeUrl]);
  assert.deepEqual(parsed('claude'), ['Claude', claudeUrl]);
  assert.deepEqual(parsed('gpt'), ['GPT', gptUrl]);
  // iOS capitalizes the first letter and can leave a trailing space.
  assert.deepEqual(parsed('Gpt '), ['GPT', gptUrl]);
  assert.deepEqual(parsed('gpt  https://mac:9000/'), ['GPT', 'https://mac:9000']);
  assert.deepEqual(parsed('claude https://mac:9000'), ['Claude', 'https://mac:9000']);
  // A URL alone is Claude's, even when the host starts with a provider's name.
  assert.deepEqual(parsed('https://mac:8443/'), ['Claude', 'https://mac:8443']);
  assert.deepEqual(parsed('gpt.example:8443'), ['Claude', 'gpt.example:8443']);
});

test('day keys are Eastern, not UTC', () => {
  // 03:00 UTC on Dec 13 is still Dec 12 in New York.
  assert.equal(w.dayKey(new Date('2026-12-13T03:00:00Z')), '2026-12-12');
  assert.equal(w.dayKey(new Date('2026-12-13T06:00:00Z')), '2026-12-13');
  assert.equal(w.shiftDay('2026-03-01', -1), '2026-02-28');
  assert.equal(w.shiftDay('2026-12-12', -6), '2026-12-06');
});

test('cost sums today and the trailing seven days like CostAggregator', () => {
  const sums = w.summarizeCost(trends.digests, new Date('2026-12-12T18:05:48Z'));
  assert.equal(sums.today.requests, 1043);
  assert.ok(Math.abs(sums.today.cost - 76.88221975) < 1e-9);
  assert.equal(sums.week.requests, 1232);
  assert.ok(Math.abs(sums.week.cost - (76.88221975 + 9.454208499999995)) < 1e-9);
});

test('cost counts the requests left out of it', () => {
  const day = (date, unpricedRequests) => ({ date, requestCount: 5, cost: { total: 1 }, unpricedRequests });
  const sums = w.summarizeCost([day('2026-12-11', 2), day('2026-12-12', 0)], new Date('2026-12-12T18:00:00Z'));
  assert.equal(w.formatCost(sums.today), '$1.00');
  assert.equal(w.formatCost(sums.week), '$2.00+');
  assert.equal(sums.week.unpriced, 2);
});

test('cost drops days outside the window', () => {
  // Eight days later, Dec 11 and 12 are both out of the week.
  const sums = w.summarizeCost(trends.digests, new Date('2026-12-20T18:00:00Z'));
  assert.equal(sums.week.requests, 0);
  assert.equal(sums.today.cost, 0);
});

test('headline picks the worst pace, then the most used', () => {
  assert.equal(w.headline(usage.usage.windows).kind, 'week');
  assert.equal(w.headline([]), null);
});

test('formatters match Notch', () => {
  assert.equal(w.formatUsd(76.74), '$76.74');
  assert.equal(w.formatUsd(1234), '$1.2K');
  assert.equal(w.formatUsd(12345), '$12K');
  assert.equal(w.formatPercent(0.33), '33%');
  assert.equal(w.formatPercent(1.37), '137%');
  assert.equal(w.formatDuration(14215921), '3h 56m');
  assert.equal(w.formatDuration(418035568), '4d 20h');
  assert.equal(w.formatDuration(30000), '<1m');
  assert.equal(w.resetsIn('2026-12-12T21:10:00.350Z', new Date('2026-12-12T18:05:48Z')), '3h 4m');
  assert.equal(w.resetsIn('2026-12-12T17:00:00Z', new Date('2026-12-12T18:05:48Z')), null);
});

test('stale label shows the time, and the date when it is not today', () => {
  const now = new Date(2026, 11, 12, 18, 0);
  assert.equal(w.staleLabel(new Date(2026, 11, 12, 15, 42), now), 'as of 3:42 PM');
  assert.equal(w.staleLabel(new Date(2026, 11, 11, 0, 5), now), 'as of Dec 11 12:05 AM');
  assert.equal(w.shortStaleTime(new Date(2026, 11, 12, 15, 42), now), '3:42 PM');
  assert.equal(w.shortStaleTime(new Date(2026, 11, 11, 15, 42), now), 'Dec 11');
});

test('a failed fetch falls back to the cache and reports how stale it is', () => {
  const now = new Date('2026-12-12T18:00:00Z');
  const cache = {
    usage: { data: usage, at: '2026-12-12T17:00:00.000Z' },
    trends: { data: trends, at: '2026-12-12T16:00:00.000Z' },
  };

  const fresh = w.resolveReadings({ usage, trends }, cache, now);
  assert.equal(fresh.staleSince, null);
  assert.equal(fresh.next.usage.at, now.toISOString());

  const offline = w.resolveReadings({ usage: null, trends: null }, cache, now);
  assert.equal(offline.staleSince.toISOString(), '2026-12-12T16:00:00.000Z');
  assert.equal(offline.usageStaleSince.toISOString(), '2026-12-12T17:00:00.000Z');
  assert.equal(offline.next.trends, cache.trends);

  const half = w.resolveReadings({ usage, trends: null }, cache, now);
  assert.equal(half.staleSince.toISOString(), '2026-12-12T16:00:00.000Z');
  assert.equal(half.usageStaleSince, null);
  assert.equal(half.next.usage.at, now.toISOString());

  const empty = w.resolveReadings({ usage: null, trends: null }, null, now);
  assert.equal(empty.next.usage, null);
  assert.equal(empty.staleSince, null);
});
