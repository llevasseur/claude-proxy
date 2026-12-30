import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  jsonResponseIdentity,
  makeSidecar,
  rateLimitObservationFromHeaders,
  responsesRequestModel,
  SseResponseObserver,
} from '../src/observe.ts';

const usage = {
  input_tokens: 100,
  input_tokens_details: { cached_tokens: 40 },
  output_tokens: 30,
  output_tokens_details: { reasoning_tokens: 20 },
  total_tokens: 130,
};

test('recognizes only structured Responses request and response values', () => {
  assert.equal(responsesRequestModel(Buffer.from('{"model":"gpt-5","input":"private"}')), 'gpt-5');
  assert.equal(responsesRequestModel(Buffer.from('{not json')), null);
  assert.equal(responsesRequestModel(Buffer.from('{"model":3}')), null);
  assert.deepEqual(jsonResponseIdentity(Buffer.from(JSON.stringify({ object: 'response', model: 'gpt-5', usage }))), {
    model: 'gpt-5',
    usage: {
      inputTokens: 100,
      cachedInputTokens: 40,
      outputTokens: 30,
      reasoningOutputTokens: 20,
      totalTokens: 130,
    },
  });
  assert.equal(jsonResponseIdentity(Buffer.from(JSON.stringify({ object: 'future', model: 'gpt-5', usage }))), null);
});

test('extracts final authoritative usage from an SSE sequence split at arbitrary bytes', () => {
  const observer = new SseResponseObserver();
  const completed = `event: response.completed\r\ndata: ${JSON.stringify({
    type: 'response.completed',
    response: { object: 'response', model: 'gpt-5', usage },
  })}\r\n\r\n`;
  const wire = `event: response.output_text.delta\r\ndata: {"type":"response.output_text.delta","delta":"private"}\r\n\r\n${completed}data: [DONE]\n\n`;
  for (let index = 0; index < wire.length; index += 7) observer.push(Buffer.from(wire.slice(index, index + 7)));

  assert.deepEqual(observer.finish(), {
    model: 'gpt-5',
    usage: {
      inputTokens: 100,
      cachedInputTokens: 40,
      outputTokens: 30,
      reasoningOutputTokens: 20,
      totalTokens: 130,
    },
  });
});

test('ignores malformed usage and prices unknown models as unavailable', () => {
  const observer = new SseResponseObserver();
  observer.push(Buffer.from('event: future.event\ndata: not-json\n\n'));
  observer.push(
    Buffer.from(
      `data: ${JSON.stringify({
        type: 'response.completed',
        response: { object: 'response', model: 'future-model', usage },
      })}\n\n`,
    ),
  );
  const identity = observer.finish();
  assert.ok(identity);
  assert.deepEqual(
    makeSidecar({
      endpoint: '/v1/responses',
      responseStatus: 200,
      requestId: null,
      identity,
      recordId: 'record-1',
      timestamp: '2026-08-19T12:00:00.000Z',
    }).costUnavailableReason,
    { code: 'unknown-model', model: 'future-model' },
  );
});

test('derives a rate-limit observation from response headers without keeping raw header values', () => {
  const headers = {
    'x-codex-primary-used-percent': '42.5',
    'X-Codex-Primary-Window-Minutes': '300',
    'x-codex-primary-reset-at': '1787500000',
    'x-codex-secondary-used-percent': '10',
    'x-codex-secondary-window-minutes': '10080',
    'x-codex-secondary-reset-at': '1788000000',
    'x-request-id': 'req-1',
  };
  const observation = rateLimitObservationFromHeaders(headers);
  assert.deepEqual(observation, {
    planType: null,
    primary: { percentUsed: 42.5, limitWindowSeconds: 18_000, resetAtEpochSeconds: 1_787_500_000 },
    secondary: { percentUsed: 10, limitWindowSeconds: 604_800, resetAtEpochSeconds: 1_788_000_000 },
  });

  const sidecar = makeSidecar({
    endpoint: '/backend-api/codex/responses',
    responseStatus: 200,
    requestId: 'req-1',
    identity: {
      model: 'gpt-5',
      usage: {
        inputTokens: 100,
        cachedInputTokens: 40,
        outputTokens: 30,
        reasoningOutputTokens: 20,
        totalTokens: 130,
      },
    },
    recordId: 'record-2',
    timestamp: '2026-08-19T12:00:00.000Z',
    rateLimit: observation,
  });
  assert.deepEqual(sidecar.rateLimit, observation);
  assert.equal(JSON.stringify(sidecar).includes('window-minutes'), false);
});

test('passes x-codex-plan-type through as planType and stays null without it', () => {
  const windowHeaders = {
    'x-codex-primary-used-percent': '1',
    'x-codex-primary-window-minutes': '10080',
    'x-codex-primary-reset-at': '1788140615',
  };
  assert.equal(rateLimitObservationFromHeaders({ ...windowHeaders, 'X-Codex-Plan-Type': 'plus' })?.planType, 'plus');
  assert.equal(rateLimitObservationFromHeaders(windowHeaders)?.planType, null);
});

test('drops malformed or absent header families instead of guessing', () => {
  assert.equal(rateLimitObservationFromHeaders({}), null);
  assert.equal(rateLimitObservationFromHeaders({ 'x-codex-primary-used-percent': '101' }), null);
  assert.equal(rateLimitObservationFromHeaders({ 'x-codex-primary-used-percent': '10' }), null);
  assert.deepEqual(
    rateLimitObservationFromHeaders({ 'x-codex-primary-used-percent': '0', 'x-codex-primary-window-minutes': '0' }),
    null,
  );
});
