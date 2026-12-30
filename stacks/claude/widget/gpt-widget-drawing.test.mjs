import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { test } from 'node:test';
import { drawWidget, texts } from './scriptable-fakes.mjs';

process.env.TZ = 'America/New_York';

// The same script with `gpt` in its Parameter field. Every number below is made up.
const source = readFileSync(join(import.meta.dirname, 'claude-widget.js'), 'utf8');
const now = new Date(2026, 11, 12, 18, 0);
const at = (hour, minute, day = 12) => new Date(2026, 11, day, hour, minute);

const meter = (kind, label, utilization, resetsAt) => ({
  kind,
  label,
  utilization,
  resetsAt: resetsAt.toISOString(),
  source: 'headers',
  coverage: 1,
  pace: { status: 'safe', elapsed: 0.5, projected: utilization * 2, exhaustsInMs: null, blurb: '' },
});
const refilled = (kind, label) => ({
  ...meter(kind, label, 0, now),
  resetsAt: null,
  source: 'reset',
  pace: { status: 'safe', elapsed: 0, projected: null, exhaustsInMs: null, blurb: '' },
});
const fiveHour = meter('5h', '5-hour window', 0.4, at(20, 30));
const weekly = meter('week', 'Weekly window', 0.25, at(18, 0, 15));
const usageAt = (observedAt, windows = [fiveHour, weekly]) => ({
  usage: { windows, unavailable: null, observedAt: observedAt.toISOString() },
});
const digest = (date, requestCount, total, unpricedRequests = 0) => ({
  date,
  requestCount,
  cost: { total },
  unpricedRequests,
});
const digests = { digests: [digest('2026-12-11', 30, 2), digest('2026-12-12', 10, 1.5)] };
const partlyPriced = { digests: [digest('2026-12-11', 30, 2, 4), digest('2026-12-12', 10, 1.5, 3)] };

const GPT_CACHE = '/documents/gpt-widget-cache.json';
const CLAUDE_CACHE = '/documents/claude-widget-cache.json';
const saved = (usage, cost, savedAt) =>
  JSON.stringify({
    usage: { data: usage, at: savedAt.toISOString() },
    trends: { data: cost, at: savedAt.toISOString() },
  });

const FAMILIES = ['small', 'medium', 'accessoryCircular', 'accessoryRectangular', 'accessoryInline'];
const draw = (family, options) => drawWidget(source, { family, now, parameter: 'gpt', ...options });
const online = (usage, cost = digests) => ({ responses: { '/api/usage': usage, '/api/digests': cost } });

function circular(widget) {
  const { ops } = widget.children[0].backgroundImage;
  const [mark, ...times] = ops.filter((o) => o.op === 'text').map((o) => o.text);
  return { percent: texts(widget)[0], mark, times, pauseBars: ops.filter((o) => o.op === 'fill').length };
}

test('a current GPT reading: two windows, no Fable, and the provider in every size', async () => {
  const current = online(usageAt(at(17, 58)));
  const gauges = ['5h', '40%', 'resets in 2h 30m', 'Week', '25%', 'resets in 3d'];
  assert.deepEqual(texts(await draw('small', current)), [
    ...gauges,
    'Today',
    '$1.50',
    '7 days',
    '$3.50',
    'GPT',
    'updated 6:00 PM',
  ]);
  assert.deepEqual(texts(await draw('medium', current)), [
    ...gauges,
    'Today',
    '$1.50',
    '10 req',
    '7 days',
    '$3.50',
    '40 req',
    'GPT',
    'updated 6:00 PM',
  ]);
  assert.deepEqual(texts(await draw('accessoryRectangular', current)), ['G 5h 40%', 'Week 25%', 'Today $1.50']);
  assert.deepEqual(texts(await draw('accessoryInline', current)), ['G 5h 40% · $1.50']);
  const ring = circular(await draw('accessoryCircular', current));
  assert.deepEqual(ring, { percent: '40%', mark: 'G', times: [], pauseBars: 0 });
});

test('limits from an old request say when it was, though the server answered', async () => {
  const old = online(usageAt(at(13, 5)));
  for (const family of ['small', 'medium']) {
    assert.deepEqual(texts(await draw(family, old)).slice(-2), ['GPT', 'last request 1:05 PM']);
  }
  assert.deepEqual(texts(await draw('accessoryRectangular', old)), [
    'G 5h 40% · Week 25%',
    'Today $1.50',
    'last request 1:05 PM',
  ]);
  assert.deepEqual(texts(await draw('accessoryInline', old)), ['G 5h 40% as of 1:05 PM · $1.50']);
  // No pause bars: those mean the Mac did not answer.
  const ring = circular(await draw('accessoryCircular', old));
  assert.deepEqual(ring, { percent: '40%', mark: 'G', times: ['1:05 PM'], pauseBars: 0 });
});

test('a window that has reset shows 0% and says so', async () => {
  const oneReset = online(usageAt(at(9, 0), [refilled('5h', '5-hour window'), weekly]));
  for (const family of ['small', 'medium']) {
    assert.deepEqual(texts(await draw(family, oneReset)).slice(0, 5), ['5h', '0%', 'has reset', 'Week', '25%']);
  }
  assert.equal(texts(await draw('accessoryRectangular', oneReset))[0], 'G 5h 0% has reset · Week 25%');

  const bothReset = online(usageAt(at(9, 0, 2), [refilled('5h', '5-hour window'), refilled('week', 'Weekly window')]));
  assert.deepEqual(texts(await draw('accessoryInline', bothReset)), ['G 5h 0% has reset since Dec 2 · $1.50']);
  const ring = circular(await draw('accessoryCircular', bothReset));
  assert.deepEqual(ring, { percent: '0%', mark: 'G ↺', times: ['Dec 2'], pauseBars: 0 });
});

test('a cost missing unpriced requests is marked in every size that shows cost', async () => {
  const partial = online(usageAt(at(17, 58)), partlyPriced);
  const small = texts(await draw('small', partial));
  assert.ok(small.includes('$1.50+') && small.includes('$3.50+'));
  assert.deepEqual(texts(await draw('medium', partial)).slice(6, -2), [
    'Today',
    '$1.50+',
    '10 req',
    '3 unpriced',
    '7 days',
    '$3.50+',
    '40 req',
    '7 unpriced',
  ]);
  assert.equal(texts(await draw('accessoryRectangular', partial)).at(-1), 'Today $1.50+');
  assert.deepEqual(texts(await draw('accessoryInline', partial)), ['G 5h 40% · $1.50+']);
});

test('offline, a saved cost is dated by its read and older limits by their request', async () => {
  // Limits from Dec 2, read with the cost on Dec 11: "Today" is Dec 11's.
  const files = new Map([[GPT_CACHE, saved(usageAt(at(13, 5, 2)), digests, at(15, 42, 11))]]);
  for (const family of ['small', 'medium', 'accessoryRectangular']) {
    assert.equal(texts(await draw(family, { files })).at(-1), 'as of Dec 11 · limits Dec 2');
  }
  assert.deepEqual(texts(await draw('accessoryInline', { files })), ['G 5h 40% as of Dec 2 · $2.00 as of Dec 11']);
  const ring = circular(await draw('accessoryCircular', { files }));
  assert.deepEqual(ring, { percent: '40%', mark: 'G', times: ['Dec 2'], pauseBars: 2 });
});

test('offline, limits that were current when read show one time', async () => {
  const files = new Map([[GPT_CACHE, saved(usageAt(at(15, 40)), digests, at(15, 42))]]);
  assert.equal(texts(await draw('small', { files })).at(-1), 'as of 3:42 PM');
  assert.deepEqual(texts(await draw('accessoryInline', { files })), ['G 5h 40% as of 3:42 PM · $1.50']);
});

test('when only the cost request fails, its time and the last request are both shown', async () => {
  const files = new Map([[GPT_CACHE, saved(usageAt(at(13, 5)), digests, at(15, 42))]]);
  const responses = { '/api/usage': usageAt(at(13, 5)) };
  assert.equal(texts(await draw('small', { files, responses })).at(-1), 'as of 3:42 PM · limits 1:05 PM');
  assert.equal(circular(await draw('accessoryCircular', { files, responses })).pauseBars, 0);
});

test('before the first Codex request, the widget says why it has no limits', async () => {
  const unavailable = 'No GPT limits seen yet. They arrive with the next Codex request through the proxy.';
  const none = online({ usage: { windows: [], unavailable, observedAt: null } }, { digests: [] });
  const small = await draw('small', none);
  assert.equal(small.children[0].text, unavailable);
  assert.equal(small.children[0].lineLimit, 4);
  assert.deepEqual(texts(await draw('accessoryInline', none)), ['GPT · $0.00']);
});

test('neither provider reads or writes the saved reading of the other', async () => {
  const claudeSaved = saved(usageAt(at(12, 0), [{ ...fiveHour, utilization: 0.99 }]), digests, at(12, 0));
  const gptSaved = saved(usageAt(at(12, 0)), digests, at(12, 0));
  for (const family of FAMILIES) {
    // Offline with only the other provider's file: no number at all.
    const asGpt = texts(await draw(family, { files: new Map([[CLAUDE_CACHE, claudeSaved]]) }));
    const asClaude = texts(await draw(family, { parameter: null, files: new Map([[GPT_CACHE, gptSaved]]) }));
    assert.doesNotMatch([...asGpt, ...asClaude].join(' '), /%|\$/);
  }

  const files = new Map([[CLAUDE_CACHE, claudeSaved]]);
  await draw('small', { files, ...online(usageAt(at(17, 58))) });
  assert.equal(files.get(CLAUDE_CACHE), claudeSaved);
  assert.equal(JSON.parse(files.get(GPT_CACHE)).usage.data.usage.windows[0].utilization, 0.4);
});

test('the Parameter picks the server and its routes', async () => {
  const asked = async (parameter) => {
    const requests = [];
    await draw('small', { parameter, requests });
    return requests;
  };
  assert.deepEqual(await asked('gpt https://mac.example.ts.net:8444/'), [
    'https://mac.example.ts.net:8444/api/usage',
    'https://mac.example.ts.net:8444/api/digests?days=7',
  ]);
  assert.deepEqual(await asked('https://mac.example.ts.net:8443'), [
    'https://mac.example.ts.net:8443/api/usage',
    'https://mac.example.ts.net:8443/api/trends?days=7',
  ]);
});
