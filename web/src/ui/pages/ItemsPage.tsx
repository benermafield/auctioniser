import { useMemo, useState } from 'react';
import { nowSeconds, formatAge } from '../../core/format/time';
import type { DatasetCharacter } from '../../core/merge/merge';
import { STACK_LOCATIONS } from '../../core/model/types';
import { buildItemRows, type ItemRow } from '../../core/views/itemRows';
import { CharacterSelect } from '../components/CharacterSelect';
import { ItemName } from '../components/ItemName';
import { Money } from '../components/Money';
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
  const { sorted, toggle, indicator } = useSort<ItemRow, Col>(filtered, ACCESSORS, 'name');

  if (records === null) return <p>Loading…</p>;
  if (dataset.characters.length === 0) {
    return (
      <p>
        No data yet. <a href="#/">Upload a file</a> first.
      </p>
    );
  }

  const charByKey = new Map(dataset.characters.map((c) => [c.key, c]));
  const selected = activeCharacter && activeCharacter !== 'all' ? charByKey.get(activeCharacter) : undefined;
  const th = (col: Col, label: string, numeric = true) => (
    <th className={numeric ? 'num sortable' : 'sortable'} onClick={() => toggle(col)}>
      {label}
      {indicator(col)}
    </th>
  );

  return (
    <>
      <h1>Items</h1>
      <div className="toolbar">
        <CharacterSelect allowAll />
        <input
          type="search"
          placeholder="Search items"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
        />
        <span className="muted">{sorted.length} items</span>
      </div>

      {selected && <Freshness c={selected} />}

      <table>
        <thead>
          <tr>
            {th('name', 'Item', false)}
            {th('total', 'Total')}
            {th('bags', 'Bags')}
            {th('bank', 'Bank')}
            {th('mail', 'Mail')}
            {th('auctions', 'On AH')}
            {activeCharacter === 'all' && <th>Characters</th>}
            {th('vendor', 'Vendor (each)')}
            {th('price', 'AH price (each)')}
            {th('priceAge', 'Price age')}
            {th('priceTotal', 'AH value (all)')}
            <th>Notes</th>
          </tr>
        </thead>
        <tbody>
          {sorted.map((r) => (
            <tr key={r.itemKey}>
              <td>
                <ItemName itemKey={r.itemKey} info={r.info} />
              </td>
              <td className="num">{r.total}</td>
              <td className="num">{r.byLocation.bags || ''}</td>
              <td className="num">{r.byLocation.bank || ''}</td>
              <td className="num">{r.byLocation.mail || ''}</td>
              <td className="num">{r.byLocation.auctions || ''}</td>
              {activeCharacter === 'all' && (
                <td>
                  {Object.entries(r.byCharacter)
                    .map(([k, n]) => `${charByKey.get(k)?.name ?? k} ${n}`)
                    .join(', ')}
                </td>
              )}
              <td className="num">
                <Money copper={r.info?.vendorPrice} />
              </td>
              <td className="num">
                <Money copper={r.market?.minBuyout} />
              </td>
              <td className="num">{formatDays(r.priceAgeDays)}</td>
              <td className="num">
                <Money copper={ACCESSORS.priceTotal(r)} />
              </td>
              <td className="muted">
                {[
                  r.bound && 'soulbound',
                  r.multipleMarkets && 'several realms: no single price',
                  r.market?.exact === false && 'price is for another variant of this item',
                ]
                  .filter(Boolean)
                  .join('; ')}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </>
  );
}

function formatDays(days: number | undefined) {
  if (days === undefined) return <span className="muted">–</span>;
  if (days === 0) return 'today';
  return days === 1 ? '1 day' : `${days} days`;
}

function Freshness({ c }: { c: DatasetCharacter }) {
  const now = nowSeconds();
  const parts = STACK_LOCATIONS.map((loc) => {
    const d = c.locations[loc];
    return `${loc}: ${d ? formatAge(d.updatedAt, now) : 'never recorded'}`;
  });
  parts.push(`auctions: ${c.auctions ? formatAge(c.auctions.updatedAt, now) : 'never recorded'}`);
  return <p className="muted">Data age — {parts.join(' · ')}</p>;
}
