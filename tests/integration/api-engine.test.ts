import { afterAll, beforeAll, describe, it } from 'bun:test';
import should from 'should';
import { YamlConfigSource, loadConfig } from '@atomicloud/diene.config';
import { createClientAuthCache, ClientAuthStateRetriever } from '@atomicloud/diene.auth-engine';
import { buildTokenSet } from '@atomicloud/diene.auth-engine/test-helper';
import { configRegistry } from '../../src/config';
import { backendBindings } from '../../src/adapters/external/core';
import { buildApiEngine } from '../../src/adapters/external/engine';
import type { RootConfig } from '../../src/adapters/server-config';

// Integration: the registration point composes real api-engine bindings from
// config, and the engine resolves Result-mapped clients per coordinate.

let server: ReturnType<typeof Bun.serve>;
let config: RootConfig;
/** What the fixture backend was asked, in order. */
const received: { method: string; path: string; authorization: string | null; body: string }[] = [];

/** A retriever whose auth-state endpoint always answers `state`. */
const retrieverFor = (state: unknown): ClientAuthStateRetriever =>
  new ClientAuthStateRetriever({ cache: createClientAuthCache(), fetch: async () => Response.json(['ok', state]) });

const retriever = retrieverFor({ __kind: 'unauthed', value: { isAuthed: false } });

/** Resolve the fixture backend's client through the engine, as a caller does. */
const fixtureClient = async (auth: ClientAuthStateRetriever) => {
  const engine = await buildApiEngine(config, 'base', auth).serial();
  if (engine[0] !== 'ok') throw new Error('the engine did not build');
  const client = await engine[1]
    .resolve<{ request: (path: string, init?: RequestInit) => Promise<Response> }>({
      landscape: 'base',
      platform: 'diene',
      service: 'fixture',
      module: 'api',
    })
    .serial();
  if (client[0] !== 'ok') throw new Error('the backend did not resolve');
  return client[1];
};

beforeAll(async () => {
  server = Bun.serve({
    port: 0,
    fetch: async request => {
      const url = new URL(request.url);
      received.push({
        method: request.method,
        path: `${url.pathname}${url.search}`,
        authorization: request.headers.get('authorization'),
        body: await request.text(),
      });
      if (url.pathname === '/ping') return Response.json({ pong: true });
      return new Response('not found', { status: 404 });
    },
  });

  const dir = `${import.meta.dir}/fixtures/config`;
  await Bun.write(
    `${dir}/config.yaml`,
    (await Bun.file(`${import.meta.dir}/../../config/config.yaml`).text()).replace(
      'backends: {}',
      `backends:
  fixture:
    baseUrl: http://127.0.0.1:${server.port}
    platform: diene
    service: fixture
    module: api`,
    ),
  );
  config = (await loadConfig(new YamlConfigSource({ dir }), configRegistry, {
    prefix: 'ATOMI_',
    landscape: 'base',
  })) as RootConfig;
});

afterAll(() => {
  server.stop(true);
});

describe('backendBindings', () => {
  it('should derive one binding per configured backend with the LPSM coordinate', () => {
    // Arrange

    // Act
    const bindings = backendBindings(config, 'base', retriever);

    // Assert
    should(bindings.length).equal(1);
    should(bindings[0]?.coordinate).deepEqual({
      landscape: 'base',
      platform: 'diene',
      service: 'fixture',
      module: 'api',
    });
    should(bindings[0]?.resource.resourceName).equal('fixture');
    should(bindings[0]?.retry).equal('opaque-network-once');
  });
});

describe('buildApiEngine', () => {
  it('should resolve the configured backend and list its coordinate', async () => {
    // Arrange

    // Act
    const listed = await buildApiEngine(config, 'base', retriever)
      .map(engine => engine.list())
      .serial();

    // Assert
    should(listed[0]).equal('ok');
    if (listed[0] === 'ok') {
      should(listed[1].length).equal(1);
      should(listed[1][0]?.key).equal('base/diene/fixture/api');
      should(listed[1][0]?.baseUrl).startWith('http://127.0.0.1:');
    }
  });

  it('should reach the configured backend with the token of its own resource', async () => {
    // Arrange — a signed-in session with tokens for two resources.
    const exp = 4_102_444_800; // 2100: never due for a refresh
    const tokens = buildTokenSet({
      idTokenClaims: { sub: 'user-1', exp },
      accessTokenClaims: {
        'diene/base/other/other': { aud: 'other', exp },
        'diene/base/fixture/fixture': { aud: 'fixture', exp },
      },
    });
    const client = await fixtureClient(retrieverFor({ __kind: 'authed', value: { isAuthed: true, data: tokens } }));
    received.length = 0;

    // Act
    const answer = await client.request('/ping?from=test', { method: 'POST', body: 'hello' }).serial();

    // Assert — path, method and body arrive, and the token is this backend's.
    should(answer).deepEqual(['ok', { pong: true }]);
    should(received).deepEqual([
      {
        method: 'POST',
        path: '/ping?from=test',
        authorization: `Bearer ${tokens.accessTokens['diene/base/fixture/fixture']}`,
        body: 'hello',
      },
    ]);
  });

  it('should not send a request at all when nobody is signed in', async () => {
    // Arrange
    const client = await fixtureClient(retriever);
    received.length = 0;

    // Act
    const answer = await client.request('/ping').serial();

    // Assert — fail closed: refused here, not by the backend.
    should(answer[0]).equal('err');
    if (answer[0] !== 'err') return;
    should(answer[1].detail).match(/No access token is available for resource diene\/base\/fixture\/fixture/);
    should(received).deepEqual([]);
  });
});
