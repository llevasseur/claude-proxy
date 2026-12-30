import { writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { afterEach, describe, expect, test } from 'vitest';
import { LiveUsageService } from '../src/service.ts';
import { config, sidecar, temporaryDirectory, writeSidecar } from './helpers.ts';

const services: LiveUsageService[] = [];
const cleanups: Array<() => Promise<void>> = [];
afterEach(async () => {
  await Promise.all(services.splice(0).map((service) => service.close()));
  await Promise.all(cleanups.splice(0).map((cleanup) => cleanup()));
});

async function start(
  now: Date,
  prepare?: (directory: string) => Promise<void>,
): Promise<{ service: LiveUsageService; origin: string; directory: string }> {
  const temporary = await temporaryDirectory();
  cleanups.push(temporary.cleanup);
  await prepare?.(temporary.path);
  const service = new LiveUsageService(config(temporary.path), () => now);
  services.push(service);
  const address = await service.start();
  return { service, origin: `http://${address.host}:${address.port}`, directory: temporary.path };
}

describe('Bike API', () => {
  test('reports readiness, healthy proxy state, and an empty Today summary', async () => {
    const now = new Date('2026-08-19T18:00:00.000Z');
    const { origin } = await start(now, async (directory) => {
      await writeFile(
        join(directory, 'proxy-status.json'),
        JSON.stringify({ state: 'ready', updatedAt: '2026-08-19T17:59:00.000Z' }),
      );
    });
    const health = await fetch(`${origin}/api/health`).then((response) => response.json());
    const summary = await fetch(`${origin}/api/summary`).then((response) => response.json());

    expect(health).toMatchObject({
      ready: true,
      server: { status: 'ready' },
      proxy: { status: 'healthy', state: 'ready' },
      database: { status: 'ready', schemaVersion: 3 },
      ingest: { rejectedSidecars: 0 },
      sse: { subscribers: 0 },
    });
    expect(summary).toMatchObject({
      requestCount: 0,
      inputTokens: 0,
      outputTokens: 0,
      totalTokens: 0,
      latestEventTimestamp: null,
      reportTimezone: 'America/New_York',
      cost: { currency: 'USD', amountUsd: '0.000000' },
      costUnavailableReason: null,
    });
  });

  test('serves complete and explicitly unavailable aggregate costs', async () => {
    const now = new Date('2026-08-19T18:00:00.000Z');
    const complete = await start(now, async (directory) => {
      await writeSidecar(directory, 'one.audit.json', sidecar('one'));
    });
    expect(await fetch(`${complete.origin}/api/summary`).then((response) => response.json())).toMatchObject({
      requestCount: 1,
      inputTokens: 10,
      outputTokens: 4,
      totalTokens: 14,
      cost: { currency: 'USD', amountUsd: '0.000053' },
      costUnavailableReason: null,
    });

    const unavailable = await start(now, async (directory) => {
      await writeSidecar(
        directory,
        'unknown.audit.json',
        sidecar('unknown', undefined, { unavailable: true, model: 'model-from-the-future' }),
      );
    });
    expect(await fetch(`${unavailable.origin}/api/summary`).then((response) => response.json())).toMatchObject({
      requestCount: 1,
      cost: null,
      costUnavailableReason: { code: 'aggregate-incomplete', detail: 'unknown-model' },
    });
  });

  test('uses report-timezone boundaries across midnight and daylight-saving changes', async () => {
    const now = new Date('2026-03-08T16:00:00.000Z');
    const { origin } = await start(now, async (directory) => {
      await writeSidecar(directory, 'before.audit.json', sidecar('before', '2026-03-08T04:59:59.000Z'));
      await writeSidecar(directory, 'today.audit.json', sidecar('today', '2026-03-08T05:00:00.000Z'));
    });
    const summary = await fetch(`${origin}/api/summary`).then((response) => response.json());
    expect(summary).toMatchObject({
      requestCount: 1,
      startInclusive: '2026-03-08T05:00:00.000Z',
      endExclusive: '2026-03-09T04:00:00.000Z',
    });
  });

  test('degrades safely for malformed status and sanitizes errors', async () => {
    const now = new Date('2026-08-19T18:00:00.000Z');
    const { origin } = await start(now, async (directory) => {
      await writeFile(join(directory, 'proxy-status.json'), '{secret');
      await writeFile(join(directory, 'bad.audit.json'), '{private prompt');
    });
    const health = await fetch(`${origin}/api/health`).then((response) => response.json());
    const missing = await fetch(`${origin}/private?secret=do-not-return`);
    expect(health).toMatchObject({ proxy: { status: 'unavailable' }, ingest: { rejectedSidecars: 1 } });
    expect(await missing.json()).toEqual({ error: 'not_found' });
  });

  test('serves the newest limits in the usage shape the notch reads, over REST and SSE', async () => {
    const now = new Date('2026-08-19T18:00:00.000Z');
    const resetAtEpochSeconds = now.getTime() / 1000 + 9_000;
    const observation = (percentUsed: number) => ({
      planType: 'plus',
      primary: { percentUsed, limitWindowSeconds: 18_000, resetAtEpochSeconds },
      secondary: null,
    });
    const { service, origin, directory } = await start(now, async (path) => {
      const older = sidecar('older', '2026-08-19T16:00:00.000Z', { rateLimit: observation(10) });
      const newer = sidecar('newer', '2026-08-19T17:00:00.000Z', { rateLimit: observation(25) });
      await writeSidecar(path, 'a.audit.json', newer);
      await writeSidecar(path, 'b.audit.json', older);
      await writeSidecar(path, 'c.audit.json', sidecar('headerless', '2026-08-19T17:30:00.000Z'));
      // A long stream: its limits predate the newer request's, though it finished later.
      const stale = { ...observation(5), observedAt: '2026-08-19T16:30:00.000Z' };
      await writeSidecar(path, 'e.audit.json', sidecar('slow', '2026-08-19T17:40:00.000Z', { rateLimit: stale }));
    });
    const body = await fetch(`${origin}/api/usage`).then((response) => response.json());
    expect(body).toMatchObject({
      usage: { observedAt: '2026-08-19T17:00:00.000Z', windows: [{ kind: '5h', utilization: 0.25 }] },
    });

    const stream = await fetch(`${origin}/api/usage/stream`);
    const reader = stream.body?.getReader();
    const decoder = new TextDecoder();
    let received = '';
    const readUntil = async (marker: string): Promise<void> => {
      while (!received.includes(marker)) received += decoder.decode((await reader?.read())?.value);
    };
    await readUntil('"utilization":0.25');
    expect(received).toContain('event: snapshot');
    const latest = sidecar('latest', '2026-08-19T17:45:00.000Z', { rateLimit: observation(40) });
    await writeSidecar(directory, 'd.audit.json', latest);
    await service.reconcile();
    await readUntil('"utilization":0.4');
    expect(received).toContain('event: update');
    await reader?.cancel();
  });

  test('an idle server does not push an update on every pass', async () => {
    const temporary = await temporaryDirectory();
    const observation = {
      planType: 'plus',
      primary: { percentUsed: 25, limitWindowSeconds: 18_000, resetAtEpochSeconds: 1_787_170_000 },
      secondary: null,
    };
    await writeSidecar(
      temporary.path,
      'a.audit.json',
      sidecar('a', '2026-08-19T17:00:00.000Z', { rateLimit: observation }),
    );
    let ms = Date.parse('2026-08-19T18:00:05.000Z');
    const service = new LiveUsageService(config(temporary.path), () => new Date(ms));
    const { host, port } = await service.start();
    const reader = (await fetch(`http://${host}:${port}/api/usage/stream`)).body?.getReader();
    for (let pass = 0; pass < 4; pass += 1) {
      ms += 5000;
      await service.reconcile();
    }
    ms += 60_000;
    await service.reconcile();
    await service.close();
    let received = '';
    const decoder = new TextDecoder();
    for (;;) {
      const chunk = await reader?.read();
      if (chunk === undefined || chunk.done) break;
      received += decoder.decode(chunk.value);
    }
    await temporary.cleanup();
    expect(received.match(/event: update/g)).toHaveLength(1);
  });

  test('says why there are no limits before any request carried them', async () => {
    const { origin } = await start(new Date('2026-08-19T18:00:00.000Z'));
    const body = await fetch(`${origin}/api/usage`).then((response) => response.json());
    expect(body).toMatchObject({ usage: { windows: [], observedAt: null } });
    expect(JSON.stringify(body)).toContain('No GPT limits seen yet');
  });

  test('serves trailing day digests and rejects a bad day count', async () => {
    const now = new Date('2026-08-19T18:00:00.000Z');
    const { origin } = await start(now, async (path) => {
      await writeSidecar(path, 'a.audit.json', sidecar('today'));
      // 03:00Z on the 18th is still the 17th in the report timezone.
      await writeSidecar(path, 'b.audit.json', sidecar('edge', '2026-08-18T03:00:00.000Z'));
    });
    const dates = async (query: string): Promise<string[]> => {
      const body = await fetch(`${origin}/api/digests${query}`).then((response) => response.json());
      // SAFETY: the route under test answers this shape, and a wrong one fails the assertions below.
      return (body as { digests: { date: string }[] }).digests.map((digest) => digest.date);
    };
    expect(await dates('')).toEqual(['2026-08-19']);
    expect(await dates('?days=2')).toEqual(['2026-08-19']);
    expect(await dates('?days=3')).toEqual(['2026-08-17', '2026-08-19']);
    for (const bad of ['0', '366', 'x']) {
      expect((await fetch(`${origin}/api/digests?days=${bad}`)).status).toBe(400);
    }
  });
});
