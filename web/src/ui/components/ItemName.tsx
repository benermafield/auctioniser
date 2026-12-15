import type { ItemInfo } from '../../core/model/types';

export function ItemName({ itemKey, info }: { itemKey: string; info: ItemInfo | undefined }) {
  return (
    <span className={`q${info?.quality ?? 1}`} title={`itemKey ${itemKey}`}>
      {info?.name ?? `Unknown item ${itemKey}`}
    </span>
  );
}
