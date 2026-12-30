import type {
  CostUnavailableReason,
  PricedCost,
  SanitizedAuditSidecarV1,
  SidecarRateLimitObservation,
  UsageTotals,
} from './types.ts';

const TOP_LEVEL_KEYS = [
  'schemaVersion',
  'recordId',
  'timestamp',
  'model',
  'endpoint',
  'responseStatus',
  'requestId',
  'usage',
  'cost',
  'costUnavailableReason',
] as const;
const ALLOWED_TOP_LEVEL_KEYS = [...TOP_LEVEL_KEYS, 'rateLimit'] as const;
const USAGE_KEYS = [
  'inputTokens',
  'cachedInputTokens',
  'outputTokens',
  'reasoningOutputTokens',
  'totalTokens',
] as const;

export const SANITIZED_AUDIT_SIDECAR_SCHEMA_VERSION = 1 as const;
export const SANITIZED_AUDIT_SIDECAR_SCHEMA = Object.freeze({
  $schema: 'https://json-schema.org/draft/2020-12/schema',
  $id: 'https://codex-proxy.local/schema/sanitized-audit-sidecar-v1.json',
  title: 'codex-proxy sanitized audit sidecar v1',
  type: 'object',
  additionalProperties: false,
  required: TOP_LEVEL_KEYS,
  properties: {
    schemaVersion: { const: 1 },
    recordId: { type: 'string', minLength: 1 },
    timestamp: { type: 'string', format: 'date-time' },
    model: { type: 'string', minLength: 1 },
    endpoint: { type: 'string', pattern: '^/' },
    responseStatus: { type: 'integer', minimum: 100, maximum: 599 },
    requestId: { type: ['string', 'null'], minLength: 1 },
    usage: {
      type: 'object',
      additionalProperties: false,
      required: USAGE_KEYS,
      properties: {
        inputTokens: { type: 'integer', minimum: 0 },
        cachedInputTokens: { type: 'integer', minimum: 0 },
        outputTokens: { type: 'integer', minimum: 0 },
        reasoningOutputTokens: { type: 'integer', minimum: 0 },
        totalTokens: { type: 'integer', minimum: 0 },
      },
    },
    cost: {
      type: ['object', 'null'],
      additionalProperties: false,
      required: ['currency', 'amountUsd', 'catalogueVersion'],
      properties: {
        currency: { const: 'USD' },
        amountUsd: { type: 'string', pattern: '^\\d+(?:\\.\\d{1,12})?$' },
        catalogueVersion: { type: 'string', minLength: 1 },
      },
    },
    costUnavailableReason: {
      anyOf: [
        { type: 'null' },
        {
          type: 'object',
          additionalProperties: false,
          required: ['code', 'model'],
          properties: { code: { const: 'unknown-model' }, model: { type: 'string', minLength: 1 } },
        },
        {
          type: 'object',
          additionalProperties: false,
          required: ['code', 'model', 'category'],
          properties: {
            code: { const: 'missing-category-price' },
            model: { type: 'string', minLength: 1 },
            category: { enum: ['input', 'cachedInput', 'output', 'reasoningOutput'] },
          },
        },
        {
          type: 'object',
          additionalProperties: false,
          required: ['code', 'detail'],
          properties: { code: { const: 'aggregate-incomplete' }, detail: { type: 'string', minLength: 1 } },
        },
      ],
    },
    rateLimit: {
      anyOf: [
        { type: 'null' },
        {
          type: 'object',
          additionalProperties: false,
          required: ['planType', 'primary', 'secondary'],
          properties: {
            planType: { type: ['string', 'null'], minLength: 1 },
            observedAt: { type: 'string', format: 'date-time' },
            primary: { $ref: '#/properties/rateLimit/anyOf/1/$defs/window' },
            secondary: {
              anyOf: [{ type: 'null' }, { $ref: '#/properties/rateLimit/anyOf/1/$defs/window' }],
            },
          },
          $defs: {
            window: {
              type: 'object',
              additionalProperties: false,
              required: ['percentUsed', 'limitWindowSeconds', 'resetAtEpochSeconds'],
              properties: {
                percentUsed: { type: 'number', minimum: 0, maximum: 100 },
                limitWindowSeconds: { type: 'integer', minimum: 1 },
                resetAtEpochSeconds: { type: ['integer', 'null'], minimum: 0 },
              },
            },
          },
        },
      ],
    },
  },
  oneOf: [
    { properties: { cost: { type: 'object' }, costUnavailableReason: { type: 'null' } } },
    { properties: { cost: { type: 'null' }, costUnavailableReason: { type: 'object' } } },
  ],
});

export class SidecarValidationError extends Error {
  override readonly name = 'SidecarValidationError';
}

function object(value: unknown, path: string): Record<string, unknown> {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    throw new SidecarValidationError(`${path} must be an object`);
  }
  return value as Record<string, unknown>;
}

function exactKeys(value: Record<string, unknown>, allowed: readonly string[], path: string): void {
  const unknown = Object.keys(value).filter((key) => !allowed.includes(key));
  const missing = allowed.filter((key) => !(key in value));
  if (unknown.length > 0) throw new SidecarValidationError(`${path} contains unknown field ${unknown[0]}`);
  if (missing.length > 0) throw new SidecarValidationError(`${path} is missing field ${missing[0]}`);
}

function string(value: unknown, path: string): string {
  if (typeof value !== 'string' || value.length === 0)
    throw new SidecarValidationError(`${path} must be a non-empty string`);
  return value;
}

// oxlint-disable-next-line anti-slop/no-unknown-parameters -- this is the parser the value is handed to.
function instant(value: unknown, path: string): string {
  const text = string(value, path);
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?Z$/.test(text) || Number.isNaN(Date.parse(text))) {
    throw new SidecarValidationError(`${path} must be an ISO UTC timestamp`);
  }
  return text;
}

function count(value: unknown, path: string): number {
  if (!Number.isSafeInteger(value) || (value as number) < 0) {
    throw new SidecarValidationError(`${path} must be a non-negative safe integer`);
  }
  return value as number;
}

// oxlint-disable-next-line anti-slop/no-unknown-parameters -- this is the parser the value is handed to.
function positiveCount(value: unknown, path: string): number {
  const parsed = count(value, path);
  if (parsed === 0) throw new SidecarValidationError(`${path} must be positive`);
  return parsed;
}

function parseUsage(value: unknown): UsageTotals {
  const usage = object(value, 'sidecar.usage');
  exactKeys(usage, USAGE_KEYS, 'sidecar.usage');
  const result = {
    inputTokens: count(usage.inputTokens, 'sidecar.usage.inputTokens'),
    cachedInputTokens: count(usage.cachedInputTokens, 'sidecar.usage.cachedInputTokens'),
    outputTokens: count(usage.outputTokens, 'sidecar.usage.outputTokens'),
    reasoningOutputTokens: count(usage.reasoningOutputTokens, 'sidecar.usage.reasoningOutputTokens'),
    totalTokens: count(usage.totalTokens, 'sidecar.usage.totalTokens'),
  };
  if (result.cachedInputTokens > result.inputTokens || result.reasoningOutputTokens > result.outputTokens) {
    throw new SidecarValidationError('sidecar usage detail cannot exceed its headline total');
  }
  if (result.totalTokens !== result.inputTokens + result.outputTokens) {
    throw new SidecarValidationError('sidecar totalTokens must equal inputTokens plus outputTokens');
  }
  return Object.freeze(result);
}

function parseCost(value: unknown): PricedCost | null {
  if (value === null) return null;
  const cost = object(value, 'sidecar.cost');
  exactKeys(cost, ['currency', 'amountUsd', 'catalogueVersion'], 'sidecar.cost');
  if (cost.currency !== 'USD') throw new SidecarValidationError('sidecar.cost.currency must be USD');
  const amountUsd = string(cost.amountUsd, 'sidecar.cost.amountUsd');
  if (!/^\d+(?:\.\d{1,12})?$/.test(amountUsd)) throw new SidecarValidationError('sidecar.cost.amountUsd is invalid');
  return Object.freeze({
    currency: 'USD',
    amountUsd,
    catalogueVersion: string(cost.catalogueVersion, 'sidecar.cost.catalogueVersion'),
  });
}

function parseReason(value: unknown): CostUnavailableReason | null {
  if (value === null) return null;
  const reason = object(value, 'sidecar.costUnavailableReason');
  if (reason.code === 'unknown-model') {
    exactKeys(reason, ['code', 'model'], 'sidecar.costUnavailableReason');
    return Object.freeze({ code: 'unknown-model', model: string(reason.model, 'sidecar.costUnavailableReason.model') });
  }
  if (reason.code === 'missing-category-price') {
    exactKeys(reason, ['code', 'model', 'category'], 'sidecar.costUnavailableReason');
    if (!['input', 'cachedInput', 'output', 'reasoningOutput'].includes(String(reason.category))) {
      throw new SidecarValidationError('sidecar.costUnavailableReason.category is invalid');
    }
    return Object.freeze({
      code: 'missing-category-price',
      model: string(reason.model, 'sidecar.costUnavailableReason.model'),
      category: reason.category as 'input' | 'cachedInput' | 'output' | 'reasoningOutput',
    });
  }
  if (reason.code === 'aggregate-incomplete') {
    exactKeys(reason, ['code', 'detail'], 'sidecar.costUnavailableReason');
    return Object.freeze({
      code: 'aggregate-incomplete',
      detail: string(reason.detail, 'sidecar.costUnavailableReason.detail'),
    });
  }
  throw new SidecarValidationError('sidecar.costUnavailableReason.code is invalid');
}

// oxlint-disable-next-line anti-slop/no-unknown-parameters -- this is the parser the value is handed to.
function parseRateLimitWindow(value: unknown): SidecarRateLimitObservation['primary'] {
  const window = object(value, 'sidecar.rateLimit');
  exactKeys(window, ['percentUsed', 'limitWindowSeconds', 'resetAtEpochSeconds'], 'sidecar.rateLimit.window');
  const percentUsed = window.percentUsed;
  // oxlint-disable-next-line anti-slop/no-runtime-typeof -- validating the stored JSON is this function's job.
  if (typeof percentUsed !== 'number' || !Number.isFinite(percentUsed) || percentUsed < 0 || percentUsed > 100) {
    throw new SidecarValidationError('sidecar.rateLimit percentUsed must be a number between 0 and 100');
  }
  const resetAtEpochSeconds =
    window.resetAtEpochSeconds === null
      ? null
      : count(window.resetAtEpochSeconds, 'sidecar.rateLimit.resetAtEpochSeconds');
  return Object.freeze({
    percentUsed,
    limitWindowSeconds: positiveCount(window.limitWindowSeconds, 'sidecar.rateLimit.limitWindowSeconds'),
    resetAtEpochSeconds,
  });
}

// oxlint-disable-next-line anti-slop/no-unknown-parameters -- this is the parser the value is handed to.
function parseRateLimitObservation(value: unknown): SidecarRateLimitObservation | null {
  if (value === null || value === undefined) return null;
  const observation = object(value, 'sidecar.rateLimit');
  // Early records have no `observedAt`.
  exactKeys(
    { observedAt: null, ...observation },
    ['planType', 'observedAt', 'primary', 'secondary'],
    'sidecar.rateLimit',
  );
  const planType =
    observation.planType === null || observation.planType === undefined
      ? null
      : string(observation.planType, 'sidecar.rateLimit.planType');
  const secondaryValue = observation.secondary;
  return Object.freeze({
    planType,
    ...(observation.observedAt === undefined
      ? null
      : { observedAt: instant(observation.observedAt, 'sidecar.rateLimit.observedAt') }),
    primary: parseRateLimitWindow(observation.primary),
    secondary: secondaryValue === null || secondaryValue === undefined ? null : parseRateLimitWindow(secondaryValue),
  });
}

export function parseSanitizedAuditSidecar(value: unknown): SanitizedAuditSidecarV1 {
  const sidecar = object(value, 'sidecar');
  // Records written before limits were captured have no `rateLimit` key at all.
  exactKeys({ rateLimit: null, ...sidecar }, ALLOWED_TOP_LEVEL_KEYS, 'sidecar');
  if (sidecar.schemaVersion !== SANITIZED_AUDIT_SIDECAR_SCHEMA_VERSION) {
    throw new SidecarValidationError('sidecar.schemaVersion is unsupported');
  }
  const timestamp = instant(sidecar.timestamp, 'sidecar.timestamp');
  const endpoint = string(sidecar.endpoint, 'sidecar.endpoint');
  if (!endpoint.startsWith('/')) throw new SidecarValidationError('sidecar.endpoint must start with /');
  const responseStatus = count(sidecar.responseStatus, 'sidecar.responseStatus');
  if (responseStatus < 100 || responseStatus > 599)
    throw new SidecarValidationError('sidecar.responseStatus is invalid');
  const requestId = sidecar.requestId === null ? null : string(sidecar.requestId, 'sidecar.requestId');
  const cost = parseCost(sidecar.cost);
  const costUnavailableReason = parseReason(sidecar.costUnavailableReason);
  if ((cost === null) === (costUnavailableReason === null)) {
    throw new SidecarValidationError('sidecar must contain exactly one of cost or costUnavailableReason');
  }
  return Object.freeze({
    schemaVersion: 1,
    recordId: string(sidecar.recordId, 'sidecar.recordId'),
    timestamp,
    model: string(sidecar.model, 'sidecar.model'),
    endpoint,
    responseStatus,
    requestId,
    usage: parseUsage(sidecar.usage),
    cost,
    costUnavailableReason,
    rateLimit: parseRateLimitObservation(sidecar.rateLimit),
  });
}
