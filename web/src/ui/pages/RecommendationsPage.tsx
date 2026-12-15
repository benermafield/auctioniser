import {
  Accordion,
  ActionIcon,
  Alert,
  Anchor,
  Badge,
  Button,
  Code,
  CopyButton,
  Group,
  List,
  Paper,
  Progress,
  SegmentedControl,
  Select,
  SimpleGrid,
  Stack,
  Switch,
  Table,
  Text,
  ThemeIcon,
  Title,
  Tooltip,
} from '@mantine/core';
import {
  IconAlertTriangle,
  IconCheck,
  IconChevronDown,
  IconChevronRight,
  IconCopy,
  IconInfoCircle,
  IconSettings,
} from '@tabler/icons-react';
import { Fragment, useMemo, useState, type ReactNode } from 'react';
import { formatAge, nowSeconds } from '../../core/format/time';
import type { ItemInfo } from '../../core/model/types';
import { auctionHousesFor, buildStrategyInput } from '../../core/recommend/input';
import { sanitiseParams } from '../../core/recommend/params';
import { strategies, strategyById } from '../../core/recommend/registry';
import { encodeSettings } from '../../core/recommend/settingsString';
import type { Detail, ParamValue, Reason, Recommendation, StrategyResult } from '../../core/recommend/types';
import { ItemName } from '../components/ItemName';
import { Money } from '../components/Money';
import { ParamForm } from '../components/ParamForm';
import { SortableTh } from '../components/SortableTh';
import { useSort } from '../components/useSort';
import { useAppData } from '../state/AppData';

const ACCESSORS = {
  rank: (r: Row) => r.rank,
  name: (r: Row) => r.info?.name ?? r.rec.itemKey,
  quantity: (r: Row) => r.rec.buy?.quantity,
  maxPrice: (r: Row) => r.rec.buy?.maxUnitPrice,
  cost: (r: Row) => r.rec.buy?.cost,
  sellAt: (r: Row) => r.rec.sell?.unitPrice,
  profit: (r: Row) => r.rec.expected?.profit,
  returnRate: (r: Row) =>
    r.rec.expected && r.rec.expected.cost > 0 ? r.rec.expected.profit / r.rec.expected.cost : undefined,
  confidence: (r: Row) => r.rec.confidence,
};
type Col = keyof typeof ACCESSORS;

interface Row {
  rank: number;
  rec: Recommendation;
  info: ItemInfo | undefined;
}

export function RecommendationsPage() {
  const { view, activeCharacter, records, prefs, updatePrefs } = useAppData();
  const dataset = view.dataset;
  const characterKey =
    activeCharacter && activeCharacter !== 'all' ? activeCharacter : (dataset.characters[0]?.key ?? null);
  const character = dataset.characters.find((c) => c.key === characterKey);

  const strategy = strategyById(prefs.strategyId);
  const saved = prefs.strategyParams?.[strategy.id];
  const params = useMemo(() => sanitiseParams(strategy.params, saved), [strategy, saved]);
  const setParam = (key: string, value: ParamValue) =>
    updatePrefs({
      strategyParams: { ...prefs.strategyParams, [strategy.id]: { ...saved, [key]: value } },
    });
  const resetParams = () => {
    const rest = { ...prefs.strategyParams };
    delete rest[strategy.id];
    updatePrefs({ strategyParams: rest });
  };

  const houses = useMemo(
    () => (characterKey ? auctionHousesFor(dataset, characterKey) : []),
    [dataset, characterKey],
  );
  const house = prefs.auctionHouse && houses.includes(prefs.auctionHouse) ? prefs.auctionHouse : houses[0];

  // Re-run whenever the data, character, strategy or settings change.
  const [now] = useState(nowSeconds);
  const result: StrategyResult | undefined = useMemo(() => {
    if (!characterKey) return undefined;
    const input = buildStrategyInput(dataset, characterKey, now, house);
    return input ? strategy.recommend(input, params) : undefined;
  }, [dataset, characterKey, now, house, strategy, params]);

  const [showOverBudget, setShowOverBudget] = useState(false);
  const rows: Row[] = useMemo(
    () =>
      (result?.recommendations ?? [])
        .map((rec, i) => ({ rank: i + 1, rec, info: dataset.items[rec.itemKey] }))
        .filter((r) => showOverBudget || r.rec.withinBudget !== false),
    [result, dataset.items, showOverBudget],
  );
  const { sorted, toggle, sortKey, sortDir } = useSort<Row, Col>(rows, ACCESSORS, 'rank');
  const [expanded, setExpanded] = useState<Set<string>>(new Set());
  const toggleRow = (k: string) =>
    setExpanded((s) => {
      const n = new Set(s);
      if (n.has(k)) n.delete(k);
      else n.add(k);
      return n;
    });

  if (records === null) return <Text>Loading…</Text>;
  if (!character) {
    return (
      <Text>
        No data yet. <Anchor href="#/">Upload a file</Anchor> first.
      </Text>
    );
  }

  const listingsAt = house ? dataset.markets[`auctionator:${house}`]?.listings?.scannedAt : undefined;
  const needsScan = strategy.requires?.includes('market.listings') && listingsAt === undefined;
  const all = result?.recommendations ?? [];
  const inPlan = all.filter((r) => r.withinBudget !== false);
  const overBudget = all.length - inPlan.length;
  const totalProfit = inPlan.reduce((n, r) => n + (r.expected?.profit ?? 0), 0);
  const th = (col: Col, label: string, numeric = true) => (
    <SortableTh active={sortKey === col} dir={sortDir} numeric={numeric} onClick={() => toggle(col)}>
      {label}
    </SortableTh>
  );

  return (
    <Stack gap="md">
      <Group justify="space-between" align="flex-end">
        <div>
          <Title order={2}>Recommendations</Title>
          <Text c="dimmed" size="sm">
            For {character.name} ({house ?? 'no auction house data'}). Pick a strategy and adjust its
            settings.
          </Text>
        </div>
        {houses.length > 1 && (
          <Select
            label="Auction house"
            w={260}
            data={houses.map((h) => ({ value: h, label: h.endsWith('-Neutral') ? `${h} (15% cut)` : h }))}
            value={house}
            allowDeselect={false}
            onChange={(v) => v && updatePrefs({ auctionHouse: v })}
          />
        )}
      </Group>

      <Paper withBorder p="md">
        <Stack gap="xs">
          <SegmentedControl
            w="fit-content"
            value={strategy.id}
            onChange={(id) => updatePrefs({ strategyId: id })}
            data={strategies.map((s) => ({ value: s.id, label: s.name }))}
          />
          <Text size="sm" c="dimmed">
            {strategy.description}
          </Text>
          <Accordion variant="contained" chevronPosition="left">
            <Accordion.Item value="settings">
              <Accordion.Control icon={<IconSettings size={16} />}>
                Settings{saved && Object.keys(saved).length > 0 ? ' (changed)' : ''}
              </Accordion.Control>
              <Accordion.Panel>
                <Stack>
                  <ParamForm spec={strategy.params} values={params} onChange={setParam} />
                  <Group>
                    <Button variant="default" size="xs" onClick={resetParams}>
                      Reset to defaults
                    </Button>
                  </Group>
                  <AddonSettings text={encodeSettings(strategy, params)} />
                </Stack>
              </Accordion.Panel>
            </Accordion.Item>
          </Accordion>
        </Stack>
      </Paper>

      {needsScan ? (
        <Alert color="blue" icon={<IconInfoCircle />} title="This strategy needs an Auctionator Full Scan">
          <List size="sm" type="ordered">
            <List.Item>Update the Auctioniser addon to version 0.4.2 or later.</List.Item>
            <List.Item>
              Type <code>/aucz replicate</code> once. Auctionator's Full Scan button otherwise runs a summary
              scan, which only has each item's lowest price.
            </List.Item>
            <List.Item>
              At the auction house, run an Auctionator <b>Full Scan</b>. Auctioniser says "recorded a full
              scan" in chat when it's done.
            </List.Item>
            <List.Item>
              Type <code>/reload</code>, then <Anchor href="#/">upload</Anchor> the file again.
            </List.Item>
          </List>
          <Text size="sm" mt="xs">
            Or try the sample data on the <Anchor href="#/">Import</Anchor> page.
          </Text>
        </Alert>
      ) : (
        <>
          <SimpleGrid cols={5}>
            <Stat label="Gold" value={<Money copper={result?.budget?.gold} />} />
            <Stat label="Budget after reserve" value={<Money copper={result?.budget?.spendable} />} />
            <Stat
              label="Planned (cost + headroom)"
              value={<Money copper={result?.budget?.planned} />}
              extra={
                result?.budget?.spendable ? (
                  <Progress
                    mt={6}
                    size="sm"
                    value={Math.min(100, (100 * result.budget.planned) / result.budget.spendable)}
                  />
                ) : undefined
              }
            />
            <Stat label={`Expected profit (${inPlan.length})`} value={<Money copper={totalProfit} />} />
            <Stat label="Full scan" value={listingsAt ? formatAge(listingsAt, now) : '–'} />
          </SimpleGrid>

          {result?.notes.map((n) => (
            <Note key={n.code} reason={n} />
          ))}

          {all.length > 0 && (
            <>
              <Group justify="space-between">
                <Text size="sm" c="dimmed">
                  Click a row for the reasoning and the listings to buy. Prices are per unit.
                </Text>
                {overBudget > 0 && (
                  <Switch
                    label={`Show ${overBudget} outside the budget`}
                    checked={showOverBudget}
                    onChange={(e) => setShowOverBudget(e.currentTarget.checked)}
                  />
                )}
              </Group>
              <Table stickyHeader stickyHeaderOffset={56}>
                <Table.Thead>
                  <Table.Tr>
                    <Table.Th w={30} />
                    {th('rank', '#')}
                    {th('name', 'Item', false)}
                    {th('quantity', 'Buy')}
                    {th('maxPrice', 'Pay at most')}
                    {th('cost', 'Cost')}
                    {th('sellAt', 'Sell at')}
                    {th('profit', 'Profit')}
                    {th('returnRate', 'Return')}
                    {th('confidence', 'Confidence')}
                    <Table.Th>Notes</Table.Th>
                  </Table.Tr>
                </Table.Thead>
                <Table.Tbody>
                  {sorted.map((row) => (
                    <Fragment key={row.rec.itemKey}>
                      <RecRow
                        row={row}
                        open={expanded.has(row.rec.itemKey)}
                        onToggle={() => toggleRow(row.rec.itemKey)}
                      />
                      {expanded.has(row.rec.itemKey) && (
                        <Table.Tr>
                          <Table.Td colSpan={11}>
                            <RecDetails rec={row.rec} />
                          </Table.Td>
                        </Table.Tr>
                      )}
                    </Fragment>
                  ))}
                </Table.Tbody>
              </Table>
            </>
          )}
        </>
      )}
    </Stack>
  );
}

function Stat({ label, value, extra }: { label: string; value: ReactNode; extra?: ReactNode }) {
  return (
    <Paper withBorder p="sm">
      <Text size="xs" c="dimmed" tt="uppercase" fw={600}>
        {label}
      </Text>
      <Text fw={600} size="lg" component="div">
        {value}
      </Text>
      {extra}
    </Paper>
  );
}

function Note({ reason }: { reason: Reason }) {
  const warn = reason.severity === 'warning';
  return (
    <Alert
      color={warn ? 'yellow' : 'gray'}
      variant="light"
      icon={warn ? <IconAlertTriangle /> : <IconInfoCircle />}
      py="xs"
    >
      {reason.message}
    </Alert>
  );
}

function RecRow({ row, open, onToggle }: { row: Row; open: boolean; onToggle(): void }) {
  const { rec, info } = row;
  const warnings = rec.reasons.filter((r) => r.severity === 'warning');
  const ret = ACCESSORS.returnRate(row);
  const out = rec.withinBudget === false;
  return (
    <Table.Tr onClick={onToggle} style={{ cursor: 'pointer', opacity: out ? 0.55 : 1 }}>
      <Table.Td>
        <ActionIcon
          variant="subtle"
          color="gray"
          size="sm"
          aria-label={open ? 'Hide details' : 'Show details'}
        >
          {open ? <IconChevronDown size={16} /> : <IconChevronRight size={16} />}
        </ActionIcon>
      </Table.Td>
      <Table.Td className="num">{row.rank}</Table.Td>
      <Table.Td>
        <ItemName itemKey={rec.itemKey} info={info} />
      </Table.Td>
      <Table.Td className="num">{rec.buy?.quantity ?? '–'}</Table.Td>
      <Table.Td className="num">
        <Money copper={rec.buy?.maxUnitPrice} />
      </Table.Td>
      <Table.Td className="num">
        <Money copper={rec.buy?.cost} />
      </Table.Td>
      <Table.Td className="num">
        {rec.sell?.to === 'vendor' ? (
          <Tooltip label="Sell to a vendor">
            <span>
              <Money copper={rec.sell.unitPrice} /> (vendor)
            </span>
          </Tooltip>
        ) : (
          <Money copper={rec.sell?.unitPrice} />
        )}
      </Table.Td>
      <Table.Td className="num">
        <Money copper={rec.expected?.profit} />
      </Table.Td>
      <Table.Td className="num">{ret !== undefined ? `${Math.round(ret * 100)}%` : '–'}</Table.Td>
      <Table.Td>
        <Tooltip
          label={`${Math.round(rec.confidence * 100)}%: data freshness, history, price swings, demand`}
        >
          <Progress
            value={rec.confidence * 100}
            color={rec.confidence >= 0.6 ? 'teal' : rec.confidence >= 0.3 ? 'yellow' : 'red'}
            w={70}
          />
        </Tooltip>
      </Table.Td>
      <Table.Td>
        <Group gap={4}>
          {out && (
            <Badge size="sm" color="gray" variant="light">
              Over budget
            </Badge>
          )}
          {warnings
            .filter((w) => w.code !== 'over-budget')
            .map((w) => (
              <Tooltip key={w.code} label={w.message} multiline w={300}>
                <Badge size="sm" color="yellow" variant="light">
                  {WARNING_LABELS[w.code] ?? w.code}
                </Badge>
              </Tooltip>
            ))}
        </Group>
      </Table.Td>
    </Table.Tr>
  );
}

const WARNING_LABELS: Record<string, string> = {
  'little-history': 'Little history',
  'unknown-demand': 'Demand unknown',
  volatile: 'Volatile',
  crowded: 'Crowded',
  'no-vendor-price': 'No vendor price',
  'stale-scan': 'Old scan',
};

function formatDetail(d: Detail) {
  switch (d.format) {
    case 'copper':
      return <Money copper={d.value} />;
    case 'percent':
      return `${Math.round(d.value)}%`;
    case 'days':
      return `${d.value < 10 ? d.value.toFixed(1) : Math.round(d.value)} days`;
    default:
      return Number.isInteger(d.value) ? d.value.toLocaleString('en-GB') : d.value.toFixed(1);
  }
}

function RecDetails({ rec }: { rec: Recommendation }) {
  return (
    <Group align="flex-start" gap="xl" wrap="nowrap" py="xs">
      <Stack gap={6} style={{ flex: 2 }}>
        {rec.reasons.map((r) => (
          <Group key={r.code} gap={8} wrap="nowrap" align="flex-start">
            <ThemeIcon size="sm" variant="light" color={r.severity === 'warning' ? 'yellow' : 'gray'}>
              {r.severity === 'warning' ? <IconAlertTriangle size={14} /> : <IconInfoCircle size={14} />}
            </ThemeIcon>
            <Text size="sm">{r.message}</Text>
          </Group>
        ))}
      </Stack>
      {rec.details && (
        <SimpleGrid cols={2} spacing={4} verticalSpacing={2} style={{ flex: 2 }}>
          {rec.details.map((d) => (
            <Fragment key={d.label}>
              <Text size="sm" c="dimmed">
                {d.label}
              </Text>
              <Text size="sm">{formatDetail(d)}</Text>
            </Fragment>
          ))}
        </SimpleGrid>
      )}
      {rec.buy && (
        <Stack gap={4} style={{ flex: 1 }}>
          <Text size="sm" fw={600}>
            Listings to buy
          </Text>
          <Table withRowBorders={false} striped={false} verticalSpacing={2}>
            <Table.Tbody>
              {rec.buy.levels.map((l) => (
                <Table.Tr key={l.unitPrice}>
                  <Table.Td className="num">{l.quantity} ×</Table.Td>
                  <Table.Td className="num">
                    <Money copper={l.unitPrice} />
                  </Table.Td>
                  <Table.Td>
                    <Text size="xs" c="dimmed">
                      {l.auctions} auction{l.auctions === 1 ? '' : 's'}
                    </Text>
                  </Table.Td>
                </Table.Tr>
              ))}
            </Table.Tbody>
          </Table>
        </Stack>
      )}
    </Group>
  );
}

/** The settings string for the in-game panel (ADR-0010), with a copy button. */
function AddonSettings({ text }: { text: string }) {
  return (
    <Paper withBorder p="sm" bg="dark.7">
      <Stack gap={6}>
        <Group gap="sm">
          <CopyButton value={text}>
            {({ copied, copy }) => (
              <Button
                size="xs"
                color={copied ? 'teal' : undefined}
                leftSection={copied ? <IconCheck size={14} /> : <IconCopy size={14} />}
                onClick={copy}
              >
                {copied ? 'Copied' : 'Copy to addon'}
              </Button>
            )}
          </CopyButton>
          <Code style={{ userSelect: 'all', wordBreak: 'break-all' }}>{text}</Code>
        </Group>
        <Text size="xs" c="dimmed">
          To use these settings in game: type <Code>/aucz</Code>, click <b>Settings</b>, paste (Ctrl+V) and
          click <b>Apply</b>. Needs addon 0.4.0 or later.
        </Text>
      </Stack>
    </Paper>
  );
}
