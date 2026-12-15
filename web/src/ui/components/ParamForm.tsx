/**
 * A settings form generated from a strategy's ParamSpec, so a new strategy needs no UI code
 * (docs/recommendation-engine.md). Money is entered in gold and stored in copper.
 */
import { NumberInput, Select, SimpleGrid, Switch } from '@mantine/core';
import type { ParamSpec, ParamValue } from '../../core/recommend/types';

const SUFFIX = { percent: '%', days: ' days', hours: ' h', copper: 'g' } as const;

export function ParamForm({
  spec,
  values,
  onChange,
}: {
  spec: ParamSpec;
  values: Readonly<Record<string, ParamValue>>;
  onChange(key: string, value: ParamValue): void;
}) {
  return (
    <SimpleGrid cols={3} spacing="md" verticalSpacing="sm">
      {Object.entries(spec).map(([key, def]) => {
        const value = values[key];
        if (def.kind === 'boolean') {
          return (
            <Switch
              key={key}
              label={def.label}
              description={def.help}
              checked={Boolean(value)}
              onChange={(e) => onChange(key, e.currentTarget.checked)}
            />
          );
        }
        if (def.kind === 'select') {
          return (
            <Select
              key={key}
              label={def.label}
              description={def.help}
              data={def.options.map((o) => ({ value: o.value, label: o.label }))}
              value={String(value)}
              allowDeselect={false}
              onChange={(v) => v !== null && onChange(key, v)}
            />
          );
        }
        const copper = def.unit === 'copper';
        const shown = typeof value === 'number' ? (copper ? value / 10000 : value) : undefined;
        return (
          <NumberInput
            key={key}
            label={def.label}
            description={def.help}
            value={shown}
            min={def.min !== undefined ? (copper ? def.min / 10000 : def.min) : undefined}
            max={def.max !== undefined ? (copper ? def.max / 10000 : def.max) : undefined}
            step={copper ? 0.1 : (def.step ?? 1)}
            decimalScale={copper ? 4 : 2}
            suffix={def.unit ? SUFFIX[def.unit] : undefined}
            onChange={(v) => {
              if (typeof v !== 'number') return;
              onChange(key, copper ? Math.round(v * 10000) : v);
            }}
          />
        );
      })}
    </SimpleGrid>
  );
}
