import {
  ActionIcon,
  Alert,
  Anchor,
  Badge,
  Button,
  Checkbox,
  FileButton,
  Group,
  List,
  Stack,
  Table,
  Text,
  Title,
  Tooltip,
} from '@mantine/core';
import { modals } from '@mantine/modals';
import {
  IconAlertTriangle,
  IconChevronDown,
  IconChevronRight,
  IconDownload,
  IconFileExport,
  IconFileImport,
  IconTrash,
} from '@tabler/icons-react';
import { Fragment, useEffect, useState } from 'react';
import { formatAge, formatBytes, formatDateTime, nowSeconds } from '../../core/format/time';
import type { RecordStatus } from '../../core/merge/libraryView';
import type { ImportRecord } from '../../core/persistence/types';
import { downloadText } from '../download';
import { useAppData, type FileResult } from '../state/AppData';

function StatusBadge({ s }: { s: RecordStatus | undefined }) {
  if (!s) return null;
  if (s.kind === 'in-use')
    return (
      <Badge color="green" variant="light">
        In use
      </Badge>
    );
  if (s.kind === 'superseded')
    return (
      <Badge color="gray" variant="light">
        Superseded
      </Badge>
    );
  return (
    <Badge color="red" variant="light">
      Error
    </Badge>
  );
}

function confirm(title: string, message: string, confirmLabel: string, onConfirm: () => void) {
  modals.openConfirmModal({
    title,
    children: <Text size="sm">{message}</Text>,
    labels: { confirm: confirmLabel, cancel: 'Cancel' },
    confirmProps: { color: 'red' },
    onConfirm,
  });
}

export function DataPage() {
  const { records, view, deleteRecord, deleteRecords, clearAll, exportBackup, importBackup, storageError } =
    useAppData();
  const [message, setMessage] = useState<FileResult | null>(null);
  const [usage, setUsage] = useState<string | null>(null);
  const [expanded, setExpanded] = useState<Set<string>>(new Set());

  useEffect(() => {
    navigator.storage
      ?.estimate?.()
      .then((e) => setUsage(e.usage !== undefined ? formatBytes(e.usage) : null))
      .catch(() => setUsage(null));
  }, [records]);

  if (records === null) return <Text>Loading…</Text>;

  const superseded = records.filter((r) => view.status[r.id]?.kind === 'superseded').map((r) => r.id);
  const now = nowSeconds();
  const toggle = (id: string) =>
    setExpanded((prev) => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });

  const clearAllData = () => {
    let keepPrefs = true;
    modals.openConfirmModal({
      title: 'Clear all data?',
      children: (
        <Stack gap="sm">
          <Text size="sm">
            This deletes every stored file from this browser. It can't be undone, so export a backup first if
            you're unsure.
          </Text>
          <Checkbox
            defaultChecked
            label="Keep my settings"
            onChange={(e) => (keepPrefs = e.currentTarget.checked)}
          />
        </Stack>
      ),
      labels: { confirm: 'Delete everything', cancel: 'Cancel' },
      confirmProps: { color: 'red' },
      onConfirm: () => void clearAll({ keepPrefs }),
    });
  };

  return (
    <Stack gap="md">
      <div>
        <Title order={2}>Local data</Title>
        <Text c="dimmed" size="sm" maw={900}>
          Files you upload are stored in this browser only. Characters from all files are combined: for each
          character and each place (bags, bank, mail, auctions) the newest data wins. A file is{' '}
          <b>superseded</b> when everything in it is older than another file. It's safe to delete.
        </Text>
      </div>

      {storageError && (
        <Alert color="red" icon={<IconAlertTriangle />}>
          {storageError}
        </Alert>
      )}

      <Group gap="sm">
        <Button
          leftSection={<IconFileExport size={16} />}
          variant="default"
          disabled={records.length === 0}
          onClick={() =>
            downloadText(
              `auctioniser-backup-${new Date().toISOString().slice(0, 10)}.json`,
              JSON.stringify(exportBackup(), null, 1),
              'application/json',
            )
          }
        >
          Export everything
        </Button>
        <FileButton
          accept=".json,application/json"
          onChange={async (f) => {
            if (f) setMessage(await importBackup(await f.text()));
          }}
        >
          {(props) => (
            <Button {...props} leftSection={<IconFileImport size={16} />} variant="default">
              Import backup
            </Button>
          )}
        </FileButton>
        <Button
          variant="default"
          disabled={superseded.length === 0}
          onClick={() =>
            confirm(
              'Delete superseded files?',
              `${superseded.length} file(s) no longer supply any data. Delete them?`,
              'Delete',
              () => void deleteRecords(superseded),
            )
          }
        >
          Delete superseded ({superseded.length})
        </Button>
        <Button
          color="red"
          variant="light"
          leftSection={<IconTrash size={16} />}
          disabled={records.length === 0}
          onClick={clearAllData}
        >
          Clear all data
        </Button>
        {usage && (
          <Text size="sm" c="dimmed">
            Storage used by this site: {usage}
          </Text>
        )}
      </Group>

      {message && (
        <Alert
          color={message.ok ? 'green' : 'red'}
          variant="light"
          withCloseButton
          onClose={() => setMessage(null)}
        >
          {message.message}
        </Alert>
      )}

      {records.length === 0 ? (
        <Text>
          No files stored. <Anchor href="#/">Upload one</Anchor>.
        </Text>
      ) : (
        <Table>
          <Table.Thead>
            <Table.Tr>
              <Table.Th>File</Table.Th>
              <Table.Th>Status</Table.Th>
              <Table.Th>Uploaded</Table.Th>
              <Table.Th>Exported from game</Table.Th>
              <Table.Th>Characters</Table.Th>
              <Table.Th className="num">Size</Table.Th>
              <Table.Th>Format</Table.Th>
              <Table.Th />
            </Table.Tr>
          </Table.Thead>
          <Table.Tbody>
            {records.map((r) => (
              <Fragment key={r.id}>
                <RecordRow
                  r={r}
                  status={view.status[r.id]}
                  now={now}
                  open={expanded.has(r.id)}
                  onToggle={() => toggle(r.id)}
                  onDelete={() =>
                    confirm('Delete file?', `Delete ${r.fileName}?`, 'Delete', () => void deleteRecord(r.id))
                  }
                />
                {expanded.has(r.id) && (
                  <Table.Tr>
                    <Table.Td colSpan={8}>
                      <RecordDetails
                        r={r}
                        status={view.status[r.id]}
                        issues={view.issues[r.id]?.length ?? 0}
                      />
                    </Table.Td>
                  </Table.Tr>
                )}
              </Fragment>
            ))}
          </Table.Tbody>
        </Table>
      )}
    </Stack>
  );
}

function RecordRow({
  r,
  status,
  now,
  open,
  onToggle,
  onDelete,
}: {
  r: ImportRecord;
  status: RecordStatus | undefined;
  now: number;
  open: boolean;
  onToggle: () => void;
  onDelete: () => void;
}) {
  const s = r.summary;
  return (
    <Table.Tr>
      <Table.Td>
        <Group gap={4} wrap="nowrap">
          <ActionIcon variant="subtle" color="gray" size="sm" onClick={onToggle} aria-label="Details">
            {open ? <IconChevronDown size={16} /> : <IconChevronRight size={16} />}
          </ActionIcon>
          <Anchor component="button" c="inherit" onClick={onToggle}>
            {r.fileName}
          </Anchor>
        </Group>
      </Table.Td>
      <Table.Td>
        <StatusBadge s={status} />
      </Table.Td>
      <Table.Td>
        <Tooltip label={formatDateTime(r.importedAt)}>
          <span>{formatAge(r.importedAt, now)}</span>
        </Tooltip>
      </Table.Td>
      <Table.Td>
        <Tooltip label={formatDateTime(s.exportedAt)}>
          <span>{formatAge(s.exportedAt, now)}</span>
        </Tooltip>
      </Table.Td>
      <Table.Td>{s.characters.map((c) => c.name).join(', ')}</Table.Td>
      <Table.Td className="num">{formatBytes(r.sizeBytes)}</Table.Td>
      <Table.Td>v{s.schemaVersion}</Table.Td>
      <Table.Td>
        <Group gap={4} justify="flex-end" wrap="nowrap">
          <Tooltip label="Download the original file">
            <ActionIcon
              variant="subtle"
              onClick={() => downloadText(r.fileName, r.rawText)}
              aria-label="Download"
            >
              <IconDownload size={16} />
            </ActionIcon>
          </Tooltip>
          <Tooltip label="Delete">
            <ActionIcon variant="subtle" color="red" onClick={onDelete} aria-label="Delete">
              <IconTrash size={16} />
            </ActionIcon>
          </Tooltip>
        </Group>
      </Table.Td>
    </Table.Tr>
  );
}

function RecordDetails({
  r,
  status,
  issues,
}: {
  r: ImportRecord;
  status: RecordStatus | undefined;
  issues: number;
}) {
  const s = r.summary;
  return (
    <List size="sm" spacing={2} ml="xl">
      {s.characters.map((c) => (
        <List.Item key={c.key}>
          {c.name} – {c.realm}: updated {formatDateTime(c.updatedAt)}
        </List.Item>
      ))}
      <List.Item>{s.itemCount} item types with details</List.Item>
      <List.Item>
        Auctionator prices for: {s.marketServerKeys.join(', ') || 'none (Auctionator not loaded?)'}
      </List.Item>
      <List.Item>Addon version {s.addonVersion}</List.Item>
      {status?.kind === 'in-use' && (
        <List.Item>Supplies {status.contributions} piece(s) of current data</List.Item>
      )}
      {status?.kind === 'error' && (
        <List.Item>
          <Text c="red" size="sm">
            {status.message}
          </Text>
        </List.Item>
      )}
      {issues > 0 && (
        <List.Item>
          <Text c="orange" size="sm">
            {issues} entries had problems and were skipped
          </Text>
        </List.Item>
      )}
    </List>
  );
}
