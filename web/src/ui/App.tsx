import { AppShell, Button, Group, Text, ThemeIcon } from '@mantine/core';
import { IconBulb, IconCoins, IconDatabase, IconList, IconUpload } from '@tabler/icons-react';
import { CharacterSelect } from './components/CharacterSelect';
import { DataPage } from './pages/DataPage';
import { ImportPage } from './pages/ImportPage';
import { ItemsPage } from './pages/ItemsPage';
import { RecommendationsPage } from './pages/RecommendationsPage';
import { ROUTES, useRoute, type Route } from './router';
import { AppDataProvider } from './state/AppData';

const ICONS: Record<Route, typeof IconUpload> = {
  import: IconUpload,
  items: IconList,
  recommend: IconBulb,
  data: IconDatabase,
};

export function App() {
  const route = useRoute();
  return (
    <AppDataProvider>
      <AppShell header={{ height: 56 }} padding="lg">
        <AppShell.Header px="lg">
          <Group h="100%" justify="space-between" wrap="nowrap">
            <Group gap="lg" wrap="nowrap">
              <Group gap={8} wrap="nowrap">
                <ThemeIcon variant="light" size="md">
                  <IconCoins size={18} />
                </ThemeIcon>
                <Text fw={700} c="yellow.5">
                  Auctioniser
                </Text>
              </Group>
              <Group gap={4} wrap="nowrap">
                {ROUTES.map((r) => {
                  const Icon = ICONS[r.route];
                  return (
                    <Button
                      key={r.route}
                      component="a"
                      href={r.hash}
                      variant={r.route === route ? 'light' : 'subtle'}
                      color={r.route === route ? 'yellow' : 'gray'}
                      leftSection={<Icon size={16} />}
                    >
                      {r.label}
                    </Button>
                  );
                })}
              </Group>
            </Group>
            <CharacterSelect allowAll={route === 'items'} />
          </Group>
        </AppShell.Header>
        <AppShell.Main maw={1500}>
          {route === 'import' && <ImportPage />}
          {route === 'items' && <ItemsPage />}
          {route === 'recommend' && <RecommendationsPage />}
          {route === 'data' && <DataPage />}
        </AppShell.Main>
      </AppShell>
    </AppDataProvider>
  );
}
