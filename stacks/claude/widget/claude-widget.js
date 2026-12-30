// Claude and GPT usage widget for Scriptable (https://scriptable.app).
//
// Shows what Claude Notch shows for one provider: the usage gauges, and today's and the last
// seven days' cost, read from that provider's server over Tailscale Serve. When the server
// does not answer, the last reading is drawn again with an "as of" label.
// Setup, and why the Mac has to be awake: README.md beside this file.
//
// A widget's Parameter field is `claude` or `gpt`, a base URL, or both: `gpt https://…:8444`.
// With no provider named it is Claude; with no URL it is that provider's constant below.

// The Tailscale Serve URLs of the Mac running claude's server and codex's, no trailing slash.
const BASE_URL = 'https://your-mac.your-tailnet.ts.net:8443';
const GPT_BASE_URL = 'https://your-mac.your-tailnet.ts.net:8444';

// The server buckets days in Eastern time (`REPORT_TZ` in claude-core), so "today" is
// computed there too, never in the phone's own zone.
const REPORT_TZ = 'America/New_York';
const WEEK_DAYS = 7;
const REQUEST_TIMEOUT_S = 10;
const REFRESH_MINUTES = 15;
// Claude's limits are polled every minute. GPT's come with each Codex request, so past this
// age the widget says when the last one was. Notch uses the same five minutes.
const LIMITS_CURRENT_MS = 5 * 60000;

const PROVIDERS = {
  claude: {
    title: 'Claude',
    baseUrl: BASE_URL,
    costRoute: '/api/trends',
    cacheFile: 'claude-widget-cache.json',
    limitsComeWithRequests: false,
  },
  gpt: {
    title: 'GPT',
    baseUrl: GPT_BASE_URL,
    costRoute: '/api/digests',
    cacheFile: 'gpt-widget-cache.json',
    limitsComeWithRequests: true,
  },
};

const PACE_COLORS = {
  safe: '#34C759',
  'on-pace': '#FFCC00',
  aggressive: '#FF9500',
  exhausted: '#FF3B30',
};
const PACE_SEVERITY = { safe: 0, 'on-pace': 1, aggressive: 2, exhausted: 3 };
const SHORT_LABELS = { '5h': '5h', week: 'Week', day: 'Day', weekFable: 'Fable' };
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

// --- Pure helpers (exercised by claude-widget.test.mjs) ---

/** The provider and base URL a widget's Parameter names. Case is ignored: iOS capitalizes. */
function parseParameter(parameter) {
  const [, name, url] = /^(?:(claude|gpt)(?=\s|$))?(.*)$/is.exec((parameter ?? '').trim());
  const provider = PROVIDERS[(name ?? 'claude').toLowerCase()];
  return { provider, base: resolveBaseUrl(url, provider.baseUrl) };
}

/** `parameter` when set, else `fallback`; trailing slashes dropped. */
function resolveBaseUrl(parameter, fallback) {
  const chosen = (parameter ?? '').trim() || fallback;
  return chosen.replace(/\/+$/, '');
}

/** `YYYY-MM-DD` for `now` in the report timezone. */
function dayKey(now) {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: REPORT_TZ,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(now);
  const part = (type) => parts.find((p) => p.type === type)?.value ?? '';
  return `${part('year')}-${part('month')}-${part('day')}`;
}

/** The key `n` days from `key`; negative goes back. Calendar arithmetic in UTC. */
function shiftDay(key, n) {
  const [y, m, d] = key.split('-').map(Number);
  const moved = new Date(Date.UTC(y, m - 1, d + n, 12));
  return moved.toISOString().slice(0, 10);
}

/**
 * Today's and the trailing week's totals out of the daily digests, as `CostAggregator` sums
 * them: days outside the window drop out, idle days the server omits count as zero.
 * `unpriced` counts the requests whose cost is missing from `cost`; only GPT reports any.
 */
function summarizeCost(digests, now) {
  const today = dayKey(now);
  const weekStart = shiftDay(today, -(WEEK_DAYS - 1));
  const sums = { today: { cost: 0, requests: 0, unpriced: 0 }, week: { cost: 0, requests: 0, unpriced: 0 } };
  for (const digest of digests ?? []) {
    if (digest.date < weekStart || digest.date > today) continue;
    for (const sum of digest.date === today ? [sums.week, sums.today] : [sums.week]) {
      sum.cost += digest.cost?.total ?? 0;
      sum.requests += digest.requestCount ?? 0;
      sum.unpriced += digest.unpricedRequests ?? 0;
    }
  }
  return sums;
}

/** The window closest to trouble: worst pace first, then most used. Ties keep the earlier. */
function headline(windows) {
  let best = null;
  for (const w of windows ?? []) {
    if (!best) {
      best = w;
      continue;
    }
    const sw = PACE_SEVERITY[w.pace?.status] ?? 0;
    const sb = PACE_SEVERITY[best.pace?.status] ?? 0;
    if (sw > sb || (sw === sb && w.utilization > best.utilization)) best = w;
  }
  return best;
}

function scaled(value, suffixes) {
  let x = Math.abs(value);
  let i = 0;
  while (x >= 999.5 && i < suffixes.length - 1) {
    x /= 1000;
    i += 1;
  }
  if (i === 0) return x.toFixed(0);
  const s = x < 9.95 ? x.toFixed(1) : x.toFixed(0);
  return s.replace(/\.0$/, '') + suffixes[i];
}

/** Dollars as Notch's `Format.usd`: cents under a thousand, `K` above. */
function formatUsd(value) {
  const sign = value < 0 ? '-' : '';
  const a = Math.abs(value);
  if (a >= 1000) return `${sign}$${scaled(a, ['', 'K', 'M', 'B'])}`;
  return `${sign}$${a.toFixed(2)}`;
}

/** A cost sum, with a `+` when unpriced requests are missing from it. */
function formatCost(sum) {
  return formatUsd(sum.cost) + (sum.unpriced > 0 ? '+' : '');
}

/** A 0…1 fraction as a whole percent. */
function formatPercent(fraction) {
  if (!Number.isFinite(fraction)) return '0%';
  return `${Math.round(fraction * 100)}%`;
}

/** Duration in at most two units. */
function formatDuration(ms) {
  if (!Number.isFinite(ms) || ms <= 0) return '0m';
  const totalMin = Math.floor(ms / 60000);
  if (totalMin < 1) return '<1m';
  const d = Math.floor(totalMin / 1440);
  const h = Math.floor((totalMin % 1440) / 60);
  const m = totalMin % 60;
  if (d > 0) return h > 0 ? `${d}d ${h}h` : `${d}d`;
  if (h > 0) return m > 0 ? `${h}h ${m}m` : `${h}h`;
  return `${m}m`;
}

/** Time left until a window's `resetsAt`, or null when it is unknown or past. */
function resetsIn(resetsAt, now) {
  const at = Date.parse(resetsAt ?? '');
  if (!Number.isFinite(at) || at <= now.getTime()) return null;
  return formatDuration(at - now.getTime());
}

/** Clock time on the phone, and the calendar day when `at` is not today (null when it is). */
function readingTime(at, now) {
  const hours = at.getHours() % 12 || 12;
  const minutes = String(at.getMinutes()).padStart(2, '0');
  const time = `${hours}:${minutes} ${at.getHours() < 12 ? 'AM' : 'PM'}`;
  const day = at.toDateString() === now.toDateString() ? null : `${MONTHS[at.getMonth()]} ${at.getDate()}`;
  return { time, day };
}

/** True when the window refilled after the last request, so its 0% is inferred. */
function hasReset(window) {
  return window.source === 'reset';
}

/** A window as Lock Screen text: `5h 33%`, or `5h 0% has reset`. */
function windowText(window) {
  const text = `${SHORT_LABELS[window.kind] ?? window.label} ${formatPercent(window.utilization)}`;
  return hasReset(window) ? `${text} has reset` : text;
}

/** "as of" label; the date is added when the reading is not from today. */
function staleLabel(at, now) {
  const { time, day } = readingTime(at, now);
  return day ? `as of ${day} ${time}` : `as of ${time}`;
}

/** The time alone, or the date alone for an older reading. */
function shortStaleTime(at, now) {
  const { time, day } = readingTime(at, now);
  return day ?? time;
}

/**
 * The age line, or null when everything is current. A saved cost belongs to the day it was
 * read, so older limits get their own time beside it instead of replacing it.
 */
function ageLabel({ staleSince, lastRequest }, now) {
  if (!staleSince) return lastRequest ? staleLabel(lastRequest, now).replace('as of', 'last request') : null;
  if (!lastRequest) return staleLabel(staleSince, now);
  const [read, measured] = [staleSince, lastRequest].map((at) => shortStaleTime(at, now));
  return read === measured ? staleLabel(staleSince, now) : `as of ${read} · limits ${measured}`;
}

/** The Codex request GPT limits came with, or null when they were current as they were read. */
function lastRequestTime(entry, provider) {
  if (!entry || !provider.limitsComeWithRequests) return null;
  const observed = Date.parse(entry.data?.usage?.observedAt ?? '');
  return Date.parse(entry.at) - observed > LIMITS_CURRENT_MS ? new Date(observed) : null;
}

/**
 * Merge this run's fetches with the cache. A fetch that answered replaces its cached half;
 * one that failed (null) falls back to it. `staleSince` is the oldest cached half shown, or
 * null when everything on screen is fresh. `usageStaleSince` is the same for usage alone, for
 * the circular widget, which shows no cost. `lastRequest` is when GPT's limits were measured,
 * if they were already old when read, whether or not this run's fetch answered.
 */
function resolveReadings(fresh, cache, now, provider = PROVIDERS.claude) {
  const at = now.toISOString();
  const next = {
    usage: fresh.usage ? { data: fresh.usage, at } : (cache?.usage ?? null),
    trends: fresh.trends ? { data: fresh.trends, at } : (cache?.trends ?? null),
  };
  const usageStaleSince = !fresh.usage && next.usage ? new Date(next.usage.at) : null;
  const staleTimes = [];
  if (usageStaleSince) staleTimes.push(usageStaleSince.getTime());
  if (!fresh.trends && next.trends) staleTimes.push(Date.parse(next.trends.at));
  const staleSince = staleTimes.length > 0 ? new Date(Math.min(...staleTimes)) : null;
  return { next, staleSince, usageStaleSince, lastRequest: lastRequestTime(next.usage, provider) };
}

// --- Scriptable side: network, cache, drawing ---

async function fetchJson(url) {
  try {
    const request = new Request(url);
    request.timeoutInterval = REQUEST_TIMEOUT_S;
    const body = await request.loadJSON();
    return request.response?.statusCode === 200 ? body : null;
  } catch {
    return null;
  }
}

/** One file per provider, so neither can draw the other's saved numbers. */
function cachePath(provider) {
  const fm = FileManager.local();
  return { fm, path: fm.joinPath(fm.documentsDirectory(), provider.cacheFile) };
}

function readCache(provider) {
  const { fm, path } = cachePath(provider);
  if (!fm.fileExists(path)) return null;
  try {
    return JSON.parse(fm.readString(path));
  } catch {
    return null;
  }
}

function writeCache(provider, readings) {
  const { fm, path } = cachePath(provider);
  fm.writeString(path, JSON.stringify(readings));
}

// Built on first use: `Color` exists only inside Scriptable, not under the test harness.
let palette = null;
function colors() {
  palette ??= {
    text: Color.dynamic(new Color('#1C1C1E'), new Color('#F2F2F7')),
    muted: Color.dynamic(new Color('#6C6C70'), new Color('#98989F')),
    track: Color.dynamic(new Color('#000000', 0.1), new Color('#FFFFFF', 0.15)),
    background: Color.dynamic(new Color('#FFFFFF'), new Color('#1C1C1E')),
  };
  return palette;
}

function paceColor(status) {
  return new Color(PACE_COLORS[status] ?? PACE_COLORS.safe);
}

/** A rounded horizontal bar filled to `fraction` (clamped to 0…1). */
function barImage(fraction, color, width, height) {
  const ctx = new DrawContext();
  ctx.size = new Size(width, height);
  ctx.opaque = false;
  ctx.respectScreenScale = true;
  const radius = height / 2;
  const track = new Path();
  track.addRoundedRect(new Rect(0, 0, width, height), radius, radius);
  ctx.addPath(track);
  ctx.setFillColor(colors().track);
  ctx.fillPath();
  const filled = Math.max(0, Math.min(1, fraction)) * width;
  if (filled > 0) {
    const fill = new Path();
    fill.addRoundedRect(new Rect(0, 0, Math.max(filled, height), height), radius, radius);
    ctx.addPath(fill);
    ctx.setFillColor(color);
    ctx.fillPath();
  }
  return ctx.getImage();
}

/**
 * A ring gauge for the circular Lock Screen widget, traced as line segments. `mark` goes above
 * the percentage and `time`, when set, below it. `paused` adds pause bars beside the mark.
 */
function ringImage(fraction, size, { mark, time, paused }) {
  const ctx = new DrawContext();
  ctx.size = new Size(size, size);
  ctx.opaque = false;
  ctx.respectScreenScale = true;
  const center = size / 2;
  const radius = size / 2 - 4;
  const arc = (from, to) => {
    const steps = Math.max(2, Math.ceil((to - from) * 90));
    const points = [];
    for (let i = 0; i <= steps; i++) {
      const angle = -Math.PI / 2 + 2 * Math.PI * (from + ((to - from) * i) / steps);
      points.push(new Point(center + radius * Math.cos(angle), center + radius * Math.sin(angle)));
    }
    const path = new Path();
    path.addLines(points);
    return path;
  };
  ctx.setLineWidth(5);
  ctx.addPath(arc(0, 1));
  ctx.setStrokeColor(new Color('#FFFFFF', 0.3));
  ctx.strokePath();
  const filled = Math.max(0, Math.min(1, fraction));
  if (filled > 0) {
    ctx.addPath(arc(0, filled));
    ctx.setStrokeColor(Color.white());
    ctx.strokePath();
  }
  // Shapes and text, not color: the Lock Screen draws every widget in one tint.
  ctx.setTextColor(Color.white());
  ctx.setTextAlignedCenter();
  ctx.setFont(Font.boldSystemFont(9));
  ctx.drawTextInRect(mark, new Rect(paused ? -6 : 0, center - 20, size, 12));
  if (paused) {
    ctx.setFillColor(Color.white());
    for (const x of [center + 6, center + 11]) {
      const bar = new Path();
      bar.addRoundedRect(new Rect(x, center - 18, 3, 8), 1, 1);
      ctx.addPath(bar);
      ctx.fillPath();
    }
  }
  if (time) {
    ctx.setFont(Font.semiboldSystemFont(8));
    ctx.drawTextInRect(time, new Rect(0, center + 8, size, 11));
  }
  return ctx.getImage();
}

function addText(stack, text, font, color) {
  const line = stack.addText(text);
  line.font = font;
  line.textColor = color;
  line.lineLimit = 1;
  line.minimumScaleFactor = 0.6;
  return line;
}

function addGauge(stack, window, now, barWidth) {
  const row = stack.addStack();
  row.layoutHorizontally();
  row.centerAlignContent();
  addText(row, SHORT_LABELS[window.kind] ?? window.label, Font.semiboldSystemFont(12), colors().text);
  row.addSpacer();
  addText(row, formatPercent(window.utilization), Font.boldMonospacedSystemFont(12), paceColor(window.pace?.status));
  stack.addSpacer(3);
  const bar = stack.addImage(barImage(window.utilization, paceColor(window.pace?.status), barWidth, 6));
  bar.imageSize = new Size(barWidth, 6);
  const left = resetsIn(window.resetsAt, now);
  const reset = hasReset(window) ? 'has reset' : left && `resets in ${left}`;
  if (reset) {
    stack.addSpacer(2);
    addText(stack, reset, Font.systemFont(9), colors().muted);
  }
}

function addCost(stack, label, sum, { detail }) {
  addText(stack, label, Font.mediumSystemFont(10), colors().muted);
  addText(stack, formatCost(sum), Font.boldSystemFont(16), colors().text);
  if (!detail) return;
  addText(stack, `${scaled(sum.requests, ['', 'K', 'M'])} req`, Font.systemFont(9), colors().muted);
  if (sum.unpriced > 0) {
    addText(stack, `${scaled(sum.unpriced, ['', 'K', 'M'])} unpriced`, Font.systemFont(9), colors().muted);
  }
}

/** The provider's name, then how current the numbers are. Orange means the Mac did not answer. */
function addFooter(widget, provider, stale, now) {
  widget.addSpacer();
  const row = widget.addStack();
  row.layoutHorizontally();
  row.centerAlignContent();
  addText(row, provider.title, Font.boldSystemFont(10), colors().text);
  row.addSpacer(5);
  const label = ageLabel(stale, now) ?? `updated ${staleLabel(now, now).slice(6)}`;
  addText(row, label, Font.systemFont(9), stale.staleSince ? new Color(PACE_COLORS.aggressive) : colors().muted);
}

function usageWindows(readings) {
  return readings.usage?.data?.usage?.windows ?? [];
}

/** The two windows the small and rectangular sizes have room for: all but Fable's. */
function mainWindows(readings) {
  return usageWindows(readings)
    .filter((w) => w.kind !== 'weekFable')
    .slice(0, 2);
}

function costSums(readings) {
  if (!readings.trends) return null;
  // Summed against the time the digests were read, so a stale reading from yesterday
  // still shows yesterday's "today" rather than a zero; the footer says when that was.
  return summarizeCost(readings.trends.data?.digests, new Date(readings.trends.at));
}

function unavailableText(readings) {
  if (!readings.usage) return 'No reading yet';
  return readings.usage.data?.usage?.unavailable ?? 'No usage windows';
}

/** Why there are no gauges. The servers answer in a sentence, so it may wrap. */
function addUnavailable(stack, readings) {
  addText(stack, unavailableText(readings), Font.systemFont(11), colors().muted).lineLimit = 4;
}

function buildSmall(widget, provider, readings, stale, now) {
  const windows = mainWindows(readings);
  if (windows.length === 0) addUnavailable(widget, readings);
  windows.forEach((w, i) => {
    if (i > 0) widget.addSpacer(6);
    addGauge(widget, w, now, 120);
  });
  const sums = costSums(readings);
  if (sums) {
    widget.addSpacer(8);
    const row = widget.addStack();
    row.layoutHorizontally();
    const today = row.addStack();
    today.layoutVertically();
    addCost(today, 'Today', sums.today, { detail: false });
    row.addSpacer();
    const week = row.addStack();
    week.layoutVertically();
    addCost(week, '7 days', sums.week, { detail: false });
  }
  addFooter(widget, provider, stale, now);
}

function buildMedium(widget, provider, readings, stale, now) {
  const body = widget.addStack();
  body.layoutHorizontally();
  const gauges = body.addStack();
  gauges.layoutVertically();
  const windows = usageWindows(readings);
  if (windows.length === 0) addUnavailable(gauges, readings);
  windows.forEach((w, i) => {
    if (i > 0) gauges.addSpacer(5);
    addGauge(gauges, w, now, 170);
  });
  body.addSpacer(16);
  const costs = body.addStack();
  costs.layoutVertically();
  const sums = costSums(readings);
  if (sums) {
    addCost(costs, 'Today', sums.today, { detail: true });
    costs.addSpacer(8);
    addCost(costs, '7 days', sums.week, { detail: true });
  } else {
    addText(costs, 'No cost yet', Font.systemFont(11), colors().muted);
  }
  addFooter(widget, provider, stale, now);
}

/** Lock Screen sizes. They cannot be stacked, so each carries its provider's initial, as Notch does. */
function buildAccessory(widget, family, provider, readings, stale, now) {
  const initial = provider.title[0];
  const top = headline(usageWindows(readings));
  const sums = costSums(readings);
  const today = sums ? formatCost(sums.today) : '–';
  if (family === 'accessoryInline') {
    const usage = top ? `${initial} ${windowText(top)}` : provider.title;
    // iOS cuts a long inline text at the end, so the time goes before the cost.
    const since = stale.lastRequest ?? stale.staleSince;
    const time = since ? shortStaleTime(since, now) : null;
    const age = time ? ` ${top && hasReset(top) ? 'since' : 'as of'} ${time}` : '';
    // Limits older than a saved cost must not lend it their date.
    const costTime = stale.staleSince ? shortStaleTime(stale.staleSince, now) : null;
    const costAge = costTime && costTime !== time ? ` as of ${costTime}` : '';
    widget.addText(`${usage}${age} · ${today}${costAge}`);
    return;
  }
  if (family === 'accessoryCircular') {
    widget.addAccessoryWidgetBackground = true;
    const since = stale.lastRequest ?? stale.usageStaleSince;
    const stack = widget.addStack();
    stack.size = new Size(64, 64);
    stack.backgroundImage = ringImage(top?.utilization ?? 0, 64, {
      mark: top && hasReset(top) ? `${initial} ↺` : initial,
      time: since ? shortStaleTime(since, now) : null,
      paused: stale.usageStaleSince !== null,
    });
    stack.centerAlignContent();
    const pct = stack.addText(top ? formatPercent(top.utilization) : '–');
    pct.font = Font.boldSystemFont(14);
    pct.minimumScaleFactor = 0.5;
    return;
  }
  // accessoryRectangular fits three lines: the two main windows, then today's cost. When there
  // is an age to show, both windows share the first line and the age takes the third.
  const age = ageLabel(stale, now);
  const windows = mainWindows(readings).map(windowText);
  const usageLines = age && windows.length > 0 ? [windows.join(' · ')] : windows;
  const lines = [...usageLines, `Today ${today}`];
  if (age) lines.push(age);
  lines[0] = `${initial} ${lines[0]}`;
  lines.forEach((text, i) => {
    const line = widget.addText(text);
    line.font = i < usageLines.length ? Font.semiboldSystemFont(12) : Font.systemFont(12);
    line.lineLimit = 1;
    line.minimumScaleFactor = 0.6;
  });
}

async function main() {
  const now = new Date();
  const { provider, base } = parseParameter(args.widgetParameter);
  const [usage, trends] = await Promise.all([
    fetchJson(`${base}/api/usage`),
    fetchJson(`${base}${provider.costRoute}?days=${WEEK_DAYS}`),
  ]);
  const { next, ...stale } = resolveReadings({ usage, trends }, readCache(provider), now, provider);
  if (usage || trends) writeCache(provider, next);

  const family = config.widgetFamily ?? 'medium';
  const widget = new ListWidget();
  widget.refreshAfterDate = new Date(now.getTime() + REFRESH_MINUTES * 60000);
  if (family.startsWith('accessory')) {
    buildAccessory(widget, family, provider, next, stale, now);
  } else {
    widget.backgroundColor = colors().background;
    widget.setPadding(12, 14, 10, 14);
    if (family === 'small') buildSmall(widget, provider, next, stale, now);
    else buildMedium(widget, provider, next, stale, now);
  }

  if (config.runsInWidget) Script.setWidget(widget);
  else await widget.presentMedium();
  Script.complete();
}

// The test harness defines `claudeWidgetExports` and gets the pure helpers; Scriptable never
// does, so on the phone this draws the widget.
if (globalThis.claudeWidgetExports) {
  Object.assign(globalThis.claudeWidgetExports, {
    parseParameter,
    resolveBaseUrl,
    dayKey,
    shiftDay,
    summarizeCost,
    headline,
    formatUsd,
    formatCost,
    formatPercent,
    formatDuration,
    resetsIn,
    staleLabel,
    shortStaleTime,
    resolveReadings,
  });
} else {
  await main();
}
