# ios/

SwiftUI iPhone app (iOS 26+, no third-party packages). It talks to the same worker as the web app. See root `CLAUDE.md` for product context.

## Running

```bash
brew install xcodegen
cd ios && xcodegen generate && open Tack.xcodeproj
```

`Tack.xcodeproj` is generated from `project.yml` and gitignored. Rerun `xcodegen generate` after adding or removing files.

Debug builds use `http://localhost:8787` (`pnpm dev:worker`); set the `TACK_API_URL` environment variable in the scheme to use another server, such as your Mac's address when running on a phone. Release builds use production.

To install on a connected iPhone, pass your team, and optionally another server such as staging:

```bash
xcodebuild -project Tack.xcodeproj -scheme Tack -configuration Release \
  -destination 'platform=iOS,id=<device id>' -derivedDataPath build/device \
  -allowProvisioningUpdates DEVELOPMENT_TEAM=<team id> \
  TACK_API_URL=https://main.tack-cxk.pages.dev build
xcrun devicectl device install app --device <device id> \
  build/device/Build/Products/Release-iphoneos/Tack.app
```

## Tests

```bash
xcodebuild -project Tack.xcodeproj -scheme Tack -destination 'platform=iOS Simulator,name=iPhone 17' test
```

## Layout

- `Tack/API/` — `APIClient` (transport), `TackAPI` (one method per procedure), `Models` (wire types).
- `Tack/State/` — `AppModel` (session, toasts), `BoardList`, `BoardModel` (one board's items and every write to them), `ImageStore` (downloads, shrinks, and caches images), `ProductDraft` (edit-form validation and diffing).
- `Tack/Views/` — SwiftUI screens, with shared pieces in `Components.swift`. Views never call `APIClient` directly; they go through the state models.
- `Tack/State/Appearance.swift` — the light/dark/system choice. It overrides the window's style because `preferredColorScheme` doesn't reliably update a sheet that is already open.
- `Tack/Views/Canvas/` — `CanvasController` (viewport and gestures), `BoardCanvas` (drawing), `CanvasGeometry` (coordinate math). A transparent `UIScrollView` covers the SwiftUI cards and supplies panning, momentum, and zoom, so touches on the canvas are handled in the controller, not by SwiftUI gestures on cards.
- `TackShare/` — the share extension. `ReadPage.js` runs in Safari and returns the page as displayed. The target also compiles the few `Tack/` files listed for it in `project.yml`, so those can't use app-only APIs.
- `Tack/State/SharedStorage.swift` — the App Group holding what the app and the extension share: the session cookie, the last-used board, and pages waiting to be added.
- `Tack/Theme.swift` — colors, radii, and springs copied from `web/src/index.css` and `web/src/config.ts`. Change both together.

## Talking to the worker

tRPC over plain HTTP: queries are `GET /trpc/<name>?input=<json>`, mutations are `POST /trpc/<name>` with a JSON body, and results arrive in `{"result":{"data":…}}`. This relies on the worker having no tRPC transformer and on the client not batching.

The wire types are handwritten, so nothing fails to compile when a procedure changes. When you change one, update `Tack/API/` and replace the matching file in `TackTests/Fixtures/` with a real response from the local worker. `worker/test/schemas/iosFixtures.test.ts` checks the fixtures against the worker's schemas, so CI fails when they drift.

- When the app doesn't use a procedure's output, call the `mutate` overload that returns nothing; it only checks for success.
- Requests time out after 20 seconds. Procedures that fetch a product page pass a longer timeout.
- `ProductPatch` distinguishes a missing field (leave alone) from `null` (clear it).
- Unknown item kinds decode as `.unsupported` and are hidden, so a new kind doesn't break installed apps.

## Behavior to preserve

- **The board is the same free-form canvas as the web.** Cards sit at their saved position, size, and stacking order, so a move on either client shows up on the other.
- **Closing an item never moves the board.** Each board also remembers its last view between launches.
- **A swipe always pans; holding a card picks it up.** On a phone most touches land on a card, so dragging on contact would rearrange the board by accident. A held card stays selected, and then drags immediately and shows corner handles for resizing.
- **Writes to a board run one at a time** (`BoardModel.enqueue`), so rapid edits reach the server in order. If any fail, only the failed changes are undone, then the board reloads. Parsing a page is slow and stays outside the queue.
- **The open board refreshes every 3 seconds** while the app is active (`BoardModel.poll`), so changes from other devices appear on their own. It skips a turn while writes are queued and never shows errors.
- **Swiping through an item's images rarely waits.** Opening an item starts loading all of them, giving the visible one priority. Views showing the same image share one download, and `ImageStore` cancels it when none of them need it anymore.
- **New items land in the middle of the current view**, stepped diagonally so they don't exactly cover each other. A link that fails stays on the board with a retry.
- **A shared page is never lost.** The extension saves it to disk (`ShareOutbox`), hands the upload to the system, and closes. When the app opens, `BoardList.finishShares` clears pages that arrived and sends the rest again. Resending is safe because the page's ID becomes the item's ID.
- Viewers see no editing controls. The server enforces this; the app only hides them.
