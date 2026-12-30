import type { CostResult, ModelPricing, PriceCategory, UsageTotals } from './types.ts';

export const PRICING_CATALOGUE_VERSION = '2026-12-30';
export const PRICING_SOURCE = 'https://developers.openai.com/api/docs/pricing';

/** Above this many input tokens, long-context rates apply to the whole request. */
export const LONG_CONTEXT_INPUT_TOKENS = 272_000;

type Rates = readonly [input: string, cachedInput: string, output: string];

// Standard-tier rates. Fast-tier requests and cache writes cost more than this, and a sidecar
// records neither, so both read low.
export const PRICING_CATALOGUE: Readonly<Record<string, ModelPricing>> = Object.freeze({
  'gpt-6.3-astra': pricing('gpt-6.3-astra', ['8.00', '0.40', '40.00'], ['16.00', '0.80', '60.00']),
  'gpt-6.2-astra': pricing('gpt-6.2-astra', ['8.00', '0.40', '40.00'], ['16.00', '0.80', '60.00']),
  'gpt-6.2-sol': pricing('gpt-6.2-sol', ['2.00', '0.10', '10.00'], ['4.00', '0.20', '15.00']),
  'gpt-6.1-sol': pricing('gpt-6.1-sol', ['2.00', '0.10', '10.00'], ['4.00', '0.20', '15.00']),
  'gpt-6.1-terra': pricing('gpt-6.1-terra', ['1.00', '0.05', '5.00'], ['2.00', '0.10', '7.50']),
  'gpt-6-astra': pricing('gpt-6-astra', ['10.00', '1.00', '50.00'], ['20.00', '2.00', '75.00']),
  'gpt-6-sol': pricing('gpt-6-sol', ['2.00', '0.20', '10.00'], ['4.00', '0.40', '15.00']),
  'gpt-6-luna': pricing('gpt-6-luna', ['0.10', '0.01', '0.50'], ['0.20', '0.02', '0.75']),
  'gpt-5.6-luna': pricing('gpt-5.6-luna', ['0.20', '0.02', '1.20'], ['0.40', '0.04', '1.80']),
  'gpt-5.6-terra': pricing('gpt-5.6-terra', ['2.00', '0.20', '12.00'], ['4.00', '0.40', '18.00']),
  'gpt-5.6-sol': pricing('gpt-5.6-sol', ['5.00', '0.50', '30.00'], ['10.00', '1.00', '45.00']),
  'gpt-5.5': pricing('gpt-5.5', ['5.00', '0.50', '30.00'], ['10.00', '1.00', '45.00']),
  'gpt-5.3-codex': pricing('gpt-5.3-codex', ['1.75', '0.175', '14.00']),
  'gpt-5': pricing('gpt-5', ['1.25', '0.125', '10.00']),
  'gpt-5-2025-08-07': pricing('gpt-5-2025-08-07', ['1.25', '0.125', '10.00']),
  'gpt-5-mini': pricing('gpt-5-mini', ['0.25', '0.025', '2.00']),
  'gpt-5-nano': pricing('gpt-5-nano', ['0.05', '0.005', '0.40']),
});

function rateTable([input, cachedInput, output]: Rates): ModelPricing['usdPerMillionTokens'] {
  return Object.freeze({ input, cachedInput, output, reasoningOutput: output });
}

function pricing(model: string, standard: Rates, longContext?: Rates): ModelPricing {
  return Object.freeze({
    model,
    currency: 'USD',
    unit: 'one-million-tokens',
    effectiveDate: PRICING_CATALOGUE_VERSION,
    source: PRICING_SOURCE,
    usdPerMillionTokens: rateTable(standard),
    longContextUsdPerMillionTokens: longContext === undefined ? null : rateTable(longContext),
  });
}

function ratesFor(modelPricing: ModelPricing, usage: UsageTotals): ModelPricing['usdPerMillionTokens'] {
  const long = modelPricing.longContextUsdPerMillionTokens;
  return long && usage.inputTokens > LONG_CONTEXT_INPUT_TOKENS ? long : modelPricing.usdPerMillionTokens;
}

/** Current catalogue cost of each part in USD, for proportions only; null for an unknown model. */
export function priceByCategory(
  model: string,
  usage: UsageTotals,
): Readonly<{ input: number; cachedInput: number; output: number }> | null {
  const modelPricing = PRICING_CATALOGUE[model];
  if (!modelPricing) return null;
  const rates = ratesFor(modelPricing, usage);
  return Object.freeze({
    input: ((usage.inputTokens - usage.cachedInputTokens) * Number(rates.input ?? 0)) / 1e6,
    cachedInput: (usage.cachedInputTokens * Number(rates.cachedInput ?? 0)) / 1e6,
    output: (usage.outputTokens * Number(rates.output ?? 0)) / 1e6,
  });
}

function decimalRateToPicoUsdPerToken(rate: string): bigint {
  if (!/^\d+(?:\.\d{1,6})?$/.test(rate)) throw new Error(`invalid USD-per-million rate: ${rate}`);
  const [whole = '0', fraction = ''] = rate.split('.');
  return BigInt(whole) * 1_000_000n + BigInt(fraction.padEnd(6, '0'));
}

function picoUsdToDecimal(value: bigint): string {
  const whole = value / 1_000_000_000_000n;
  const fraction = (value % 1_000_000_000_000n).toString().padStart(12, '0').replace(/0+$/, '');
  return fraction.length === 0 ? `${whole}.000000` : `${whole}.${fraction.padEnd(6, '0')}`;
}

export function estimateUsageCost(
  model: string,
  usage: UsageTotals,
  catalogue: Readonly<Record<string, ModelPricing>> = PRICING_CATALOGUE,
): CostResult {
  if (usage.totalTokens === 0) {
    // Free at any rate, so a refused request for an unknown model leaves the day's cost whole.
    return Object.freeze({
      cost: Object.freeze({
        currency: 'USD',
        amountUsd: picoUsdToDecimal(0n),
        catalogueVersion: PRICING_CATALOGUE_VERSION,
      }),
      unavailableReason: null,
    });
  }
  const modelPricing = catalogue[model];
  if (!modelPricing) {
    return Object.freeze({ cost: null, unavailableReason: Object.freeze({ code: 'unknown-model', model }) });
  }

  const categories: ReadonlyArray<readonly [PriceCategory, number]> = [
    ['input', usage.inputTokens - usage.cachedInputTokens],
    ['cachedInput', usage.cachedInputTokens],
    ['output', usage.outputTokens - usage.reasoningOutputTokens],
    ['reasoningOutput', usage.reasoningOutputTokens],
  ];
  const rates = ratesFor(modelPricing, usage);
  let picoUsd = 0n;

  for (const [category, tokens] of categories) {
    if (tokens === 0) continue;
    const rate = rates[category];
    if (rate === undefined) {
      return Object.freeze({
        cost: null,
        unavailableReason: Object.freeze({ code: 'missing-category-price', model, category }),
      });
    }
    picoUsd += BigInt(tokens) * decimalRateToPicoUsdPerToken(rate);
  }

  return Object.freeze({
    cost: Object.freeze({
      currency: 'USD',
      amountUsd: picoUsdToDecimal(picoUsd),
      catalogueVersion: PRICING_CATALOGUE_VERSION,
    }),
    unavailableReason: null,
  });
}

export function addUsdAmounts(amounts: readonly string[]): string {
  let total = 0n;
  for (const amount of amounts) {
    if (!/^\d+(?:\.\d{1,12})?$/.test(amount)) throw new Error(`invalid USD amount: ${amount}`);
    const [whole = '0', fraction = ''] = amount.split('.');
    total += BigInt(whole) * 1_000_000_000_000n + BigInt(fraction.padEnd(12, '0'));
  }
  return picoUsdToDecimal(total);
}
