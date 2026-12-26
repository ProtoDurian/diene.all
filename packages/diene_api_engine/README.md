# diene_api_engine

[![pub package](https://img.shields.io/pub/v/diene_api_engine.svg)](https://pub.dev/packages/diene_api_engine)
[![CI](https://github.com/AtomiCloud/diene.dart_api_engine/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.dart_api_engine/actions/workflows/ci.yaml)

The backend-client engine for Diene Flutter apps:

- wraps generated OpenAPI SDK calls and raw JSON calls into `Result<T>` with a
  `Problem` error, so ordinary failures never throw;
- registers many backends in one client tree, each with its own host and its
  own auth token (through `diene_auth_engine`'s `IAuth`);
- retries once on a network failure, with no failover on the normal path;
- runs a dormant, disk-cached rescue router that finds another address for the
  same backend in the same landscape after a hard failure;
- owns and exports its config block schema.

## Installation

```sh
dart pub add diene_api_engine
```

This package requires the Flutter SDK. Resolve dependencies in a Flutter project.

## Usage

```dart
import 'package:diene_api_engine/diene_api_engine.dart';

void main() {
  final Result<int> result = toResult<int>(
    const Received(HttpResponse(status: 200, body: '{"count":42}')),
    decode: (Map<String, Object?> json) => json['count']! as int,
  );
  print(result.unwrap()); // 42
}
```

This example matches `2xx JSON → Ok(decoded)` in
[test/unit/bridge_test.dart](https://github.com/AtomiCloud/diene.dart_api_engine/blob/main/packages/diene_api_engine/test/unit/bridge_test.dart).

Tests can use `package:diene_api_engine/test_helper.dart`: fake backends, fake
per-backend auth, response fixtures and plain-throw assertions, with no test
framework dependency.

Read the [package doc](https://github.com/AtomiCloud/diene.dart_api_engine/blob/main/packages/diene_api_engine/doc/diene_api_engine.md) for the full guide: response
classification, the rescue steps, the config block, differences from the Bun
engine and the known limits of 1.0.
