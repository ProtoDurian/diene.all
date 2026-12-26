# diene_result

[![pub package](https://img.shields.io/pub/v/diene_result.svg)](https://pub.dev/packages/diene_result)
[![CI](https://github.com/AtomiCloud/diene.dart_result/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.dart_result/actions/workflows/ci.yaml)

Sealed `Result<T>` and `Option<T>` values for Dart, with a cross-language
tagged-array wire codec and a dependency-light test helper.

## Installation

```sh
dart pub add diene_result
```

## Usage

```dart
import 'package:diene_problems/diene_problems.dart';
import 'package:diene_result/diene_result.dart';

void main() {
  final Result<int> result = Result<int>.ok(21)
      .map((int value) => value * 2)
      .andThen((int value) => Result<int>.ok(value));
  final String message = result.match(
    ok: (int value) => 'answer: $value',
    err: (Problem problem) => problem.title,
  );
  print(message); // answer: 42
}
```

This example follows `map, mapErr, and andThen transform only their owning channel` in
[test/unit/result_test.dart](https://github.com/AtomiCloud/diene.dart_result/blob/main/packages/diene_result/test/unit/result_test.dart).

## TestHelper

Import `package:diene_result/test_helper.dart` in consumer tests for
`expectOk`, `expectErr`, `expectSome` and `expectNone`. They return the
unwrapped payload, throw `TestHelperFailure` on the wrong variant, and pull in
no test framework.

Read the [package doc](https://github.com/AtomiCloud/diene.dart_result/blob/main/packages/diene_result/doc/diene_result.md) for the full API, the wire form,
the TestHelper and the differences from the Bun package.

## Development

- `task setup` resolves the workspace dependencies.
- `task test` runs the unit, conformance, TestHelper meta and consumer tiers.
- `task test:consumer` packs the package with pub, installs that local archive
  in a fresh project, then imports, runs, compiles and type-checks it.
- `task test:coverage` enforces the separate unit and meta ledgers.
- `task deadcode` runs the repository and production-only dead-code passes.
- `task package:validate` runs the release guard, publish dry-run and pana.
