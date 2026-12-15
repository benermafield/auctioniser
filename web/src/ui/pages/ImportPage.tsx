import { Alert, Anchor, Button, Code, Group, List, Paper, Stack, Text, Title } from '@mantine/core';
import { Dropzone } from '@mantine/dropzone';
import { IconAlertTriangle, IconCheck, IconDownload, IconFileUpload, IconFlask } from '@tabler/icons-react';
import { useEffect, useState } from 'react';
import basicSample from '../../../../fixtures/export-v1-basic.lua?raw';
import secondSample from '../../../../fixtures/export-v1-second-account.lua?raw';
import { nowSeconds } from '../../core/format/time';
import { rebaseSampleTimes } from '../../core/import/sampleData';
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

  async function handleFiles(list: File[]) {
    if (list.length === 0) return;
    await handle(await Promise.all(list.map(async (f) => ({ name: f.name, text: await f.text() }))));
  }

  const hasData = view.dataset.characters.length > 0;

  return (
    <Stack gap="lg" maw={860}>
      <div>
        <Title order={2}>Auction House recommendations for WoW: Forever</Title>
        <Text c="dimmed" mt={4}>
          Everything runs in your browser. Your files are kept on this computer and never uploaded anywhere.
        </Text>
      </div>

      {hasData && (
        <Alert variant="light" color="yellow" icon={<IconCheck />}>
          You have {records?.length} stored file(s) covering {view.dataset.characters.length} character(s).{' '}
          <Anchor href="#/items">Continue to your items →</Anchor>
        </Alert>
      )}

      <Paper withBorder p="md">
        <Group justify="space-between" mb="sm">
          <Title order={4}>How it works</Title>
          {release ? (
            <Button
              component="a"
              href={`${import.meta.env.BASE_URL}downloads/${release.file}`}
              leftSection={<IconDownload size={16} />}
            >
              Download addon v{release.version}
            </Button>
          ) : (
            <Text c="dimmed" size="sm">
              {release === undefined ? 'Checking for the addon…' : 'Addon not released yet'}
            </Text>
          )}
        </Group>
        <List type="ordered" spacing="xs">
          <List.Item>
            Unzip the addon into <Code>World of Warcraft\_forever_\Interface\AddOns</Code>. You also need{' '}
            <b>Auctionator</b> for prices.
          </List.Item>
          <List.Item>
            Log in, open your bank and mailbox so they're recorded. Type <Code>/aucz replicate</Code> once,
            then run an Auctionator <b>Full Scan</b> at the Auction House (flipping recommendations need it).
          </List.Item>
          <List.Item>
            Type <Code>/aucz export</Code>, then <Code>/reload</Code> (or log out). The game only writes the
            file at that point. <Code>/aucz status</Code> shows what's been recorded.
          </List.Item>
          <List.Item>
            Upload the file below. Upload one per WoW account: characters from all files are combined.
          </List.Item>
        </List>
        <Text size="sm" c="dimmed" mt="sm">
          Your file is at{' '}
          <Code>World of Warcraft\_forever_\WTF\Account\&lt;ACCOUNT&gt;\SavedVariables\Auctioniser.lua</Code>{' '}
          (not the <Code>.lua.bak</Code> one).
        </Text>
      </Paper>

      <Dropzone onDrop={(files) => void handleFiles(files)} loading={busy} multiple>
        <Group justify="center" gap="md" mih={110} style={{ pointerEvents: 'none' }}>
          <IconFileUpload size={40} stroke={1.5} />
          <div>
            <Text size="lg">Drop Auctioniser.lua here, or click to choose</Text>
            <Text size="sm" c="dimmed">
              You can upload several files at once, one per WoW account.
            </Text>
          </div>
        </Group>
      </Dropzone>

      <Group gap="xs">
        <Text size="sm" c="dimmed">
          No addon yet?
        </Text>
        <Button
          variant="subtle"
          size="xs"
          leftSection={<IconFlask size={14} />}
          disabled={busy}
          onClick={() =>
            void handle([
              { name: 'sample-export-v1-basic.lua', text: rebaseSampleTimes(basicSample, nowSeconds()) },
              {
                name: 'sample-export-v1-second-account.lua',
                text: rebaseSampleTimes(secondSample, nowSeconds() - 3 * 86400),
              },
            ])
          }
        >
          Try it with sample data
        </Button>
        <Text size="sm" c="dimmed">
          (delete it later on the Local data page)
        </Text>
      </Group>

      {results.map((r, i) => (
        <Alert
          key={i}
          variant="light"
          color={r.ok ? 'green' : 'red'}
          icon={r.ok ? <IconCheck /> : <IconAlertTriangle />}
          title={r.fileName}
        >
          {r.message}
        </Alert>
      ))}
    </Stack>
  );
}
