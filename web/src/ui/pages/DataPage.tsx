import { useEffect, useRef, useState } from 'react';
import { formatAge, formatBytes, formatDateTime, nowSeconds } from '../../core/format/time';
import type { RecordStatus } from '../../core/merge/libraryView';
import type { ImportRecord } from '../../core/persistence/types';
import { downloadText } from '../download';
import { useAppData, type FileResult } from '../state/AppData';

function StatusLabel({ s }: { s: RecordStatus | undefined }) {
  if (!s) return null;
  if (s.kind === 'in-use') return <span className="ok">In use</span>;
  if (s.kind === 'superseded') return <span className="muted">Superseded</span>;
  return <span className="error">Error</span>;
}

export function DataPage() {
  const { records, view, deleteRecord, deleteRecords, clearAll, exportBackup, importBackup, storageError } =
    useAppData();
  const [message, setMessage] = useState<FileResult | null>(null);
  const [usage, setUsage] = useState<string | null>(null);
  const backupInput = useRef<HTMLInputElement>(null);

  useEffect(() => {
    navigator.storage
      ?.estimate?.()
      .then((e) => setUsage(e.usage !== undefined ? formatBytes(e.usage) : null))
      .catch(() => setUsage(null));
  }, [records]);

  if (records === null) return <p>Loading…</p>;

  const superseded = records.filter((r) => view.status[r.id]?.kind === 'superseded').map((r) => r.id);
  const now = nowSeconds();

  return (
    <>
      <h1>Local data</h1>
      <p>
        Files you upload are stored in this browser only. Characters from all files are combined: for each
        character and each place (bags, bank, mail, auctions) the newest data wins. A file is{' '}
        <b>superseded</b> when everything in it is older than another file. It's safe to delete.
      </p>
      {storageError && <p className="error">{storageError}</p>}

      <div className="toolbar">
        <button
          type="button"
          disabled={records.length === 0}
          onClick={() =>
            downloadText(
              `auctioniser-backup-${new Date().toISOString().slice(0, 10)}.json`,
              JSON.stringify(exportBackup(), null, 1),
              'application/json',
            )
          }
        >
          Export everything (backup)
        </button>
        <button type="button" onClick={() => backupInput.current?.click()}>
          Import backup…
        </button>
        <input
          ref={backupInput}
          type="file"
          accept=".json,application/json"
          hidden
          onChange={async (e) => {
            const f = e.target.files?.[0];
            e.target.value = '';
            if (f) setMessage(await importBackup(await f.text()));
          }}
        />
        <button
          type="button"
          disabled={superseded.length === 0}
          onClick={() => {
            if (confirm(`Delete ${superseded.length} superseded file(s)?`)) void deleteRecords(superseded);
          }}
        >
          Delete superseded files ({superseded.length})
        </button>
        <button
          type="button"
          className="danger"
          disabled={records.length === 0}
          onClick={() => {
            if (!confirm('Delete ALL stored files? This cannot be undone (export a backup first if unsure).'))
              return;
            const keepPrefs = confirm(
              'Keep your settings? OK = keep settings, Cancel = delete settings too.',
            );
            void clearAll({ keepPrefs });
          }}
        >
          Clear all data
        </button>
        {usage && <span className="muted">Storage used by this site: {usage}</span>}
      </div>

      {message && <p className={message.ok ? 'ok' : 'error'}>{message.message}</p>}

      {records.length === 0 ? (
        <p>
          No files stored. <a href="#/">Upload one</a>.
        </p>
      ) : (
        <table>
          <thead>
            <tr>
              <th>File</th>
              <th>Status</th>
              <th>Uploaded</th>
              <th>Exported from game</th>
              <th>Characters</th>
              <th className="num">Size</th>
              <th>Format</th>
              <th></th>
            </tr>
          </thead>
          <tbody>
            {records.map((r) => (
              <RecordRow
                key={r.id}
                r={r}
                status={view.status[r.id]}
                issues={view.issues[r.id]?.length ?? 0}
                now={now}
                onDelete={() => {
                  if (confirm(`Delete ${r.fileName}?`)) void deleteRecord(r.id);
                }}
              />
            ))}
          </tbody>
        </table>
      )}
    </>
  );
}

function RecordRow({
  r,
  status,
  issues,
  now,
  onDelete,
}: {
  r: ImportRecord;
  status: RecordStatus | undefined;
  issues: number;
  now: number;
  onDelete: () => void;
}) {
  const s = r.summary;
  return (
    <tr>
      <td>
        <details>
          <summary>{r.fileName}</summary>
          <ul className="details">
            {s.characters.map((c) => (
              <li key={c.key}>
                {c.name} – {c.realm}: updated {formatDateTime(c.updatedAt)}
              </li>
            ))}
            <li>{s.itemCount} item types with details</li>
            <li>
              Auctionator prices for: {s.marketServerKeys.join(', ') || 'none (Auctionator not loaded?)'}
            </li>
            <li>Addon version {s.addonVersion}</li>
            {status?.kind === 'in-use' && <li>Supplies {status.contributions} piece(s) of current data</li>}
            {status?.kind === 'error' && <li className="error">{status.message}</li>}
            {issues > 0 && <li className="error">{issues} entries had problems and were skipped</li>}
          </ul>
        </details>
      </td>
      <td>
        <StatusLabel s={status} />
      </td>
      <td title={formatDateTime(r.importedAt)}>{formatAge(r.importedAt, now)}</td>
      <td title={formatDateTime(s.exportedAt)}>{formatAge(s.exportedAt, now)}</td>
      <td>{s.characters.map((c) => c.name).join(', ')}</td>
      <td className="num">{formatBytes(r.sizeBytes)}</td>
      <td>v{s.schemaVersion}</td>
      <td className="actions">
        <button type="button" onClick={() => downloadText(r.fileName, r.rawText)}>
          Download
        </button>{' '}
        <button type="button" className="danger" onClick={onDelete}>
          Delete
        </button>
      </td>
    </tr>
  );
}
