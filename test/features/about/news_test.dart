import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/about/changelog.dart';
import 'package:rtsp_mixer/features/about/news.dart';

const _changelog = '''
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

void main() {
  group('a line', () {
    test('loses its scope and its references', () {
      expect(
        newsLine('**settings:** let it go up to 95% ([#73](https://x/73)) '
            '([8f07272](https://x/c))'),
        'Let it go up to 95%',
      );
      expect(newsLine('fix it ([a1](https://x)), closes [#2](https://x/2)'),
          'Fix it');
    });

    test('keeps the words of a link inside it', () {
      expect(newsLine('see [the guide](https://x) for more'),
          'See the guide for more');
    });
  });

  group('an update', () {
    final releases = parseChangelog(_changelog);
    News? since(String? seen, String running) =>
        newsSince(releases, running: running, seen: seen);

    test('tells everything since the last version, newest first', () {
      final news = since('2.1.0', '2.3.0')!;
      expect(news.version, '2.3.0');
      expect(news.items, {
        NewsKind.added: ['Add C', 'Add B'],
        NewsKind.fixed: ['Repair F'],
      });
    });

    test('stops at the running version and begins with what is different', () {
      final news = since('2.0.0', '2.2.0')!;
      expect(news.items, {
        NewsKind.changed: ['X is different.'],
        NewsKind.added: ['Add B', 'Add A'],
        NewsKind.fixed: ['Repair F'],
        NewsKind.faster: ['Start sooner'],
      });
      expect(news.items.keys, NewsKind.values);
    });

    test('from an unknown version tells only the running one', () {
      expect(since(null, '2.2.0')!.items, {
        NewsKind.added: ['Add B'],
        NewsKind.fixed: ['Repair F'],
      });
    });

    test('has nothing to tell without a change for people', () {
      expect(since(null, '2.0.0'), isNull);
      expect(since('2.3.0', '2.3.0'), isNull);
      expect(since(null, '9.9.9'), isNull);
    });
  });

  test('the real changelog leaves no markup behind', () {
    final releases = parseChangelog(File('CHANGELOG.md').readAsStringSync());
    final news = newsSince(releases,
        running: releases.first.version, seen: '0.0.0')!;
    final lines = [for (final l in news.items.values) ...l];
    expect(lines.length, greaterThan(20));
    for (final line in lines) {
      expect(line, isNot(matches(RegExp(r'\]\(|http|\*\*'))));
    }
  });
}
