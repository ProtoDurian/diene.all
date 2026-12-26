# diene_auth_engine

[![pub package](https://img.shields.io/pub/v/diene_auth_engine.svg)](https://pub.dev/packages/diene_auth_engine)
[![CI](https://github.com/AtomiCloud/diene.dart_auth_engine/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.dart_auth_engine/actions/workflows/ci.yaml)

The client-side auth engine for Flutter apps. It runs Logto sign-in, keeps
the token lifecycle, gets an access token per resource, onboards the user to
each backend on its own, redeems a deferred-login carrier, resumes the exact
protected route after login, and picks the home landscape from Doc B.

Every expected failure comes back as a `Result` holding an RFC 9457 `Problem`
from `package:diene_result` and `package:diene_problems`. JWT claims decide
everything: `GET /User/Me` is only called while a registration claim is absent.

## Installation

```sh
dart pub add diene_auth_engine
```

This package requires the Flutter SDK. Resolve dependencies in a Flutter project.

## Usage

```dart
import 'package:diene_auth_engine/diene_auth_engine.dart';

void main() {
  final ResourceKey api = ResourceKey(
    platform: 'lithium',
    landscape: 'lapras',
    service: 'api',
    resourceName: 'root',
  );
  print(api.mapKey); // lithium/lapras/api/root
  print(api.audience); // https://root.api.lithium.lapras.cluster.atomi.cloud
}
```

The resource identity follows `equality is by mapKey + domain` in
[test/unit/model_test.dart](https://github.com/AtomiCloud/diene.dart_auth_engine/blob/main/packages/diene_auth_engine/test/unit/model_test.dart).

Consumer tests can use `package:diene_auth_engine/test_helper.dart` for
`AuthFixtures`, fake providers and plain-throw `AuthExpect` assertions.

## What it covers

| Area               | Main types                                                                            |
| ------------------ | ------------------------------------------------------------------------------------- |
| Sign-in and tokens | `AuthProvider`, `LogtoAuthProvider`, `SessionController`, `TokenLifetimes`            |
| Per-resource token | `ResourceKey`, `IAuth`, `AuthCoordinator`, `ResourceToken`                            |
| Onboarding         | `RegisteredBackend`, `BackendRegistry`, `OnboardingMachine`, `MultiBackendOnboarding` |
| Claims             | `Claims`                                                                              |
| Deferred login     | `AppHandoffCarrier`, `DeferredLoginClient`, `HttpAppHandoffApi`                       |
| Home landscape     | `HomeClaimResolver`, `LandscapeSelectorClient`, `HttpLandscapeSelectorSource`         |
| Continuation       | `ReturnTo`, `SignInCoordinator`                                                       |
| Config block       | `AuthEngineConfig`, `AppHandoffConstants`                                             |

The full guide, including how this package compares with the Bun
`frontend-utils` edge-document client, is in
[`doc/diene_auth_engine.md`](https://github.com/AtomiCloud/diene.dart_auth_engine/blob/main/packages/diene_auth_engine/doc/diene_auth_engine.md).

## Flutter

This package needs the Flutter SDK: `logto_dart_sdk` 3 is a Flutter package and
the iOS clipboard reader uses `package:flutter/services.dart`. Run its tests
with `flutter test`.

## License

MIT.
