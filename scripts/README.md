# iOS tooling

Run commands from the repository root.

- Keep build, packaging and CI helpers in `scripts/`. Use `scripts/ios_dev.sh --help`
  for the public entry points. The simulator and environment checks share
  `scripts/ios_toolchain.json`.
- `python3 -m unittest discover -s scripts/tests -v` runs the host-side checks.
  `scripts/tests/ios_lock_exit_check.py` is a separate macOS-only regression
  for lock cleanup; it is not part of automatic discovery.
- Keep Flutter tests in `test/` and `integration_test/`. The offline ML Kit inputs
  in `integration_test/fixtures/` are shared by regressions and debug probes.
- `local_tools/` contains optional iOS Debug probes, the baseline driver and
  its private fixture. Nothing in the app, build or regression suite should
  import from that directory. Keep generated logs and snapshots in `artifacts/`.
