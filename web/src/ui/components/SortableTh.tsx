import { Table } from '@mantine/core';
import { IconChevronDown, IconChevronUp, IconSelector } from '@tabler/icons-react';
import type { ReactNode } from 'react';
import type { SortDir } from './useSort';

export function SortableTh({
  children,
  active,
  dir,
  numeric,
  onClick,
}: {
  children: ReactNode;
  active: boolean;
  dir: SortDir;
  numeric?: boolean;
  onClick: () => void;
}) {
  const Icon = !active ? IconSelector : dir === 'asc' ? IconChevronUp : IconChevronDown;
  return (
    <Table.Th className={numeric ? 'num sortable' : 'sortable'} onClick={onClick}>
      {children} <Icon size={12} style={{ verticalAlign: 'middle', opacity: active ? 1 : 0.4 }} />
    </Table.Th>
  );
}
