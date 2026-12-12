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
- `local_tools/` is optional and untracked. Keep local iOS Debug probes, their
  driver and private fixtures there. Configure any ignore rule locally.
  The app, build and regression tests do not require the directory.
  When present, evidence capture includes SHA-256 hashes of its `.dart`, `.py`
  and `.sh` sources recursively. Keep generated logs and snapshots in `artifacts/`.
