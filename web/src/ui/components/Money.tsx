import { formatMoney } from '../../core/format/money';

export function Money({ copper }: { copper: number | undefined }) {
  if (copper === undefined) return <span className="muted">–</span>;
  return <span className="money">{formatMoney(copper)}</span>;
}
