# Vibe Editor — Implementation Plan

Plan only. No code changes yet. Subject to approval before execution.

Decisions recorded from review:
1. Package name: `VibeEditorFeature`.
2. Value storage: raw `Data` always.
3. Entry point: existing "Vibe" menu in `SettingsFeature` opens a dedicated `AddEditVibeEditor` screen (instead of the inline `Picker`).
4. Calendar assignment: add `vibeId` to `PinCalendar`.
5. `isFavorite` flag exists only on the vibe, not on any color inside it.
6. No dedicated storage class: vibe persistence is added to the existing `ObjectBoxCalendarStorage` (new `Box<PPVibe>` / `Box<PPVibeColor>` + `VibePersisting` conformance). No `ObjectBoxVibeStorage`.

## 0. Goal

Add a user-editable "Vibe": a named collection of colors (`PPVibeColor`), each with name, role, type, value (raw bytes), alpha. A vibe has a name and `isFavorite`. A calendar can have a single vibe assigned (via `vibeId` on `PinCalendar`). A new feature package provides `AddEditVibeEditor` view + view model to add/edit a vibe and its colors. Persistence goes through ObjectBox (existing storage). Unit tests first.

## 1. Architecture decisions

- **Abstraction boundary**: feature package depends only on `DSKit` + `CoreDomain` (2 deps), never on `CorePersistence`. Abstracted structs (`PinVibe`, `PinVibeColor`) and the `VibePersisting` protocol live in `CoreDomain`; `CorePersistence` provides `PPVibe`/`PPVibeColor` entities. Vibe persistence is added to the *existing* `ObjectBoxCalendarStorage` (new `Box<PPVibe>`/`Box<PPVibeColor>` + `VibePersisting` conformance) — no separate storage class. (Optional rename to `ObjectBoxStorage` for clarity; kept as-is to avoid churn.)
- **Value storage**: ObjectBox supports `Foundation.Data` (verified in the xcframework swiftinterface). Store `value: Data` (raw bytes) for every color — hex string encoded as UTF-8 when `type == hex`, raw image bytes when `type == image`. No image paths. A computed `valueString: String?` decodes UTF-8 for hex. `type` (Int) distinguishes interpretation at the upper layer.
- **Calendar assignment**: add `vibeId: Int64` (0 = none) to `PinCalendar` (CoreDomain) and `PPCalendar` (CorePersistence), persisted as a scalar. `VibePersisting.assignVibe(vibeID:toCalendar:)` updates it. This lets the calendar list display the assigned vibe.
- **Persistence semantics**: every edit (vibe name, favorite, color add/edit/delete) persists immediately through `VibePersisting` (matches "edits persist as they are made"). Failures surface (throw), not swallowed.
- **Entry point**: the existing "Vibe" menu item in `SettingsFeature` (currently a `Picker` over `PCVibe.all`) is changed to open a dedicated `AddEditVibeEditor` screen when tapped. Presentation adapts to size class: **pushed onto the navigation stack on iPhone** (compact width) and **shown as the detail column on iPad** (regular width, split view). `PCVibe` (static theme) selection remains available via the editor or a sub-option.
- **Distinct from `PCVibe` (DSKit)**: `PCVibe` is the static color theme injected via environment. The new `PinVibe` is a user-editable persisted collection of colors. They are not merged in this scope (noted as future work).
- **isFavorite**: only on `PinVibe`/`PPVibe`. `PinVibeColor`/`PPVibeColor` has no favorite flag.

## 1.5. Migration / seeding (static PCVibe → ObjectBox)

On first launch (or when the store has no vibes), seed ObjectBox from the static `PCVibe` themes so the user starts with at least the default vibe:

- `VibeMigration.seedIfNeeded(into: any VibePersisting)` (lives in `VibeEditorFeature`, which already depends on `DSKit` for `PCVibe` and `CoreDomain` for `PinVibe`/`VibePersisting`):
  - If `vibes()` is non-empty, do nothing (idempotent; also covers upgrades).
  - For each `PCVibe` in `PCVibe.all`, build a `PinVibe`:
    - `id = 0` (store assigns), `name = pcVibe.name`, `isFavorite = (pcVibe.id == PCVibe.default.id)`
    - colors: for each `PCColorRole` (all cases), create `PinVibeColor(name: role.caseName, role: VibeColorRole raw value, type: .hex, value: Data(hexString.utf8), alpha: 255)` where `hexString` is the hex rendering of `pcVibe.color(for: role)` resolved in light mode.
  - `saveVibe` each.
- Color → hex conversion: platform helper using `UIColor`/`NSColor` to resolve the `Color` in light trait collection and read `red/green/blue/alpha`, formatted as `#RRGGBB` (or `#RRGGBBAA` if alpha < 1). Asset-catalog colors are resolved at runtime.
- Run seeder during app startup (in `PCAppSession`/app init) before first use of vibes, guarded by store-empty check. Failures logged, not fatal (app still usable with empty vibe list).
- Note: this is a one-time migration; subsequent runs see a non-empty store and skip.

## 2. CoreDomain changes (abstracted layer)

New files in `Packages/CoreDomain/Sources/CoreDomain/`:

- `PinVibe.swift`
  - `public struct PinVibe: Identifiable, Hashable, Sendable { id: Int64; name: String; isFavorite: Bool; colors: [PinVibeColor] }`
- `PinVibeColor.swift`
  - `public struct PinVibeColor: Identifiable, Hashable, Sendable { id: Int64; name: String; role: Int; type: Int; value: Data; alpha: Int }`
  - computed `valueString: String? { String(data: value, encoding: .utf8) }`
- `VibePersisting.swift`
  - `public protocol VibePersisting: Sendable { func vibes() async throws -> [PinVibe]; func vibe(id:) async throws -> PinVibe?; @discardableResult func saveVibe(_:) async throws -> Int64; func deleteVibe(id:) async throws; func vibeForCalendar(calendarID:) async throws -> PinVibe?; func assignVibe(vibeID: Int64?, toCalendar:) async throws }`
- `PinCalendar.swift` (modify): add `public var vibeId: Int64 = 0` (0 = none). Update init. Synthesized Hashable/Equatable include new field.
- `VibeColorRole`: `Int`-backed enum in CoreDomain mirroring `PCColorRole` cases (background, backgroundMain, ..., eventOption4, cardGradient*). Conversion helpers to/from `PCColorRole` live in DSKit/feature layer. Storage stays Int.
- `VibeColorType`: `Int`-backed enum in CoreDomain with cases `hex = 0`, `image = 1`.

Unit tests (CoreDomainTests): struct equality/hashability, default values, vibeId round-trip.

## 3. CorePersistence changes (entities + storage)

New entity files in `Packages/CorePersistence/Sources/CorePersistence/DataModels/`:

- `PPVibe.swift`
  ```
  class PPVibe: Entity {
      var id: Id = 0
      var name: String = ""
      var isFavorite: Bool = false
      var colors: ToMany<PPVibeColor> = nil
      // objectbox: backlink = "vibes"
      var calendars: ToMany<PPCalendar> = nil
  }
  ```
- `PPVibeColor.swift`
  ```
  class PPVibeColor: Entity {
      var id: Id = 0
      var name: String = ""
      var role: Int = 0
      var type: Int = 0
      var value: Data = Data()
      var alpha: Int = 255
      // objectbox: backlink = "colors"
      var vibes: ToMany<PPVibe> = nil
  }
  ```
- `PPCalendar.swift` (modify): add `var vibeId: Int64 = 0` and `var vibes: ToMany<PPVibe> = nil` (relation). Backlink on PPVibe.calendars.

Regenerate ObjectBox model: run `GenerateObjectBox` scheme (per AGENTS.md). Commit both `generated/EntityInfo-CorePersistence.generated.swift` and `generated/model-CorePersistence.json`. Verify diff only adds new entities (no changed UIDs on existing entities).

Modify `ObjectBoxCalendarStorage.swift`: add `Box<PPVibe>` and `Box<PPVibeColor>` boxes, implement `VibePersisting` (get/save/delete vibe, list vibes, vibeForCalendar, assignVibe), mapping PP* ↔ PinVibe/PinVibeColor, transactions for save (cascade colors), raw Data passthrough, single-vibe-per-calendar enforcement.

CorePersistence tests (CorePersistenceTests): in-memory store, CRUD vibes/colors, backlink to calendar, raw bytes round-trip, assignment single-vibe enforcement, vibeId persistence.

## 4. VibeEditorFeature package (new)

Create `Packages/VibeEditorFeature/`:

`Package.swift`:
```
name: "VibeEditorFeature"
platforms: [.iOS(.v17), .macOS(.v14)]
dependencies: [.package(path: "../CoreDomain"), .package(path: "../DSKit")]
targets:
  - VibeEditorFeature (deps: CoreDomain, DSKit, resources)
  - VibeEditorFeatureTests (deps: VibeEditorFeature, CoreDomain)
```

Source files (UDF — same pattern as `CalendarListFeature`/`SingleCalendarFeature`: `State` + `Action` + pure `Reducer` + `Store` with a single `send` funnel and a separate pure `effects` function):
- `Sources/VibeEditorFeature/Model/AddEditVibeEditorState.swift` — `Equatable` value
- `Sources/VibeEditorFeature/Model/AddEditVibeEditorAction.swift` — `Equatable` enum
- `Sources/VibeEditorFeature/Model/AddEditVibeEditorReducer.swift` — pure reducer
- `Sources/VibeEditorFeature/Model/AddEditVibeEditorEffects.swift` — pure effects
- `Sources/VibeEditorFeature/Model/AddEditVibeEditorStore.swift` — `@MainActor @Observable` store
- `Sources/VibeEditorFeature/Model/AddEditVibeEditorViewModel.swift` — thin projection
- `Sources/VibeEditorFeature/View/AddEditVibeEditorView.swift` — SwiftUI view
- `Sources/VibeEditorFeature/VibePersistingEnvironment.swift` — environment key

UDF details:
- `AddEditVibeEditorView.swift` — edits name, favorite toggle, color list, color editor (name, role picker, type picker, value input, alpha slider), optional "Start from a PCVibe" seeding; uses DSKit components; adapts presentation (push on iPhone, detail column on iPad).
- `AddEditVibeEditorViewModel.swift` — bindings over the store (like `AddEditEventBatchViewModel`).

Tests (VibeEditorFeatureTests):
- `AddEditVibeEditorReducerTests`: every action's transition asserted on bare state (no port).
- `AddEditVibeEditorViewModelTests`: bindings + save trigger, using a `VibePersistingStub`.

## 5. SettingsFeature changes

- `SettingsView.swift`: replace the Vibe `Picker` with a navigation row that opens `AddEditVibeEditor` (push or sheet) when tapped.
- `SettingsPersisting`/decoded: keep `vibeId` validation, but the editor is the management surface.
- Add `CoreDomain` dependency to SettingsFeature package (for the `VibePersisting` protocol + env key).

## 6. App wiring

- Add `VibeEditorFeature` to Xcode project (workspace/package resolution) and to `PinCalApp.xctestplan` (parallelizable).
- Inject `VibePersisting` into environment at app root (like settingsPersisting), using the existing `ObjectBoxCalendarStorage` (now conforming to `VibePersisting`).
- `PinCalendar` gains `vibeId` (CoreDomain) and `PPCalendar` gains `vibeId` + `vibes` relation (CorePersistence).

## 7. Execution order (tests first)

1. CoreDomain: add PinVibe/PinVibeColor/PinCalendar.vibeId + VibePersisting + enums + tests. (TDD)
2. CorePersistence: add PPVibe/PPVibeColor/PPCalendar changes + regenerate + storage conformance + tests.
3. VibeEditorFeature: package + view + VM + tests (with stub).
4. SettingsFeature: change Vibe menu to open editor; add CoreDomain dep; tests.
5. VibeEditorFeature: add `VibeMigration.seedIfNeeded` + color→hex helper + tests (with stub port).
6. App wiring + environment + entry point + startup seeding call.
7. Add to test plan; run AutoTestRunner both profiles.

## 8. Risks / notes

- ObjectBox model regeneration must be done via `GenerateObjectBox` scheme; verify diff only adds (no changed UIDs on PPCalendar/PPEvent/PPEventBatch). Per AGENTS.md.
- `value: Data` requires ObjectBox generator support for Data (verified available).
- alpha as Int (not Int16) — ObjectBox supports Int; keep Int for simplicity.
- Concurrency: VibePersisting Sendable; ObjectBoxCalendarStorage @unchecked Sendable (already).
- The new feature package must not import CorePersistence (enforced by Package.swift deps).
- DSKit's PCVibe (color theme) is unrelated; do not conflate. The editor manages persisted PinVibe, not PCVibe.
- VibeColorRole raw values must be stable for DB compatibility; finalize ordering during implementation.
- Migration: Color→hex resolution depends on trait collection (light mode assumed for seeding). Asset-catalog colors may resolve differently in dark mode; seeding uses light. Re-seeding is guarded by store-empty check, so changes to seed values later won't propagate to existing installs (acceptable for v1).

## 9. Open questions (remaining)

None blocking. Minor: exact VibeColorRole case ordering / raw values to be fixed during implementation (must be stable for DB compatibility).

Awaiting approval before any changes.