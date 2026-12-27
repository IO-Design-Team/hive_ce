# Storage benchmarks

Run this from the repository root on macOS with Flutter, Xcode, and CocoaPods
installed.

```sh
./benchmarks/run_flutter.sh
```

The storage comparison averages three runs per measurement across all eleven
configurations. The launcher builds the release apps and runs them serially.
The benchmark uses `hive_ce_flutter` and calls `Hive.initFlutter()` and
`IsolatedHive.initFlutter()` to enable zlib for CRC32. Hive v4 builds separately
so it can resolve a different version of Hive.

Use `--no-build` to repeat the same measurements with up-to-date release builds.

The launcher writes `benchmark_results.md`, `benchmark_results.csv`, and light
and dark SVG charts under `charts/` in `benchmarks/`:

- `benchmark_results.md` shows speed in milliseconds and memory and database
  size in MiB.
- `benchmark_results.csv` contains one row per result, with raw values in
  microseconds or bytes. A timed-out speed measurement has an empty value and a
  `timedOut` status if any run reaches one minute.
- `charts/` contains light and dark variants for each chart: `speed.svg`,
  `speed_dark.svg`, `encrypted.svg`, `encrypted_dark.svg`, `compaction.svg`,
  `compaction_dark.svg`, `large_values.svg`, `large_values_dark.svg`,
  `memory.svg`, and `memory_dark.svg`.

Workloads:

- **Standard speed & memory/size** (`speed.svg`, `memory.svg`): All eleven
  configurations write and read 10,000 structured `TestModel` objects keyed by
  string ID (containing integers, UTF-8 strings, a double, a boolean, a UTC
  `DateTime`, a `List<String>`, and a `Map<String, String>`). Speed benchmarks
  measure 10,000-record batch writes, reopening and reading all 10,000 records,
  1,000 deterministic pseudo-random `get` lookups on the open 10,000-record
  database, and 1,000 individual `put` writes. Batch and individual writes
  include a flush where needed; Hive v4, sqflite, drift, and ObjectBox commit
  each individual write. Hive CE and Hive v2 each use their respective generated
  `TypeAdapter` style (Hive CE reads fields into local variables via a `switch`,
  while Hive v2 collects fields into a temporary `Map<int, dynamic>`). Opening a
  lazy box reads its keys; memory read measurements read all values for every
  database. Each memory measurement runs in a fresh process and measures peak
  RSS above its starting peak RSS. Batch write memory measurements include
  constructing the input values.
- **Encrypted storage** (`encrypted.svg`): Tests AES-256 encrypted batch writes
  and reopen-and-read on 10,000 structured objects across the ten configurations
  supporting encryption (`Hive CE`, `Hive CE (lazy)`, `IsolatedHive`,
  `IsolatedHive (lazy)`, `Hive v2`, `Hive v2 (lazy)`, `Hive v4`, `sqflite`,
  `drift`, and `sembast`; `ObjectBox` has no built-in encryption at rest).
  `Hive CE`, `IsolatedHive`, `Hive v2`, and `Hive v4` use built-in encryption;
  `sqflite` and `drift` use `SQLite3MultipleCiphers` in `sqlcipher` (AES-256-CBC)
  mode with a raw 256-bit key via `package:sqlite3` build hooks; and `sembast`
  uses a `SembastCodec` backed by PointyCastle AES-256-CBC.
- **Compaction** (`compaction.svg`): Writes 25,000 objects with auto-compaction
  disabled, deletes the first 22,500 (90%, leaving 2,500 live records), and
  measures explicit `compact()` / `VACUUM` time and fresh-process peak RSS across
  the nine configurations supporting explicit compaction (`Hive CE`,
  `Hive CE (lazy)`, `IsolatedHive`, `IsolatedHive (lazy)`, `Hive v2`,
  `Hive v2 (lazy)`, `sqflite`, `drift`, and `sembast`). Note that `sembast` has
  no option to disable auto-compaction and auto-compacts on open during the
  compaction benchmark.
- **Large binary values** (`large_values.svg`): All eleven configurations
  batch-write 32 values of 1 MiB each, flush where needed, and reopen the
  database. The reopen timer stops before reading the values back for
  validation. Hive v4 stores base64 strings, and Sembast uses its `Blob` type.
