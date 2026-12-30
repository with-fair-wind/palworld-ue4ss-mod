# PBZEditor development instructions

Follow game-configs/PhantomBladeZero/BUILD.md for the pinned framework, packaging and verified deployment workflow.

## Minimal structure and runtime safety

- Search existing code with rg before adding helpers. Keep the small menu in
  mods/PBZEditor/src/dllmain.cpp until consumers justify splitting it. Preserve
  ImGui context/allocator setup and GUITabs duplicate guard.
- No empty feature modules, unused helpers, generic event buses, transaction
  frameworks or copies of another game's architecture without consumers.
- Future pure-value rules, requests and results belong in inc/<feature> and use
  only the standard library. UObject access belongs in game-thread gateways;
  UI collects input and displays synchronized standard-library snapshots.
- One owner holds each feature's state. Across frames store only values and
  identities, never UObject/UFunction/FProperty pointers or container addresses.
- Dumps identify names, not current layouts. Validate full runtime signatures,
  parameter counts, input/output/return directions and exact property types
  before every reflected call. Missing or ambiguous metadata refuses the call.
- Do not imitate parameter layouts with fixed structs, offsets or casts. Use
  narrowly scoped RAII parameter initialization/destruction and property APIs
  with the first consuming gateway. Const-reference flags are not writable output.
- Resolve short-lived handles on the game thread and revalidate after
  ProcessEvent. No reflection from UI, idle registry scans or unbounded retries.
- Catch exceptions at engine boundaries, clear failed outputs and report typed
  results. Writes require preflight and original values, minimal changes, native
  notifications and full readback. Roll back only owned changes and verify it;
  failed recovery retains responsibility and safely disables the affected domain.
- Pair callback registration with unregister/drain and unload safety. Pair every
  reversible override with restoration and bounded retries in the same owner.
  Define disable, LoadMap and unload behavior before adding a runtime feature.
- Never treat known incomplete AI enum fields as callable APIs or claim native
  debug menus/gameplay functionality without fresh runtime evidence.

## Verification and preservation

- Follow checked-in formatting, UTF-8, LF and four-space C++ indentation.
- Exercise actual script failure paths in short owned fixtures outside evidence
  directories. Reject reparse points and verify resolved path bounds first.
- Cleanup removes only individually allowlisted files and nonrecursive empty
  directories. Never recursively delete fixture parents or old archives.
- Keep local validation distinct from in-game validation.
