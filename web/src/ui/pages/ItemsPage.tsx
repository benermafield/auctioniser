import { Anchor, Badge, Group, Stack, Table, Text, TextInput, Title, Tooltip } from '@mantine/core';
import { IconSearch } from '@tabler/icons-react';
import { useMemo, useState } from 'react';
import { formatAge, nowSeconds } from '../../core/format/time';
import type { DatasetCharacter } from '../../core/merge/merge';
import { STACK_LOCATIONS } from '../../core/model/types';
import { buildItemRows, type ItemRow } from '../../core/views/itemRows';
import { ItemName } from '../components/ItemName';
import { Money } from '../components/Money';
import { SortableTh } from '../components/SortableTh';
import { useSort } from '../components/useSort';
import { useAppData } from '../state/AppData';

const ACCESSORS = {
  name: (r: ItemRow) => r.info?.name ?? r.itemKey,
  total: (r: ItemRow) => r.total,
  bags: (r: ItemRow) => r.byLocation.bags,
  bank: (r: ItemRow) => r.byLocation.bank,
  mail: (r: ItemRow) => r.byLocation.mail,
  auctions: (r: ItemRow) => r.byLocation.auctions,
  vendor: (r: ItemRow) => r.info?.vendorPrice,
  price: (r: ItemRow) => r.market?.minBuyout,
  priceAge: (r: ItemRow) => r.priceAgeDays,
  priceTotal: (r: ItemRow) => (r.market?.minBuyout !== undefined ? r.market.minBuyout * r.total : undefined),
};
type Col = keyof typeof ACCESSORS;

export function ItemsPage() {
  const { view, activeCharacter, records } = useAppData();
  const [search, setSearch] = useState('');
  const dataset = view.dataset;

  const rows = useMemo(
    () => (activeCharacter ? buildItemRows(dataset, activeCharacter, nowSeconds()) : []),
    [dataset, activeCharacter],
  );
  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    return q ? rows.filter((r) => (r.info?.name ?? r.itemKey).toLowerCase().includes(q)) : rows;
  }, [rows, search]);
  const { sorted, toggle, sortKey, sortDir } = useSort<ItemRow, Col>(filtered, ACCESSORS, 'name');

  if (records === null) return <Text>Loading…</Text>;
  if (dataset.characters.length === 0) {
    return (
      <Text>
        No data yet. <Anchor href="#/">Upload a file</Anchor> first.
      </Text>
    );
  }

  const charByKey = new Map(dataset.characters.map((c) => [c.key, c]));
  const selected = activeCharacter && activeCharacter !== 'all' ? charByKey.get(activeCharacter) : undefined;
  const totalValue = sorted.reduce((sum, r) => sum + (ACCESSORS.priceTotal(r) ?? 0), 0);
  const th = (col: Col, label: string, numeric = true) => (
    <SortableTh active={sortKey === col} dir={sortDir} numeric={numeric} onClick={() => toggle(col)}>
      {label}
    </SortableTh>
  );

  return (
    <Stack gap="md">
      <Group justify="space-between" align="flex-end">
        <div>
          <Title order={2}>Items</Title>
          <Text c="dimmed" size="sm">
            {selected ? `${selected.name} – ${selected.realm}` : 'All characters'} · {sorted.length} items ·
            AH value <Money copper={totalValue} />
          </Text>
        </div>
        <TextInput
          placeholder="Search items"
          leftSection={<IconSearch size={16} />}
          value={search}
          onChange={(e) => setSearch(e.currentTarget.value)}
          w={260}
        />
      </Group>

      {selected && <Freshness c={selected} />}

      <Table stickyHeader stickyHeaderOffset={56}>
        <Table.Thead>
          <Table.Tr>
            {th('name', 'Item', false)}
            {th('total', 'Total')}
            {th('bags', 'Bags')}
            {th('bank', 'Bank')}
            {th('mail', 'Mail')}
            {th('auctions', 'On AH')}
            {activeCharacter === 'all' && <Table.Th>Characters</Table.Th>}
            {th('vendor', 'Vendor (each)')}
            {th('price', 'AH price (each)')}
            {th('priceAge', 'Price age')}
            {th('priceTotal', 'AH value (all)')}
            <Table.Th>Notes</Table.Th>
          </Table.Tr>
        </Table.Thead>
        <Table.Tbody>
          {sorted.map((r) => (
            <Table.Tr key={r.itemKey}>
              <Table.Td>
                <ItemName itemKey={r.itemKey} info={r.info} />
              </Table.Td>
              <Table.Td className="num">{r.total}</Table.Td>
              <Table.Td className="num">{r.byLocation.bags || ''}</Table.Td>
              <Table.Td className="num">{r.byLocation.bank || ''}</Table.Td>
              <Table.Td className="num">{r.byLocation.mail || ''}</Table.Td>
              <Table.Td className="num">{r.byLocation.auctions || ''}</Table.Td>
              {activeCharacter === 'all' && (
                <Table.Td>
                  {Object.entries(r.byCharacter)
                    .map(([k, n]) => `${charByKey.get(k)?.name ?? k} ${n}`)
                    .join(', ')}
                </Table.Td>
              )}
              <Table.Td className="num">
                <Money copper={r.info?.vendorPrice} />
              </Table.Td>
              <Table.Td className="num">
                <Money copper={r.market?.minBuyout} />
              </Table.Td>
              <Table.Td className="num">
                <PriceAge days={r.priceAgeDays} />
              </Table.Td>
              <Table.Td className="num">
                <Money copper={ACCESSORS.priceTotal(r)} />
              </Table.Td>
              <Table.Td>
                <Group gap={4}>
                  {r.bound && (
                    <Badge size="sm" variant="light" color="gray">
                      Soulbound
                    </Badge>
                  )}
                  {r.multipleMarkets && (
                    <Tooltip label="Held on several realms/factions, so there's no single AH price">
                      <Badge size="sm" variant="light" color="blue">
                        Several realms
                      </Badge>
                    </Tooltip>
                  )}
                  {r.market?.exact === false && (
                    <Tooltip label="Auctionator only had a price for another variant of this item">
                      <Badge size="sm" variant="light" color="orange">
                        Approx. price
                      </Badge>
                    </Tooltip>
                  )}
                </Group>
              </Table.Td>
            </Table.Tr>
          ))}
        </Table.Tbody>
      </Table>
    </Stack>
  );
}

function PriceAge({ days }: { days: number | undefined }) {
  if (days === undefined)
    return (
      <Text span c="dimmed">
        –
      </Text>
    );
  const label = days === 0 ? 'today' : days === 1 ? '1 day' : `${days} days`;
  return (
    <Text span c={days <= 1 ? undefined : days <= 7 ? 'yellow.5' : 'red.5'}>
      {label}
    </Text>
  );
}

function Freshness({ c }: { c: DatasetCharacter }) {
  const now = nowSeconds();
  const entries: [string, number | undefined][] = STACK_LOCATIONS.map((loc) => [
    loc,
    c.locations[loc]?.updatedAt,
  ]);
  entries.push(['auctions', c.auctions?.updatedAt]);
  return (
    <Group gap="xs">
      <Text size="sm" c="dimmed">
        Data age:
      </Text>
      {entries.map(([loc, t]) => (
        <Badge key={loc} variant="default" size="md" tt="none" fw={400}>
          {loc}: {t ? formatAge(t, now) : 'never recorded'}
        </Badge>
      ))}
    </Group>
  );
}
