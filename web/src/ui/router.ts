import { useEffect, useState } from 'react';

/** Hash routing: GitHub Pages has no server-side rewrites. */
export type Route = 'import' | 'items' | 'recommend' | 'data';

export const ROUTES: { route: Route; hash: string; label: string }[] = [
  { route: 'import', hash: '#/', label: 'Import' },
  { route: 'items', hash: '#/items', label: 'Items' },
  { route: 'recommend', hash: '#/recommend', label: 'Recommendations' },
  { route: 'data', hash: '#/data', label: 'Local data' },
];

function parse(hash: string): Route {
  return ROUTES.find((r) => r.hash === hash && r.hash !== '#/')?.route ?? 'import';
}

export function useRoute(): Route {
  const [route, setRoute] = useState(() => parse(location.hash));
  useEffect(() => {
    const onChange = () => setRoute(parse(location.hash));
    window.addEventListener('hashchange', onChange);
    return () => window.removeEventListener('hashchange', onChange);
  }, []);
  return route;
}

export function navigate(route: Route): void {
  location.hash = ROUTES.find((r) => r.route === route)!.hash;
}
