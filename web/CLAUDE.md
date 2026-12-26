# web/

React 19 + Vite frontend. Renders the canvas, talks to the worker via tRPC, owns interaction state. See root `CLAUDE.md` for product context and stack.

## Directory map

```
src/
├── api/           Pure async fns wrapping tRPC client. No React, no hooks.
│   ├── boards.ts  getItems, addItem, patchBoardItems, deleteItems, trash + collab ops
│   └── parse.ts   parseUrl
├── components/    PascalCase.tsx. View layer. Subcomponents nest under their parent folder.
│   ├── AppUI.tsx            Screen-space overlay (BoardsSidebar + SidePanel)
│   ├── BoardsSidebar.tsx    Left rail: list, create, rename, delete boards
│   ├── Canvas/
│   │   ├── Canvas.tsx       Pan/zoom container; composes hooks + iterates items into <CanvasCard />
│   │   ├── CanvasCard.tsx   Adapter — reads selection store + query cache, wires Card with per-item callbacks
│   │   ├── Card.tsx         View-only draggable card; agnostic of stores and queries
│   │   └── ZoomBar.tsx      Zoom controls bound to canvas zoom MV
│   ├── SidePanel/
│   │   ├── SidePanel.tsx    Right rail: details for the selected item
│   │   ├── TopBar.tsx       Close + re-parse buttons
│   │   ├── Hero.tsx         Hero image + thumbnail strip + cover/rotation controls
│   │   ├── ImageLightbox.tsx  Full-bleed image overlay
│   │   ├── Details.tsx      Title/brand/price/description/metadata + sticky override editor
│   │   └── RemoveButton.tsx Delete-with-confirm
│   └── shared/
│       ├── ConfirmDialog.tsx
│       └── Rail.tsx         Resizable left/right rail container
├── hooks/
│   ├── server/         TanStack Query — server state (boards + items)
│   │   ├── useBoards.ts, useCreateBoard.ts, useDeleteBoard.ts, useRenameBoard.ts
│   │   ├── useBoardItems.ts   useQuery — items on a board
│   │   ├── useBoardPolling.ts Refetches the open board every 3s; pauses during writes and gestures
│   │   ├── useAddItem.ts      useMutation — parseUrl → addItem with optimistic skeleton
│   │   ├── useDeleteItems.ts  useMutation — optimistic batch removal (handles N=1 as well as multi-select)
│   │   ├── usePatchItems.ts   useMutation — fire-and-forget batch patch of x/y/width/height/zIndex (handles single-card drag and group commit; array shape is required either way)
│   │   └── useReparseItem.ts  useMutation — re-fetch item from source URL
│   └── interaction/    Gesture hooks (Framer Motion + use-gesture)
│       ├── useCanvasGesture.ts Pan + zoom wiring; Space-held or middle-button → pan, otherwise marquee owns drag
│       ├── useCardGesture.ts   Generic draggable-with-springs gesture (onTap/onDragStart/onDragMove/onDragEnd); knows nothing about selection
│       ├── useSyncedMotionValue.ts Motion value that follows a saved number when it changes
│       ├── useCardResize.ts    Per-card resize gesture
│       ├── useMarquee.ts       Drag-to-create selection rectangle (mouse/pen only; touch falls through to pan)
│       ├── useSelectionDrag.tsx Group-drag coordinator: drag targets publish position MVs via useRegisterDragTarget, coordinator drives all selected in lockstep + commits via patchItemsMany
│       ├── useDotGridSync.ts   Recomputes canvas background-size/position from pan/zoom MVs
│       ├── usePanForPanel.ts   Springs the canvas just enough that a selected product card isn't covered by the right rail. Deselecting never moves the canvas. Product-only (text selections don't mount the panel).
│       └── useAddUrlFlow.ts    URL-add modal state + 'a' / 'mod+v' hotkeys + drop-at-viewport-center handler
├── store/         Zustand. INTERACTION STATE ONLY.
│   ├── selection.ts  ids (multi-select), primaryId (SidePanel focus), has/replace/toggle/add/set/clear
│   └── theme.ts
├── lib/
│   ├── trpc.ts    tRPC client + exported types from AppRouter
│   └── api.ts     resolveImageUrl — rewrites /api/* to absolute URL
├── api/, config.ts, index.css, main.tsx, App.tsx
```

## State ownership (do not blur)

| Concern                                      | Owner                                         |
| -------------------------------------------- | --------------------------------------------- |
| Items on a board, their position and z-index | TanStack Query (`useBoardItems`)              |
| Currently selected cards (multi-select)      | Zustand (`useSelectionStore.ids`)             |
| Focused card driving the SidePanel           | Zustand (`useSelectionStore.primaryId`)       |
| Drag/pan/zoom in-flight values               | Framer Motion `MotionValue` (not React state) |
| Canvas viewport (panX, panY, zoom)           | `useCanvasGesture` motion values              |

If you find yourself putting items into Zustand or selection into the query cache, stop. The split is deliberate — server data invalidates separately from interaction state, and motion values bypass React renders during drag.

**Selection store contract:** `ids` is `ReadonlySet<string>` and is ALWAYS replaced (new `Set`) on every mutation — never mutated in place. Zustand subscribers only re-render when identity changes; `ids.add(x)` on the live set would silently break subscriptions. Cards subscribe to their own bit via a stable single-key selector (`useSelectionStore(useCallback(s => s.ids.has(id), [id]))`) so only the cards whose membership flipped re-render. The store also resets on active-board change (Canvas.tsx `useEffect`).

## Marquee selection + gestures

Drag on empty canvas (mouse/pen only) draws a containment-marquee — cards fully inside become selected. Touch one-finger drag falls through to pan instead (no Space key on mobile). Modifiers chosen at drag start lock the marquee mode for that drag:

- plain drag → replace selection
- Shift+drag → add to existing selection
- Alt/Option+drag → subtract from existing selection

Hold **Space** to pan, or drag with the **middle mouse button** (works anywhere, including on top of a card — matches Figma/CAD). Shift+click adds a card; Cmd/Ctrl+click toggles. Cmd/Ctrl+A selects all on the active board. Delete/Backspace opens a confirm dialog scaled to the selection size; Escape clears selection (and closes the SidePanel as a side effect, because `primaryId` becomes null).

Marquee containment uses `rectContains(outer, inner)` from `lib/canvasMath.ts`. Marquee rect is captured in screen space, converted to canvas space via `screenToCanvas`, then tested against card rects (which live in canvas space). Per-frame selection updates are coalesced through `requestAnimationFrame` to avoid pinning the main thread.

The `MarqueeOverlay` renders OUTSIDE the transformed `<motion.div>` (screen space) — that keeps the dashed stroke 1.5px at any zoom level. It mounts/unmounts instantly (no animation), matching `prefers-reduced-motion`.

Group drag is coordinated by `useSelectionDrag.tsx`: each Card publishes its position MVs via `useRegisterDragTarget(id, handles)` — the Card itself stays selection-agnostic. Selection-aware decisions live one level up in `CanvasCard.tsx`: its `onDragMove` callback reads selection from the store live and, when this card is in a multi-select, forwards the canvas-space delta to the coordinator (which drives all other registered targets). `onDragEnd` similarly chooses between a single-card commit (`patchItems.mutate([{id, patch}])`) and the coordinator's batch commit (`selectionDrag.commit()` → one `boards.patchItemsMany` call). Both paths go through the same `usePatchItems` hook with array-wrapped input. Group delete uses `boards.deleteItemsMany` with optimistic cache filtering. Each batch wraps one `withTransaction` on the worker — all-or-nothing, matching the user contract.

## tRPC client

`src/lib/trpc.ts` creates a single `trpc` client and exports inferred types:

```ts
import { trpc, type BoardItem, type ParseResult } from './lib/trpc';
```

`BoardItem` and `ParseResult` come from `inferRouterOutputs<AppRouter>` — the source of truth is `worker/src/router.ts`. If you change a procedure's return shape, the frontend types update automatically.

`api/*.ts` wraps every call. **Do not call `trpc.x.y.query()` from components or hooks** — go through `api/`. This keeps the indirection so we could swap transports without touching consumers.

## Mutation patterns

All mutations follow the same shape (see `useAddItem.ts` as the canonical example):

1. `onMutate` — cancel in-flight queries, snapshot previous data, write optimistic value, return rollback context.
2. `onSuccess` — replace optimistic value with server response (do not invalidate — we already have the data).
3. `onError` — restore previous snapshot from context.

For position/size sync (`usePatchItems`) the mutation is fire-and-forget — Framer Motion is already showing the final position/size, so nothing awaits the server and there's no rollback. It still writes the patch into the items cache in `onMutate`: marquee hit-testing (`Canvas.tsx:getSelectables`), `usePanForPanel`, and lazy-load visibility all read geometry from the cache, and would otherwise test against pre-drag rects. Card motion values follow the cached `x`/`y`/`width`/`height` (`useSyncedMotionValue`); after a local gesture they already match, so the cache write moves nothing. Both single-card commits and group commits go through the same hook with an array-wrapped input; the worker batches each call inside one `withTransaction`.

## Picking up changes from other devices

`useBoardPolling` (mounted in `Canvas.tsx`) refetches the open board every 3 seconds and when the tab becomes visible. Only items are polled, not the boards list, members, or trash.

A response fetched before a local change would undo it on screen, so polling pauses while any mutation is pending or a pointer is down, and in-flight refetches are discarded when either begins (`cancelBoardRefetches`, wired into the `MutationCache` in `main.tsx`). **Every write to board items must therefore go through `useMutation`** and stay pending until the server has it; a bare API call is invisible to the pause.

Don't use `refetchInterval` or `refetchOnWindowFocus` on the items query: they skip those checks.

## Skeleton cards

`useAddItem` injects a skeleton item into the query cache while `parseUrl` is running. Skeleton IDs are `__skeleton__${Date.now()}`. Use `isSkeleton(id)` from `hooks/useAddItem.ts` to guard:

- Don't open the expanded view on a skeleton (no real id yet).
- Don't PATCH position on a skeleton (no row exists).

Skeleton drag during load: the user can move the skeleton card before the real item arrives. `CanvasCard.tsx` (`SkeletonCanvasCard`) passes `onDragEnd` to the skeleton Card that writes the new x/y back onto the cached `SkeletonItem`. `useAddItem.onSuccess` reads the cached position when swapping in the real item; if it differs from the server-returned coords, it also fires a follow-up `patchBoardItems([{id, patch: {x, y}}])` so the server learns where the card ended up. Without this, the swap snaps the card back to the original drop point.

## Bookmarklet drop-zone (`/import`)

When a site bot-blocks the worker beyond what the Wayback fallback can rescue (luxury retailers on Akamai BM / DataDome), the user clicks a "Save to Tack" bookmarklet on the product page. The bookmarklet (`lib/bookmarklet.ts`) opens `/import` in a new tab, then `postMessage`s `{ type: 'tack:import', url, html }` after we ack `tack:ready` from the receiver. `App.tsx` routes `/import` → `Import/ImportScreen.tsx` (inside `AuthGate`), which shows a board picker and runs `useAddItem` with the harvested `html` — that flag routes the mutation through `api/parse.ts:parseFromHtml` instead of `parseUrl`, and the worker skips the live fetch. `BookmarkletLink` in `AddUrlModal` lets the user drag the generated bookmarklet onto their bookmark bar. Origin is baked in at generation time (`window.location.origin`) so a dev-grabbed bookmarklet returns to localhost.

## Images

Backend returns image URLs like `/api/images/items/{uuid}`. Resolve them with `resolveImageUrl()` from `lib/api.ts` before passing to `<img src>` — it prepends `VITE_API_URL` for dev and leaves absolute URLs alone.

Canvas cards lazy-load their image. `Card.tsx` gates the `<img>` mount on `useInView` (`react-intersection-observer`, 300px rootMargin, triggerOnce) so off-screen cards don't fetch on first paint. `Canvas.tsx` seeds `initiallyVisible` by intersecting each item's rect against `getVisibleCanvasRect(...)` (`lib/canvasMath.ts`) so on-screen cards mount their `<img>` synchronously — also raising those to `fetchpriority="high"`. Status is a tiny FSM (`'idle' | 'requested' | 'loaded'`) — sticky once promoted, so panning a loaded card off-screen never unsets its src. Side-panel thumbnails (`Hero.tsx`) live in a normal scroller and use native `loading="lazy"`. (We tried `content-visibility: auto` on the card div to also skip layout/paint of off-screen cards; it implies `contain: paint`, which clipped the resize handles that protrude outside the card box. Skip until the card can be restructured so handles live outside the contained subtree.)

## Canvas coordinate math

Cards live in canvas space; pan/zoom live in screen space. To place a new card at the viewport center:

```ts
const x = (-panX.get() + window.innerWidth / 2 - cardWidth / 2) / zoom;
const y = (-panY.get() + window.innerHeight / 2 - 200) / zoom;
```

This is in `hooks/interaction/useAddUrlFlow.ts:handleAddUrl` — copy that pattern if you add another "drop at center" affordance.

## Design system

Visual consistency lives in two files and a `shared/` directory — load the `frontend-design` skill (`.claude/skills/frontend-design/SKILL.md`) before any UI change.

- **Tokens (CSS):** `src/index.css` — colors, radius, focus ring, dark-mode pairs. Registered with Tailwind v4 via `@theme inline`, so use Tailwind classes (`bg-surface`, `text-fg-muted`, `ring-border`, `rounded-md`, etc.). Add new tokens here BEFORE reaching for `text-[Npx]` or hex literals in components.
- **Tokens (TS):** `src/config.ts` — spring physics, zoom/card/canvas constants. Consumed by Framer Motion and gesture math.
- **Primitives:** `src/components/shared/`
  - `Button` (variants: primary / secondary / ghost / destructive; sizes: sm / md; `loading`, `leading`, `trailing`, `block`)
  - `IconButton` (variants: ghost / raised; `aria-label` required by type)
  - `TextField` (label + input + error + trailing slot; wires `aria-invalid`/`aria-describedby`)
  - `ConfirmDialog`, `Rail`, `UrlInputRow`, `Pulse`

If you're about to write a second one-off `bg-fg text-surface rounded-md …` button, you're drifting — extend `Button` instead.

A11y rules every component must satisfy: focus-visible ring, `aria-label` on icon-only buttons, associated labels on inputs, WCAG-AA contrast, no color-only state, semantic HTML, reduced-motion respected. Full checklist in the skill.

## Feel targets (don't regress)

- Drag: low stiffness, low damping, slight overshoot on release.
- Pan: spring-eased, not 1:1 with cursor.
- Expand/collapse: seamless via Framer Motion `layoutId`.
- Cards respond visually to every interaction (`whileHover`, `whileTap`).

## Scripts

All scripts work from the repo root (mirrored as `pnpm <name>` or `<name>:web`) or from `web/`. See the root `CLAUDE.md` for the full table.

- `dev` — Vite dev server
- `build` — `tsc -b && vite build`
- `preview` — Vite preview of the production build
- `lint` — `tsc -b && eslint .` (the web workspace uses TS project references — `tsc --noEmit` would silently typecheck nothing because the root tsconfig has `"files": []`; build mode is required to walk into `tsconfig.app.json`)
