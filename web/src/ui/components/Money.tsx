import { Text } from '@mantine/core';
import type { Copper } from '../../core/model/types';

/** Copper as coloured g/s/c, like the game. */
export function Money({ copper }: { copper: Copper | undefined }) {
  if (copper === undefined)
    return (
      <Text span c="dimmed">
        –
      </Text>
    );
  const sign = copper < 0 ? '-' : '';
  let c = Math.round(Math.abs(copper));
  const g = Math.floor(c / 10000);
  c -= g * 10000;
  const s = Math.floor(c / 100);
  c -= s * 100;
  const parts: [number, 'g' | 's' | 'c', string][] = [];
  if (g) parts.push([g, 'g', g.toLocaleString('en-GB')]);
  if (s) parts.push([s, 's', String(s)]);
  if (c || parts.length === 0) parts.push([c, 'c', String(c)]);
  return (
    <span className="money">
      {sign}
      {parts.map(([, unit, text], i) => (
        <span key={unit}>
          {i > 0 && ' '}
          {text}
          <span className={unit}>{unit}</span>
        </span>
      ))}
    </span>
  );
}
