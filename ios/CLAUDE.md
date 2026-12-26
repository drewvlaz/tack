# ios/

SwiftUI iPhone app (iOS 26+, no third-party packages). It talks to the same worker as the web app. See root `CLAUDE.md` for product context.

## Running

```bash
brew install xcodegen
cd ios && xcodegen generate && open Tack.xcodeproj
```

`Tack.xcodeproj` is generated from `project.yml` and gitignored. Rerun `xcodegen generate` after adding or removing files.

Debug builds use `http://localhost:8787` (`pnpm dev:worker`); set the `TACK_API_URL` environment variable in the scheme to use another server, such as your Mac's address when running on a phone. Release builds use production.

## Tests

```bash
xcodebuild -project Tack.xcodeproj -scheme Tack -destination 'platform=iOS Simulator,name=iPhone 17' test
```

## Layout

- `Tack/API/` — `APIClient` (transport), `TackAPI` (one method per procedure), `Models` (wire types).
- `Tack/State/` — `AppModel` (session, toasts), `BoardList`, `BoardModel` (one board's items and every write to them), `ProductDraft` (edit-form validation and diffing).
- `Tack/Views/` — SwiftUI screens, with shared pieces in `Components.swift`. Views never call `APIClient` directly; they go through the state models.
- `Tack/Theme.swift` — colors, radii, and springs copied from `web/src/index.css` and `web/src/config.ts`. Change both together.

## Talking to the worker

tRPC over plain HTTP: queries are `GET /trpc/<name>?input=<json>`, mutations are `POST /trpc/<name>` with a JSON body, and results arrive in `{"result":{"data":…}}`. This relies on the worker having no tRPC transformer and on the client not batching.

The wire types are handwritten, so nothing fails to compile when a procedure changes. When you change one, update `Tack/API/` and replace the matching file in `TackTests/Fixtures/` with a real response from the local worker. `worker/test/schemas/iosFixtures.test.ts` checks the fixtures against the worker's schemas, so CI fails when they drift.

- When the app doesn't use a procedure's output, call the `mutate` overload that returns nothing; it only checks for success.
- Requests time out after 20 seconds. Procedures that fetch a product page pass a longer timeout.
- `ProductPatch` distinguishes a missing field (leave alone) from `null` (clear it).
- Unknown item kinds decode as `.unsupported` and are hidden, so a new kind doesn't break installed apps.

## Behavior to preserve

- **Closing an item never moves the board.** The grid keeps its exact scroll position, and doesn't reload on return.
- **Writes to a board run one at a time** (`BoardModel.enqueue`), so rapid edits reach the server in order. If any fail, only the failed changes are undone, then the board reloads. Parsing a page is slow and stays outside the queue.
- **New items go below the lowest card** on the shared canvas, so they never cover anything on the web.
- Viewers see no editing controls. The server enforces this; the app only hides them.
