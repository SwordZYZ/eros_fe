# Mobile builds

Start with the [build instructions](../README.md#about-compiling).
The [iOS workflow](../.github/workflows/ios-package.yml) builds an unsigned
device app on pushes to `for-ipad`. Pushing `ios-package/<major.minor.patch>+<build>`
runs the iPad smoke test and packages the tagged commit using the tag version.
Manual dispatch runs validation only. Download the unsigned IPA from the workflow
artifacts and sign it before installation.

`package_ipa.py` checks the app before packaging and after extraction, including
its release identifier, version, device families, architecture and signing state.
It filters desktop metadata from the staged copy and inspects the ZIP entries.
Run the packaging tests with `python3 -m unittest discover -s scripts/tests -v`.

The [multi-platform workflow](../.github/workflows/release.yml) handles Android
and desktop releases separately. Its signing and desktop secrets belong in CI.
