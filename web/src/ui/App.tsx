import { DataPage } from './pages/DataPage';
import { ImportPage } from './pages/ImportPage';
import { ItemsPage } from './pages/ItemsPage';
import { ROUTES, useRoute } from './router';
import { AppDataProvider } from './state/AppData';

export function App() {
  const route = useRoute();
  return (
    <AppDataProvider>
      <header>
        <nav>
          <b>Auctioniser</b>
          {ROUTES.map((r) => (
            <a key={r.route} href={r.hash} className={r.route === route ? 'active' : undefined}>
              {r.label}
            </a>
          ))}
        </nav>
      </header>
      <main>
        {route === 'import' && <ImportPage />}
        {route === 'items' && <ItemsPage />}
        {route === 'data' && <DataPage />}
      </main>
    </AppDataProvider>
  );
}
