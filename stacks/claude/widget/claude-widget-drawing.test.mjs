import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { test } from 'node:test';
import { drawWidget, texts } from './scriptable-fakes.mjs';

// The widget prints phone-local times. A fixed zone keeps the expected text the same on every machine.
process.env.TZ = 'America/New_York';

// Runs the whole script, network to `Script.setWidget`, once per size and state.
const source = readFileSync(join(import.meta.dirname, 'claude-widget.js'), 'utf8');
const fixtures = join(import.meta.dirname, '..', 'notch', 'Fixtures');
const usage = JSON.parse(readFileSync(join(fixtures, 'usage.json'), 'utf8'));
const trends = JSON.parse(readFileSync(join(fixtures, 'trends-7d.json'), 'utf8'));

const now = new Date(2026, 11, 12, 18, 0);
const online = { '/api/usage': usage, '/api/trends': trends };
const savedAt = (usageAt, trendsAt = usageAt) => ({
  usage: { data: usage, at: usageAt.toISOString() },
  trends: { data: trends, at: trendsAt.toISOString() },
});
const cache = savedAt(new Date(2026, 11, 12, 15, 42));

const draw = (family, options) => drawWidget(source, { family, now, ...options });

/** What the circular widget draws behind its percentage. */
function circularMarks(widget) {
  const { ops } = widget.children[0].backgroundImage;
  const [mark, ...times] = ops.filter((o) => o.op === 'text').map((o) => o.text);
  return {
    mark,
    rings: ops.filter((o) => o.op === 'stroke').length,
    pauseBars: ops.filter((o) => o.op === 'fill').length,
    times,
  };
}

const smallBody = ['5h', '33%', 'Week', '5%', 'resets in 6d 13h', 'Today', '$76.88', '7 days', '$86.34'];
const mediumBody = [
  ['5h', '33%', 'Week', '5%', 'resets in 6d 13h', 'Fable', '5%', 'resets in 6d 13h'],
  ['Today', '$76.88', '1K req', '7 days', '$86.34', '1.2K req'],
].flat();

const EXPECTED = {
  small: {
    online: [...smallBody, 'Claude', 'updated 6:00 PM'],
    offline: [...smallBody, 'Claude', 'as of 3:42 PM'],
    empty: ['No reading yet', 'Claude', 'updated 6:00 PM'],
  },
  medium: {
    online: [...mediumBody, 'Claude', 'updated 6:00 PM'],
    offline: [...mediumBody, 'Claude', 'as of 3:42 PM'],
    empty: ['No reading yet', 'No cost yet', 'Claude', 'updated 6:00 PM'],
  },
  accessoryCircular: { online: ['5%'], offline: ['5%'], empty: ['–'] },
  accessoryRectangular: {
    online: ['C 5h 33%', 'Week 5%', 'Today $76.88'],
    offline: ['C 5h 33% · Week 5%', 'Today $76.88', 'as of 3:42 PM'],
    empty: ['C Today –'],
  },
  accessoryInline: {
    online: ['C Week 5% · $76.88'],
    offline: ['C Week 5% as of 3:42 PM · $76.88'],
    empty: ['Claude · –'],
  },
};

for (const [family, expected] of Object.entries(EXPECTED)) {
  test(`${family} online shows the fresh reading`, async () => {
    // The older cache must not leak into a fresh drawing.
    assert.deepEqual(texts(await draw(family, { responses: online, cache })), expected.online);
  });
  test(`${family} offline shows the saved reading`, async () => {
    assert.deepEqual(texts(await draw(family, { cache })), expected.offline);
  });
  test(`${family} offline with no saved reading shows no number and no time`, async () => {
    assert.deepEqual(texts(await draw(family, {})), expected.empty);
  });
}

test('every size draws without a 5-hour window, as on an account with no such limit', async () => {
  const windows = usage.usage.windows.filter((w) => w.kind !== '5h');
  const responses = { ...online, '/api/usage': { ...usage, usage: { ...usage.usage, windows } } };
  const drawn = async (family) => texts(await draw(family, { responses }));
  assert.deepEqual(await drawn('small'), [...smallBody.slice(2), 'Claude', 'updated 6:00 PM']);
  assert.deepEqual(await drawn('medium'), [...mediumBody.slice(2), 'Claude', 'updated 6:00 PM']);
  assert.deepEqual(await drawn('accessoryRectangular'), ['C Week 5%', 'Today $76.88']);
  assert.deepEqual(await drawn('accessoryInline'), ['C Week 5% · $76.88']);
  assert.deepEqual(await drawn('accessoryCircular'), ['5%']);
});

test('circular marks a saved reading with pause bars and its time, and nothing else', async () => {
  const fresh = await draw('accessoryCircular', { responses: online, cache });
  assert.deepEqual(circularMarks(fresh), { mark: 'C', rings: 2, pauseBars: 0, times: [] });
  const saved = await draw('accessoryCircular', { cache });
  assert.deepEqual(circularMarks(saved), { mark: 'C', rings: 2, pauseBars: 2, times: ['3:42 PM'] });
  const empty = await draw('accessoryCircular', {});
  assert.deepEqual(circularMarks(empty), { mark: 'C', rings: 1, pauseBars: 0, times: [] });
});

test('a reading from another day shows its date on the Lock Screen', async () => {
  const old = { cache: savedAt(new Date(2026, 11, 11, 15, 42)) };
  assert.deepEqual(circularMarks(await draw('accessoryCircular', old)).times, ['Dec 11']);
  assert.equal(texts(await draw('accessoryRectangular', old)).at(-1), 'as of Dec 11 3:42 PM');
  assert.match(texts(await draw('accessoryInline', old))[0], /^C Week 5% as of Dec 11 · /);
});

test('when only one request fails, each size marks the numbers it shows', async () => {
  const mixed = savedAt(new Date(2026, 11, 12, 15, 42), new Date(2026, 11, 12, 14, 10));

  const costFailed = { responses: { '/api/usage': usage }, cache: mixed };
  assert.deepEqual(circularMarks(await draw('accessoryCircular', costFailed)).times, []);
  assert.equal(texts(await draw('accessoryRectangular', costFailed)).at(-1), 'as of 2:10 PM');
  assert.match(texts(await draw('accessoryInline', costFailed))[0], /as of 2:10 PM/);

  const usageFailed = { responses: { '/api/trends': trends }, cache: mixed };
  assert.deepEqual(circularMarks(await draw('accessoryCircular', usageFailed)).times, ['3:42 PM']);
  assert.equal(texts(await draw('accessoryRectangular', usageFailed)).at(-1), 'as of 3:42 PM');
});
