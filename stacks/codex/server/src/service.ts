import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import type { DayDigest, ResolvedCalendarRange, UsageMeters } from '@agent-proxy/codex-core';
import {
  aggregateDailyBuckets,
  aggregateRangeFromBuckets,
  buildDayDigests,
  buildUsageMeters,
  formatReportDate,
  getTodayWindow,
  resolveCalendarRange,
} from '@agent-proxy/codex-core';
import type { ServerConfig } from './config.ts';
import { UsageDatabase } from './database.ts';
import { EventHub } from './events.ts';
import { SidecarIngestor } from './ingest.ts';

const HISTORY_DEFAULT_LIMIT = 50;
const HISTORY_MAX_LIMIT = 200;
const DIGEST_MAX_DAYS = 365;
const DAY_MS = 86_400_000;
const MINUTE_MS = 60_000;

type ProxyState = 'starting' | 'ready' | 'upstream-error' | 'shutdown';

interface ProxyStatusFile {
  readonly state: ProxyState;
  readonly updatedAt: string;
}

class BadRequestError extends Error {}

function json(response: import('node:http').ServerResponse, status: number, body: unknown): void {
  response.writeHead(status, { 'content-type': 'application/json; charset=utf-8' });
  response.end(`${JSON.stringify(body)}\n`);
}

function calendarParameter(searchParams: URLSearchParams, name: string): string | null {
  const value = searchParams.get(name);
  if (value === null) return null;
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) throw new BadRequestError(`${name} must be a YYYY-MM-DD calendar date`);
  return value;
}

function pagination(searchParams: URLSearchParams): Readonly<{ limit: number; offset: number }> {
  const rawLimit = searchParams.get('limit');
  const rawOffset = searchParams.get('offset');
  const limit = rawLimit === null ? HISTORY_DEFAULT_LIMIT : Number(rawLimit);
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > HISTORY_MAX_LIMIT) {
    throw new BadRequestError(`limit must be an integer between 1 and ${HISTORY_MAX_LIMIT}`);
  }
  const offset = rawOffset === null ? 0 : Number(rawOffset);
  if (!Number.isSafeInteger(offset) || offset < 0) throw new BadRequestError('offset must be a non-negative integer');
  return Object.freeze({ limit, offset });
}

function digestDays(searchParams: URLSearchParams): number {
  const raw = searchParams.get('days');
  const days = raw === null ? 1 : Number(raw);
  if (!Number.isSafeInteger(days) || days < 1 || days > DIGEST_MAX_DAYS) {
    throw new BadRequestError(`days must be an integer between 1 and ${DIGEST_MAX_DAYS}`);
  }
  return days;
}

/** The report day `days - 1` before today, by calendar arithmetic so a clock change cannot shift it. */
function firstReportDay(todayStart: Date, days: number, reportTimezone: string): string {
  const today = new Date(`${formatReportDate(todayStart.getTime(), reportTimezone)}T00:00:00.000Z`);
  return new Date(today.getTime() - (days - 1) * DAY_MS).toISOString().slice(0, 10);
}

function resolveRange(searchParams: URLSearchParams, now: Date, reportTimezone: string): ResolvedCalendarRange {
  return resolveCalendarRange(
    calendarParameter(searchParams, 'from'),
    calendarParameter(searchParams, 'to'),
    now,
    reportTimezone,
  );
}

function validProxyStatus(value: unknown): value is ProxyStatusFile {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) return false;
  const status = value as Record<string, unknown>;
  return (
    ['starting', 'ready', 'upstream-error', 'shutdown'].includes(String(status.state)) &&
    typeof status.updatedAt === 'string' &&
    !Number.isNaN(Date.parse(status.updatedAt))
  );
}

export class LiveUsageService {
  private readonly database: UsageDatabase;
  private readonly events = new EventHub();
  private readonly usageEvents = new EventHub<Readonly<{ usage: UsageMeters }>>();
  private readonly ingestor: SidecarIngestor;
  private dataVersion = 0;
  private ready = false;
  private startedAt: string | null = null;
  private proxy: Readonly<{
    status: 'healthy' | 'degraded' | 'unavailable';
    state: ProxyState | null;
    updatedAt: string | null;
  }> = Object.freeze({ status: 'unavailable', state: null, updatedAt: null });
  private readonly server = createServer(async (request, response) => {
    try {
      await this.route(request, response);
    } catch {
      if (!response.headersSent) json(response, 500, { error: 'internal_error' });
      else response.end();
    }
  });

  constructor(
    private readonly config: ServerConfig,
    private readonly clock: () => Date = () => new Date(),
  ) {
    this.database = new UsageDatabase(config.databasePath);
    this.ingestor = new SidecarIngestor(config.auditDirectory, this.database, clock, async (result) => {
      if (result.changed) {
        this.dataVersion += 1;
        this.events.publishDataVersion(this.dataVersion);
      }
      await this.refresh();
    });
  }

  private async readProxyStatus(): Promise<void> {
    try {
      const parsed: unknown = JSON.parse(await readFile(this.config.proxyStatusPath, 'utf8'));
      if (!validProxyStatus(parsed)) throw new Error('invalid proxy status');
      this.proxy = Object.freeze({
        status: parsed.state === 'ready' ? 'healthy' : 'degraded',
        state: parsed.state,
        updatedAt: parsed.updatedAt,
      });
    } catch {
      this.proxy = Object.freeze({ status: 'unavailable', state: null, updatedAt: null });
    }
  }

  health(): unknown {
    const diagnostics = this.database.diagnostics();
    return Object.freeze({
      ready: this.ready,
      server: Object.freeze({ status: this.ready ? 'ready' : 'starting', startedAt: this.startedAt }),
      proxy: this.proxy,
      database: Object.freeze({
        status: 'ready',
        path: this.database.path,
        schemaVersion: this.database.schemaVersion,
        journalMode: this.database.journalMode,
        recordCount: diagnostics.recordCount,
      }),
      ingest: Object.freeze({
        lastSuccessfulAt: diagnostics.lastSuccessfulIngest,
        rejectedSidecars: diagnostics.rejectedSidecars,
      }),
      sse: Object.freeze({ subscribers: this.events.subscriberCount }),
    });
  }

  summary(): unknown {
    return this.database.summary(this.clock(), this.config.reportTimezone);
  }

  snapshot(): Readonly<{ health: unknown; summary: unknown }> {
    return Object.freeze({ health: this.health(), summary: this.summary() });
  }

  /** Subscription limits, in the shape of claude's `/api/usage`. */
  usage(now = this.clock()): Readonly<{ usage: UsageMeters }> {
    return Object.freeze({ usage: buildUsageMeters(this.database.latestRateLimit(), now) });
  }

  /** The trailing `days` report days, in the shape of claude's `/api/trends`. */
  digests(days: number): Readonly<{ digests: readonly DayDigest[] }> {
    const { reportTimezone } = this.config;
    const today = getTodayWindow(this.clock(), reportTimezone);
    // A day of slack covers a clock change; the filter below trims to the count asked for.
    const range = Object.freeze({
      reportTimezone,
      startInclusive: new Date(today.start.getTime() - (days + 1) * DAY_MS),
      endExclusive: today.end,
    });
    const first = firstReportDay(today.start, days, reportTimezone);
    const digests = buildDayDigests(this.database.sidecarsInRange(range, []), reportTimezone);
    return Object.freeze({ digests: digests.filter((digest) => digest.date >= first) });
  }

  async refresh(): Promise<boolean> {
    await this.readProxyStatus();
    // Pace moves with the clock, so an exact time would make every pass look like a change.
    const minute = Math.floor(this.clock().getTime() / MINUTE_MS) * MINUTE_MS;
    this.usageEvents.publish(this.usage(new Date(minute)));
    return this.events.publish(this.snapshot());
  }

  async reconcile(): Promise<void> {
    await this.ingestor.reconcile();
  }

  private async route(
    request: import('node:http').IncomingMessage,
    response: import('node:http').ServerResponse,
  ): Promise<void> {
    const url = new URL(request.url ?? '/', 'http://localhost');
    if (request.method !== 'GET') {
      json(response, 405, { error: 'method_not_allowed' });
      return;
    }
    if (url.pathname === '/api/health') {
      json(response, 200, this.health());
      return;
    }
    if (url.pathname === '/api/summary') {
      json(response, 200, this.summary());
      return;
    }
    if (url.pathname === '/api/history') {
      this.handleHistory(url.searchParams, response);
      return;
    }
    if (url.pathname === '/api/trends') {
      this.handleTrends(url.searchParams, response);
      return;
    }
    if (url.pathname === '/api/usage') {
      json(response, 200, this.usage());
      return;
    }
    if (url.pathname === '/api/usage/stream') {
      this.usageEvents.subscribe(response, this.usage());
      return;
    }
    if (url.pathname === '/api/digests') {
      this.handleDigests(url.searchParams, response);
      return;
    }
    if (url.pathname === '/api/events') {
      this.events.subscribe(response, this.snapshot());
      return;
    }
    json(response, 404, { error: 'not_found' });
  }

  private handleHistory(searchParams: URLSearchParams, response: import('node:http').ServerResponse): void {
    try {
      const range = resolveRange(searchParams, this.clock(), this.config.reportTimezone);
      const { limit, offset } = pagination(searchParams);
      const page = this.database.history(range, searchParams.getAll('model'), limit, offset);
      json(response, 200, {
        dataVersion: this.dataVersion,
        total: page.total,
        limit,
        offset,
        records: page.records,
      });
    } catch (error) {
      if (error instanceof BadRequestError || error instanceof RangeError) {
        json(response, 400, { error: 'invalid_query' });
        return;
      }
      throw error;
    }
  }

  private handleDigests(searchParams: URLSearchParams, response: import('node:http').ServerResponse): void {
    try {
      json(response, 200, this.digests(digestDays(searchParams)));
    } catch (error) {
      if (error instanceof BadRequestError) {
        json(response, 400, { error: 'invalid_query' });
        return;
      }
      throw error;
    }
  }

  private handleTrends(searchParams: URLSearchParams, response: import('node:http').ServerResponse): void {
    try {
      const from = calendarParameter(searchParams, 'from');
      const to = calendarParameter(searchParams, 'to');
      const now = this.clock();
      const range = resolveCalendarRange(from, to, now, this.config.reportTimezone);
      const events = this.database.sidecarsInRange(range, searchParams.getAll('model'));
      const buckets = aggregateDailyBuckets(events, from, to, now, this.config.reportTimezone);
      json(response, 200, {
        dataVersion: this.dataVersion,
        reportTimezone: range.reportTimezone,
        startInclusive: range.startInclusive?.toISOString() ?? null,
        endExclusive: range.endExclusive.toISOString(),
        buckets,
        total: aggregateRangeFromBuckets(buckets),
      });
    } catch (error) {
      if (error instanceof BadRequestError || error instanceof RangeError) {
        json(response, 400, { error: 'invalid_query' });
        return;
      }
      throw error;
    }
  }

  async start(): Promise<Readonly<{ host: string; port: number }>> {
    await this.ingestor.reconcile();
    await this.readProxyStatus();
    await new Promise<void>((resolve, reject) => {
      this.server.once('error', reject);
      this.server.listen(this.config.port, this.config.host, () => {
        this.server.off('error', reject);
        resolve();
      });
    });
    this.ready = true;
    this.startedAt = this.clock().toISOString();
    this.events.startKeepalives(this.config.keepaliveIntervalMs);
    this.usageEvents.startKeepalives(this.config.keepaliveIntervalMs);
    await this.ingestor.start(this.config.reconcileIntervalMs);
    this.events.publish(this.snapshot());
    const address = this.server.address() as AddressInfo;
    return Object.freeze({ host: address.address, port: address.port });
  }

  async close(): Promise<void> {
    this.ready = false;
    this.events.publish(this.snapshot());
    await this.ingestor.close();
    this.events.close();
    this.usageEvents.close();
    if (this.server.listening) {
      await new Promise<void>((resolve, reject) => this.server.close((error) => (error ? reject(error) : resolve())));
    }
    this.database.close();
  }
}
