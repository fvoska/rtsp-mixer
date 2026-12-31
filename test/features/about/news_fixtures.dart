import 'package:package_info_plus/package_info_plus.dart';

/// Makes the app one of [version].
void runVersion(String version) => PackageInfo.setMockInitialValues(
      appName: 'Roomtone',
      packageName: 'x',
      version: version,
      buildNumber: '26',
      buildSignature: '',
    );

const newsChangelog = '''
# Changelog

## [2.3.0](https://x/compare/v2.2.0...v2.3.0) (2026-12-29)

### Features

* **look:** add C ([#3](https://x/3)) ([c3](https://x/c3))

## [2.2.0](https://x/compare/v2.1.0...v2.2.0) (2026-12-28)

### Chores

* tidy up ([#9](https://x/9))

### Bug Fixes

* repair F ([#8](https://x/8))

### Features

* add B ([#2](https://x/2))

## [2.1.0](https://x/compare/v2.0.0...v2.1.0) (2026-12-27)

### ⚠ BREAKING CHANGES

* **look:** X is different.

### Features

* add A

### Performance

* start sooner

## [2.0.0](https://x/compare/v1.0.0...v2.0.0) (2026-12-26)

### Chores

* tidy up
''';
