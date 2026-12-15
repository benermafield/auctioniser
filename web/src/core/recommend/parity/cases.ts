/**
 * Parity cases: the TypeScript strategies are run on these, and their results written to
 * fixtures/strategy-parity.lua. The addon's tests run the Lua port on the same cases and must get
 * the same results (ADR-0010). Add a case whenever a strategy gains a new path.
 */
export interface ParityCase {
  name: string;
  /** A file in fixtures/. */
  fixture: string;
  character: string;
  /** The auction house (serverKey). */
  house: string;
  now: number;
  /** A settings string, exactly as the site's "Copy to addon" button makes it. */
  settings: string;
}

/** The basic fixture's Full Scan time. */
const BASIC_SCAN = 1765798700;
/** The edge-case fixture's Full Scan time. */
const EDGES_SCAN = 1765800000;
/** The simulated addon's Full Scan time. */
const SIM_SCAN = 1765800120;

export const PARITY_CASES: readonly ParityCase[] = [
  {
    name: 'flipping, defaults',
    fixture: 'export-v1-basic.lua',
    character: 'Thandrel-Stonemere',
    house: 'Stonemere-Alliance',
    now: BASIC_SCAN + 600,
    settings: 'AUC1:flipping:',
  },
  {
    name: 'flipping, tight budget and long auctions',
    fixture: 'export-v1-basic.lua',
    character: 'Thandrel-Stonemere',
    house: 'Stonemere-Alliance',
    now: BASIC_SCAN + 3 * 3600,
    settings:
      'AUC1:flipping:reservePercent=85,maxItemPercent=40,headroomPercent=100,duration=24h,expectedRelists=0.5',
  },
  {
    name: 'flipping, permissive',
    fixture: 'export-v1-basic.lua',
    character: 'Thandrel-Stonemere',
    house: 'Stonemere-Alliance',
    now: BASIC_SCAN + 600,
    settings:
      'AUC1:flipping:headroomPercent=0,minProfit=0,minReturnPercent=0,maxVolatilityPercent=200,maxDaysToSell=60,relistAtPercent=120,lookbackDays=7,minHistoryDays=2,duration=2h,expectedRelists=0',
  },
  {
    name: 'flipping, stale scan',
    fixture: 'export-v1-basic.lua',
    character: 'Thandrel-Stonemere',
    house: 'Stonemere-Alliance',
    now: BASIC_SCAN + 30 * 3600,
    settings: 'AUC1:flipping:',
  },
  {
    name: 'flipping, no scan for this house',
    fixture: 'export-v1-flipping-edges.lua',
    character: 'Korga-Duskmoor',
    house: 'Duskmoor-Horde',
    now: EDGES_SCAN + 600,
    settings: 'AUC1:flipping:',
  },
  {
    name: 'flipping, edge cases at the neutral house',
    fixture: 'export-v1-flipping-edges.lua',
    character: 'Korga-Duskmoor',
    house: 'Duskmoor-Neutral',
    now: EDGES_SCAN + 600,
    settings: 'AUC1:flipping:',
  },
  {
    name: 'flipping, edge cases, slow sales allowed',
    fixture: 'export-v1-flipping-edges.lua',
    character: 'Korga-Duskmoor',
    house: 'Duskmoor-Neutral',
    now: EDGES_SCAN + 5 * 3600,
    settings: 'AUC1:flipping:maxDaysToSell=60,maxItemPercent=100,reservePercent=0,minProfit=2000',
  },
  {
    name: 'flipping, simulated addon export',
    fixture: 'export-v1-addon-sim.lua',
    character: 'Thandrel-Stonemere',
    house: 'Stonemere-Alliance',
    now: SIM_SCAN + 600,
    settings:
      'AUC1:flipping:minProfit=0,minReturnPercent=0,minHistoryDays=1,maxItemPercent=100,reservePercent=0,headroomPercent=0',
  },
  {
    name: 'vendor flip, defaults',
    fixture: 'export-v1-basic.lua',
    character: 'Thandrel-Stonemere',
    house: 'Stonemere-Alliance',
    now: BASIC_SCAN + 600,
    settings: 'AUC1:vendor-flip:',
  },
  {
    name: 'vendor flip, no gold to spare',
    fixture: 'export-v1-flipping-edges.lua',
    character: 'Zubi-Duskmoor',
    house: 'Duskmoor-Neutral',
    now: EDGES_SCAN + 2 * 3600,
    settings: 'AUC1:vendor-flip:minProfit=0,minMarginPercent=0',
  },
  {
    name: 'vendor flip, stale scan',
    fixture: 'export-v1-flipping-edges.lua',
    character: 'Korga-Duskmoor',
    house: 'Duskmoor-Neutral',
    now: EDGES_SCAN + 7 * 3600,
    settings: 'AUC1:vendor-flip:',
  },
];

/** Settings strings both sides must decode the same way. */
export const PARITY_SETTINGS: readonly string[] = [
  'AUC1:flipping:',
  'AUC1:flipping:reservePercent=25,minProfit=20000',
  '  AUC1:flipping:duration=24h, expectedRelists=1.5 ,maxScanAgeHours=6  ',
  'AUC1:flipping:reservePercent=150,maxItemPercent=0,relistAtPercent=-5',
  'AUC1:flipping:duration=12h,minProfit=lots,bogus=1,minReturnPercent',
  'AUC1:vendor-flip:minProfit=0,minMarginPercent=12.5',
  'AUC1:nope:minProfit=1',
  'AUC2:flipping:',
  'hello',
  '',
];
