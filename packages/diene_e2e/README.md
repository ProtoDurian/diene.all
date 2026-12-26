# diene_e2e

[![pub package](https://img.shields.io/pub/v/diene_e2e.svg)](https://pub.dev/packages/diene_e2e)
[![CI](https://github.com/AtomiCloud/diene.dart_e2e/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.dart_e2e/actions/workflows/ci.yaml)

The test harness for the Diene Dart family. One dev dependency gives your
integration and end-to-end tests:

- the TestHelpers of `diene_result`, `diene_interfaces`, `diene_problems`,
  `diene_config`, `diene_auth_engine` and `diene_api_engine`, from one import;
- an in-process loopback `StubServer` to point your clients at;
- `Journey`, a small driver for named, ordered test steps;
- the app-handoff (deferred-login) fixture, `AppHandoffStub`, and a client
  driver, `DeferredLoginJourney`;
- plain-throw assertions that need no test framework.

## Installation

```sh
dart pub add diene_e2e --dev
```

This package requires the Flutter SDK. Resolve dependencies in a Flutter project.

## Usage

```dart
import 'package:diene_e2e/diene_e2e.dart';
import 'package:diene_e2e/test_helper.dart';

Future<void> main() async {
  const Result<int> resolved = Ok<int>(42);
  final Journey flow = Journey('configuration', <JourneyStep>[
    JourneyStep('load a value', () async => expectOk(resolved) == 42),
    JourneyStep('check the result', () async => resolved.isOk),
  ]);
  final JourneyResult outcome = await flow.run();
  expectJourneyOk(outcome);
  print(outcome.steps.length); // 2
  print(outcome.ok); // true
}
```

This uses the Journey and bundled Result operations in
[example/diene_e2e_example.dart](https://github.com/AtomiCloud/diene.dart_e2e/blob/main/packages/diene_e2e/example/diene_e2e_example.dart).
The shipped example is exercised by `the shipped example runs to completion` in
[test/meta/example_test.dart](https://github.com/AtomiCloud/diene.dart_e2e/blob/main/packages/diene_e2e/test/meta/example_test.dart).

`package:diene_e2e/diene_e2e.dart` also re-exports the runtime API of all
seven family libraries, as 1.0.0 did.

Read the [package doc](https://github.com/AtomiCloud/diene.dart_e2e/blob/main/packages/diene_e2e/doc/diene_e2e.md) for what is bundled, when to import a
member helper directly, how to drive journeys, the deferred-login driver, the
differences from the Bun harness and the known limits of 1.0.
