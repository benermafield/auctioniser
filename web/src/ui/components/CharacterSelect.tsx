import { Select } from '@mantine/core';
import { IconUser } from '@tabler/icons-react';
import { useAppData } from '../state/AppData';

/** Picks the active character. Shown in the header once there's data. */
export function CharacterSelect({ allowAll }: { allowAll: boolean }) {
  const { view, activeCharacter, setActiveCharacter } = useAppData();
  const chars = view.dataset.characters;
  if (chars.length === 0) return null;
  const value = activeCharacter === 'all' && !allowAll ? chars[0]!.key : (activeCharacter ?? chars[0]!.key);
  const data = [
    ...(allowAll ? [{ value: 'all', label: 'All characters' }] : []),
    ...chars.map((c) => ({
      value: c.key,
      label: `${c.name} – ${c.realm}${c.level !== undefined ? ` (${c.level})` : ''}`,
    })),
  ];
  return (
    <Select
      aria-label="Character"
      leftSection={<IconUser size={16} />}
      data={data}
      value={value}
      onChange={(v) => v && setActiveCharacter(v)}
      allowDeselect={false}
      w={280}
      size="sm"
    />
  );
}
