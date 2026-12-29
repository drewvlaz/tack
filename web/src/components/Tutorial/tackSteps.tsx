import Kbd from '../shared/Kbd';
import type { SpotlightStep } from '../shared/SpotlightTour';

type ShortcutHint = {
  keys: string[];
  label: string;
};

type ShortcutGroup = {
  heading: string;
  items: ShortcutHint[];
};

const IS_MAC =
  typeof navigator !== 'undefined' &&
  /Mac|iPhone|iPad|iPod/i.test(navigator.platform || navigator.userAgent);

const MOD_KEY = IS_MAC ? '⌘' : 'Ctrl';
const ALT_KEY = IS_MAC ? '⌥' : 'Alt';

const SHORTCUT_GROUPS: ShortcutGroup[] = [
  {
    heading: 'Create',
    items: [
      { keys: ['A'], label: 'Add product by URL' },
      { keys: [MOD_KEY, 'V'], label: 'Paste a URL straight onto the canvas' },
      { keys: ['T'], label: 'Add a text note' },
    ],
  },
  {
    heading: 'Navigate',
    items: [
      { keys: ['Space', 'Drag'], label: 'Pan the canvas' },
      { keys: ['Middle Drag'], label: 'Pan from anywhere (even on cards)' },
      { keys: ['Scroll'], label: 'Zoom in / out' },
      { keys: [MOD_KEY, '0'], label: 'Fit all cards in view' },
    ],
  },
  {
    heading: 'Select & edit',
    items: [
      { keys: ['Drag'], label: 'Marquee-select multiple cards' },
      { keys: ['Shift', 'Click'], label: 'Add to selection' },
      { keys: [MOD_KEY, 'Click'], label: 'Toggle card in selection' },
      { keys: [ALT_KEY, 'Drag'], label: 'Subtract from selection' },
      { keys: [MOD_KEY, 'A'], label: 'Select all cards on board' },
      { keys: ['Del'], label: 'Move selected cards to trash' },
      { keys: ['Esc'], label: 'Clear selection / close dialog' },
    ],
  },
  {
    heading: 'Help',
    items: [{ keys: ['?'], label: 'Open this tour & shortcuts' }],
  },
];

function renderShortcutList(shortcuts: ShortcutHint[]) {
  return (
    <ul className="border-border/60 mt-4 space-y-2 border-t pt-3">
      {shortcuts.map((s) => (
        <li
          key={s.label}
          className="flex items-center justify-between gap-3 text-xs"
        >
          <span className="text-fg-muted">{s.label}</span>
          <span className="flex shrink-0 items-center gap-1">
            {s.keys.map((k, idx) => (
              <span key={k} className="inline-flex items-center gap-1">
                {idx > 0 && <span className="text-fg-subtle text-[10px]">+</span>}
                <Kbd>{k}</Kbd>
              </span>
            ))}
          </span>
        </li>
      ))}
    </ul>
  );
}

function renderShortcutCheatsheet() {
  return (
    <div className="border-border/60 mt-4 grid grid-cols-1 gap-4 border-t pt-3 sm:grid-cols-2">
      {SHORTCUT_GROUPS.map((group) => (
        <div key={group.heading}>
          <p className="text-fg-subtle mb-2 text-[10px] font-medium tracking-[0.14em] uppercase">
            {group.heading}
          </p>
          <ul className="space-y-1.5">
            {group.items.map((item) => (
              <li
                key={item.label}
                className="flex items-center justify-between gap-2 text-xs"
              >
                <span className="text-fg-muted">{item.label}</span>
                <span className="flex shrink-0 items-center gap-1">
                  {item.keys.map((k, idx) => (
                    <span key={k} className="inline-flex items-center gap-1">
                      {idx > 0 && (
                        <span className="text-fg-subtle text-[10px]">+</span>
                      )}
                      <Kbd>{k}</Kbd>
                    </span>
                  ))}
                </span>
              </li>
            ))}
          </ul>
        </div>
      ))}
    </div>
  );
}

export const TACK_TUTORIAL_STEPS: ReadonlyArray<SpotlightStep> = [
  {
    id: 'boards',
    title: 'First, create a board',
    description:
      'Every product card and note lives inside a board. Click "+ New" (or "Create board") here to make your first one, and switch between boards anytime.',
    anchor: {
      selectors: [
        'aside[aria-label="Boards"]',
        'button[aria-label="Open sidebar"]',
      ],
      placement: 'right',
    },
  },
  {
    id: 'add',
    title: 'Add products & notes',
    description:
      'Paste any clothing product URL to pull its photos, price, and brand onto the canvas — or drop a freeform text note for sizing and outfit ideas.',
    anchor: {
      selectors: ['[role="group"][aria-label="Add items"]'],
      placement: 'bottom',
    },
    content: renderShortcutList([
      { keys: ['A'], label: 'Add product by URL' },
      { keys: [MOD_KEY, 'V'], label: 'Paste a URL anywhere' },
      { keys: ['T'], label: 'Add a text note' },
    ]),
  },
  {
    id: 'navigate',
    title: 'Pan, zoom & arrange',
    description:
      'Drag on empty space to select multiple cards at once. Hold Space (or middle-drag anywhere) to pan, scroll to zoom, and click any card to inspect or tag it.',
    anchor: {
      selectors: ['[role="group"][aria-label="Canvas zoom"]'],
      placement: 'top',
    },
    content: renderShortcutList([
      { keys: ['Space', 'Drag'], label: 'Pan canvas' },
      { keys: ['Drag'], label: 'Marquee-select cards' },
      { keys: [MOD_KEY, '0'], label: 'Fit all cards' },
    ]),
  },
  {
    id: 'toolbar',
    title: 'Board tools & help',
    description:
      'Recover deleted cards from Trash, share or rename the board in Settings, switch light/dark theme, or click ? anytime to replay this tour.',
    anchor: {
      selectors: ['[role="toolbar"][aria-label="Board tools"]'],
      placement: 'bottom',
    },
  },
  {
    id: 'shortcuts',
    title: 'Keyboard shortcuts',
    description:
      'Everything on the canvas has a shortcut. Press ? anytime to bring this reference back.',
    maxWidth: 520,
    content: renderShortcutCheatsheet(),
  },
];
