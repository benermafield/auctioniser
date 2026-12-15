import { useEffect, useState } from 'react';
import basicSample from '../../../../fixtures/export-v1-basic.lua?raw';
import secondSample from '../../../../fixtures/export-v1-second-account.lua?raw';
import { navigate } from '../router';
import { useAppData, type FileResult } from '../state/AppData';

interface AddonRelease {
  version: string;
  file: string;
}

function useAddonRelease(): AddonRelease | null | undefined {
  // undefined = loading, null = none published yet
  const [release, setRelease] = useState<AddonRelease | null | undefined>(undefined);
  useEffect(() => {
    fetch(`${import.meta.env.BASE_URL}downloads/latest.json`)
      .then((r) => (r.ok ? (r.json() as Promise<AddonRelease>) : null))
      .then(setRelease)
      .catch(() => setRelease(null));
  }, []);
  return release;
}

export function ImportPage() {
  const { addFiles, view, records } = useAppData();
  const release = useAddonRelease();
  const [results, setResults] = useState<FileResult[]>([]);
  const [busy, setBusy] = useState(false);
  const [dragging, setDragging] = useState(false);

  async function handle(files: { name: string; text: string }[]) {
    setBusy(true);
    try {
      const r = await addFiles(files);
      setResults(r);
      if (r.some((x) => x.ok)) navigate('items');
    } finally {
      setBusy(false);
    }
  }

  async function handleFileList(list: FileList | null) {
    if (!list || list.length === 0) return;
    const files = await Promise.all([...list].map(async (f) => ({ name: f.name, text: await f.text() })));
    await handle(files);
  }

  const hasData = view.dataset.characters.length > 0;

  return (
    <>
      <h1>Auctioniser</h1>
      <p>
        Auction House recommendations for <i>World of Warcraft: Forever</i>. Everything runs in your browser:
        your files are kept on this computer and never uploaded anywhere.
      </p>

      {hasData && (
        <p className="notice">
          You have {records?.length} stored file(s) covering {view.dataset.characters.length} character(s).{' '}
          <a href="#/items">Continue to your items →</a>
        </p>
      )}

      <h2>How it works</h2>
      <ol>
        <li>
          Install the Auctioniser addon:{' '}
          {release === undefined ? (
            <span className="muted">checking…</span>
          ) : release ? (
            <a href={`${import.meta.env.BASE_URL}downloads/${release.file}`}>download v{release.version}</a>
          ) : (
            <span className="muted">not released yet</span>
          )}
          . Unzip it into your game's <code>Interface/AddOns</code> folder. You also need <b>Auctionator</b>{' '}
          for prices.
        </li>
        <li>
          Log in, do a full scan with Auctionator at the Auction House, and open your bank and mailbox so
          they're recorded.
        </li>
        <li>
          Type <code>/aucz export</code>, then <code>/reload</code> (or log out). The game only writes the
          file at that point. <code>/aucz status</code> shows what's been recorded.
        </li>
        <li>Upload the file below. Upload one per WoW account: characters from all files are combined.</li>
      </ol>

      <details>
        <summary>Where is my file?</summary>
        <p>
          <code>
            &lt;WoW folder&gt;/_forever_/WTF/Account/&lt;ACCOUNT NAME&gt;/SavedVariables/Auctioniser.lua
          </code>
        </p>
        <p className="muted">
          Typical WoW folders: <code>C:\Program Files (x86)\World of Warcraft</code> on Windows,{' '}
          <code>/Applications/World of Warcraft</code> on macOS. Don't pick the <code>.lua.bak</code> file.
        </p>
      </details>

      <h2>Upload</h2>
      <div
        className={`dropzone${dragging ? ' dragging' : ''}`}
        onDragOver={(e) => {
          e.preventDefault();
          setDragging(true);
        }}
        onDragLeave={() => setDragging(false)}
        onDrop={(e) => {
          e.preventDefault();
          setDragging(false);
          void handleFileList(e.dataTransfer.files);
        }}
      >
        <p>Drop Auctioniser.lua here, or</p>
        <input
          type="file"
          accept=".lua,text/plain"
          multiple
          disabled={busy}
          onChange={(e) => void handleFileList(e.target.files)}
        />
      </div>

      <p className="muted">
        No addon yet?{' '}
        <button
          type="button"
          className="link"
          disabled={busy}
          onClick={() =>
            void handle([
              { name: 'sample-export-v1-basic.lua', text: basicSample },
              { name: 'sample-export-v1-second-account.lua', text: secondSample },
            ])
          }
        >
          Try it with sample data
        </button>{' '}
        (you can delete it later on the Local data page).
      </p>

      {results.length > 0 && (
        <ul className="results">
          {results.map((r, i) => (
            <li key={i} className={r.ok ? 'ok' : 'error'}>
              <b>{r.fileName}</b>: {r.message}
            </li>
          ))}
        </ul>
      )}
    </>
  );
}
