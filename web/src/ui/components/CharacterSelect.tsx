import { useAppData } from '../state/AppData';

export function CharacterSelect({ allowAll }: { allowAll: boolean }) {
  const { view, activeCharacter, setActiveCharacter } = useAppData();
  const chars = view.dataset.characters;
  if (chars.length === 0) return null;
  const value = activeCharacter === 'all' && !allowAll ? chars[0]!.key : (activeCharacter ?? chars[0]!.key);
  return (
    <label>
      Character{' '}
      <select value={value} onChange={(e) => setActiveCharacter(e.target.value)}>
        {allowAll && <option value="all">All characters</option>}
        {chars.map((c) => (
          <option key={c.key} value={c.key}>
            {c.name} – {c.realm}
            {c.level !== undefined ? ` (${c.level})` : ''}
          </option>
        ))}
      </select>
    </label>
  );
}
