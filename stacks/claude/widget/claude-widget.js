// Claude usage widget for Scriptable (https://scriptable.app).
//
// Shows what Claude Notch shows: the usage gauges from `/api/usage` and today's and the last
// seven days' cost from `/api/trends`, read from claude's server over Tailscale Serve. When
// the server does not answer, the last reading is drawn again with an "as of" label.
// Setup, and why the Mac has to be awake: README.md beside this file.

// The Tailscale Serve URL of the Mac running claude's server, no trailing slash. A widget's
// Parameter field overrides it, so one copy of the script can serve several Macs.
const BASE_URL = 'https://your-mac.your-tailnet.ts.net:8443';

// The server buckets days in Eastern time (`REPORT_TZ` in claude-core), so "today" is
// computed there too, never in the phone's own zone.
const REPORT_TZ = 'America/New_York';
const WEEK_DAYS = 7;
const REQUEST_TIMEOUT_S = 10;
const REFRESH_MINUTES = 15;
const CACHE_FILE = 'claude-widget-cache.json';

const PACE_COLORS = {
  safe: '#34C759',
  'on-pace': '#FFCC00',
  aggressive: '#FF9500',
  exhausted: '#FF3B30',
};
const PACE_SEVERITY = { safe: 0, 'on-pace': 1, aggressive: 2, exhausted: 3 };
const SHORT_LABELS = { '5h': '5h', week: 'Week', weekFable: 'Fable' };
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

// --- Pure helpers (exercised by claude-widget.test.mjs) ---

/** The widget's Parameter when set, else `fallback`; trailing slashes dropped. */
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
 * Today's and the trailing week's totals out of `/api/trends` digests, as `CostAggregator`
 * sums them: days outside the window drop out, idle days the server omits count as zero.
 */
function summarizeCost(digests, now) {
  const today = dayKey(now);
  const weekStart = shiftDay(today, -(WEEK_DAYS - 1));
  const sums = { today: { cost: 0, requests: 0 }, week: { cost: 0, requests: 0 } };
  for (const digest of digests ?? []) {
    if (digest.date < weekStart || digest.date > today) continue;
    sums.week.cost += digest.cost?.total ?? 0;
    sums.week.requests += digest.requestCount ?? 0;
    if (digest.date === today) {
      sums.today.cost += digest.cost?.total ?? 0;
      sums.today.requests += digest.requestCount ?? 0;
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

/** `$76.74` under a thousand, `$1.2K` above, as Notch's `Format.usd`. */
function formatUsd(value) {
  const sign = value < 0 ? '-' : '';
  const a = Math.abs(value);
  if (a >= 1000) return `${sign}$${scaled(a, ['', 'K', 'M', 'B'])}`;
  return `${sign}$${a.toFixed(2)}`;
}

/** A 0…1 fraction as a whole percent. */
function formatPercent(fraction) {
  if (!Number.isFinite(fraction)) return '0%';
  return `${Math.round(fraction * 100)}%`;
}

/** `3h 3m`, `4d 20h`, `12m`, `<1m`; two units at most. */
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

/** `as of 3:42 PM`, with the date in front when the reading is not from today. */
function staleLabel(at, now) {
  const hours = at.getHours() % 12 || 12;
  const minutes = String(at.getMinutes()).padStart(2, '0');
  const time = `${hours}:${minutes} ${at.getHours() < 12 ? 'AM' : 'PM'}`;
  const sameDay = at.toDateString() === now.toDateString();
  return sameDay ? `as of ${time}` : `as of ${MONTHS[at.getMonth()]} ${at.getDate()} ${time}`;
}

/**
 * Merge this run's fetches with the cache. A fetch that answered replaces its cached half;
 * one that failed (null) falls back to it. `staleSince` is the oldest cached half shown, or
 * null when everything on screen is fresh.
 */
function resolveReadings(fresh, cache, now) {
  const at = now.toISOString();
  const next = {
    usage: fresh.usage ? { data: fresh.usage, at } : (cache?.usage ?? null),
    trends: fresh.trends ? { data: fresh.trends, at } : (cache?.trends ?? null),
  };
  const staleTimes = [];
  if (!fresh.usage && next.usage) staleTimes.push(Date.parse(next.usage.at));
  if (!fresh.trends && next.trends) staleTimes.push(Date.parse(next.trends.at));
  const staleSince = staleTimes.length > 0 ? new Date(Math.min(...staleTimes)) : null;
  return { next, staleSince };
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

function cachePath() {
  const fm = FileManager.local();
  return { fm, path: fm.joinPath(fm.documentsDirectory(), CACHE_FILE) };
}

function readCache() {
  const { fm, path } = cachePath();
  if (!fm.fileExists(path)) return null;
  try {
    return JSON.parse(fm.readString(path));
  } catch {
    return null;
  }
}

function writeCache(readings) {
  const { fm, path } = cachePath();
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

/** A ring gauge for the circular Lock Screen widget, traced as line segments. */
function ringImage(fraction, size) {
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
  const reset = resetsIn(window.resetsAt, now);
  if (reset) {
    stack.addSpacer(2);
    addText(stack, `resets in ${reset}`, Font.systemFont(9), colors().muted);
  }
}

function addCost(stack, label, amount, requests) {
  addText(stack, label, Font.mediumSystemFont(10), colors().muted);
  addText(stack, formatUsd(amount), Font.boldSystemFont(16), colors().text);
  if (requests !== null) addText(stack, `${scaled(requests, ['', 'K', 'M'])} req`, Font.systemFont(9), colors().muted);
}

function addFooter(widget, staleSince, now) {
  widget.addSpacer();
  const label = staleSince ? staleLabel(staleSince, now) : `updated ${staleLabel(now, now).slice(6)}`;
  addText(widget, label, Font.systemFont(9), staleSince ? new Color(PACE_COLORS.aggressive) : colors().muted);
}

function usageWindows(readings) {
  return readings.usage?.data?.usage?.windows ?? [];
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

function buildSmall(widget, readings, staleSince, now) {
  const windows = usageWindows(readings).filter((w) => w.kind === '5h' || w.kind === 'week');
  if (windows.length === 0) addText(widget, unavailableText(readings), Font.systemFont(11), colors().muted);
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
    addCost(today, 'Today', sums.today.cost, null);
    row.addSpacer();
    const week = row.addStack();
    week.layoutVertically();
    addCost(week, '7 days', sums.week.cost, null);
  }
  addFooter(widget, staleSince, now);
}

function buildMedium(widget, readings, staleSince, now) {
  const body = widget.addStack();
  body.layoutHorizontally();
  const gauges = body.addStack();
  gauges.layoutVertically();
  const windows = usageWindows(readings);
  if (windows.length === 0) addText(gauges, unavailableText(readings), Font.systemFont(11), colors().muted);
  windows.forEach((w, i) => {
    if (i > 0) gauges.addSpacer(5);
    addGauge(gauges, w, now, 170);
  });
  body.addSpacer(16);
  const costs = body.addStack();
  costs.layoutVertically();
  const sums = costSums(readings);
  if (sums) {
    addCost(costs, 'Today', sums.today.cost, sums.today.requests);
    costs.addSpacer(8);
    addCost(costs, '7 days', sums.week.cost, sums.week.requests);
  } else {
    addText(costs, 'No cost yet', Font.systemFont(11), colors().muted);
  }
  addFooter(widget, staleSince, now);
}

function buildAccessory(widget, family, readings, staleSince) {
  const top = headline(usageWindows(readings));
  const sums = costSums(readings);
  const today = sums ? formatUsd(sums.today.cost) : '–';
  const mark = staleSince ? ' ⏸' : '';
  if (family === 'accessoryInline') {
    const pct = top ? `${SHORT_LABELS[top.kind] ?? top.kind} ${formatPercent(top.utilization)}` : 'Claude';
    widget.addText(`${pct} · ${today}${mark}`);
    return;
  }
  if (family === 'accessoryCircular') {
    widget.addAccessoryWidgetBackground = true;
    const stack = widget.addStack();
    stack.size = new Size(64, 64);
    stack.backgroundImage = ringImage(top?.utilization ?? 0, 64);
    stack.centerAlignContent();
    const pct = stack.addText(top ? formatPercent(top.utilization) : '–');
    pct.font = Font.boldSystemFont(14);
    pct.minimumScaleFactor = 0.5;
    return;
  }
  // accessoryRectangular fits three lines: the 5-hour and weekly windows, then today's cost.
  for (const w of usageWindows(readings).filter((x) => x.kind === '5h' || x.kind === 'week')) {
    const line = widget.addText(`${SHORT_LABELS[w.kind] ?? w.kind} ${formatPercent(w.utilization)}`);
    line.font = Font.semiboldSystemFont(12);
  }
  const cost = widget.addText(`Today ${today}${mark}`);
  cost.font = Font.systemFont(12);
}

async function main() {
  const now = new Date();
  const base = resolveBaseUrl(args.widgetParameter, BASE_URL);
  const [usage, trends] = await Promise.all([
    fetchJson(`${base}/api/usage`),
    fetchJson(`${base}/api/trends?days=${WEEK_DAYS}`),
  ]);
  const { next, staleSince } = resolveReadings({ usage, trends }, readCache(), now);
  if (usage || trends) writeCache(next);

  const family = config.widgetFamily ?? 'medium';
  const widget = new ListWidget();
  widget.refreshAfterDate = new Date(now.getTime() + REFRESH_MINUTES * 60000);
  if (family.startsWith('accessory')) {
    buildAccessory(widget, family, next, staleSince);
  } else {
    widget.backgroundColor = colors().background;
    widget.setPadding(12, 14, 10, 14);
    if (family === 'small') buildSmall(widget, next, staleSince, now);
    else buildMedium(widget, next, staleSince, now);
  }

  if (config.runsInWidget) Script.setWidget(widget);
  else await widget.presentMedium();
  Script.complete();
}

// The test harness defines `claudeWidgetExports` and gets the pure helpers; Scriptable never
// does, so on the phone this draws the widget.
if (globalThis.claudeWidgetExports) {
  Object.assign(globalThis.claudeWidgetExports, {
    resolveBaseUrl,
    dayKey,
    shiftDay,
    summarizeCost,
    headline,
    formatUsd,
    formatPercent,
    formatDuration,
    resetsIn,
    staleLabel,
    resolveReadings,
  });
} else {
  await main();
}
