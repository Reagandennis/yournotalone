fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## iOS

### ios validate_key

```sh
[bundle exec] fastlane ios validate_key
```

Check the App Store Connect API key works (reads the latest TestFlight build)

### ios test

```sh
[bundle exec] fastlane ios test
```

Static analysis and unit/widget tests (flutter analyze + flutter test)

### ios build

```sh
[bundle exec] fastlane ios build
```

Build a signed release IPA (obfuscated). Options: build_number:N version_name:x.y.z

### ios beta

```sh
[bundle exec] fastlane ios beta
```

Test, build and upload to TestFlight. Options: changelog:'...' build_number:N version_name:x.y.z skip_tests:true skip_build:true

### ios listing

```sh
[bundle exec] fastlane ios listing
```

Upload the App Store text (fastlane/metadata) and screenshots (fastlane/screenshots) to the version in pubspec.yaml, without submitting

### ios release

```sh
[bundle exec] fastlane ios release
```

Upload to App Store Connect and attach it to the App Store version. Options: submit:true (send for review), auto_release:true (live as soon as it's approved), skip_upload:true (the build is already on App Store Connect), plus the beta lane options

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
