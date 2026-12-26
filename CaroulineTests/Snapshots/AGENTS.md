## Snapshot Tests

These rules cover `CaroulineTests/Snapshots/`: `SnapshotTests`, `WideSnapshotTests` and their `+Topic` files, `assertScreenSnapshot()`, and the baselines under `__Snapshots__/`. `assertScreenSnapshot()` and `scripts/snapshots.sh` document their own mechanisms, so keep a rule here only when the code that would break it isn't the code that explains it.

### Running

- Use `./scripts/snapshots.sh`, never a raw `xcodebuild` run. It pins the device, its iOS and `en_US`, forwards the record mode past the simulator's separate environment, and fails when a filter matches nothing, which otherwise reads as a pass.
- Quote focused identifiers, since Swift Testing's end in `()`: `./scripts/snapshots.sh verify 'CaroulineTests/SnapshotTests/emptyProjects()'`.
- A passing `verify` doesn't prove a baseline is current. `0.99` precision allows 1% of pixels, and a label or button covers far less, so after an intended change `record` and open the new PNGs.
- Failed comparisons write the new image to `.build/snapshot-failures/`. Compare it with the baseline to see what moved.
- `record` rewrites every baseline it runs, with encoder noise even when nothing moved, so pass the identifiers of the ones meant to change.
- A failing or missing baseline can make `xcsift` report an unrelated test as "did not complete (possible crash)". Read the real outcome from the run's result bundle under `.build/xcode/Logs/Test` with `xcrun xcresulttool get test-results summary --path`, and create missing baselines with `record`.
- Baselines hold only on their suite's device, full screen in portrait, in `en_US`, on `snapshot_ios_version` in `scripts/lib/testing.sh`: `SnapshotTests` on iPhone 18 Pro, and `WideSnapshotTests` on iPad mini (A17 Pro). Move that version, and `SnapshotDevice.iOSVersion` with it, only while recording every baseline again and reviewing the diffs.

### Writing

- Snapshot screens through their stateless views with fixed data, never `ContentView`, whose library loads from disk. Snapshot a sheet's content directly.
- The status bar, Dynamic Island and home indicator draw outside the app and never appear. Check them with simulator screenshots.
- Group tests into `SnapshotTests+Topic.swift` and `WideSnapshotTests+Topic.swift` files by screen. Moving a test between files moves its baseline under `__Snapshots__/`, so move or re-record the PNG with it.
- Give each test a name no other test in its suite uses. The test bundle copies every baseline into one folder, so two `+Topic` files' same-named baselines fail the build; `SnapshotDevice.baselineName` keeps the two suites apart.
