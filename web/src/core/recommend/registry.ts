/** Every strategy the site offers. To add one: create its folder under strategies/, then add it here. */
import { flipping } from './strategies/flipping';
import { vendorFlip } from './strategies/vendor-flip';
import type { RecommendationStrategy, StrategyInput, StrategyResult } from './types';
import { sanitiseParams } from './params';

export const strategies: readonly RecommendationStrategy[] = [
  flipping as unknown as RecommendationStrategy,
  vendorFlip as unknown as RecommendationStrategy,
];

export function strategyById(id: string | undefined): RecommendationStrategy {
  return strategies.find((s) => s.id === id) ?? strategies[0]!;
}

/** Run a strategy with saved (possibly stale or partial) params. */
export function runStrategy(
  strategy: RecommendationStrategy,
  input: StrategyInput,
  rawParams: Readonly<Record<string, unknown>> | undefined,
): StrategyResult {
  return strategy.recommend(input, sanitiseParams(strategy.params, rawParams));
}
