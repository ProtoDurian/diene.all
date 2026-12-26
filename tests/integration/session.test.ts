import { afterAll, beforeAll, beforeEach, describe, it, mock } from 'bun:test';
import { createAuthRefreshFailed, registerAuthProblems, type AuthProblems } from '@atomicloud/diene.auth-engine';
import { buildUnsignedJwt } from '@atomicloud/diene.auth-engine/test-helper';
import { Temporal } from '@js-temporal/polyfill';
import { EncryptJWT } from 'jose';
import should from 'should';
import { buildProblemRegistry } from '../../src/adapters/problem-reporter/registry';
import type { RootConfig } from '../../src/adapters/server-config';
import { intConfig } from './fixtures/config';
import { fakeJar, mockCookies, type FakeJar } from './fixtures/cookie-jar';
import { fakeLoginServer, signingKeyPair, type FakeLoginServer } from './fixtures/login-server';

// Integration: who counts as signed in, and what signing out does. The real
// adapters and routes run against a login server that signs real tokens.

const SESSION_COOKIE = 'diene.auth.session';
const APP_ID = 'app-under-test';
const APP_SECRET = 'secret-of-the-app-under-test';
const SITE = 'https://site.test';
const REFRESH_TOKEN = 'refresh-token-7';
const BACKEND = 'https://api.test';

let jar: FakeJar;
let config: RootConfig;
let settings: Record<string, unknown>;
let problems: AuthProblems;
let loginServer: FakeLoginServer;

// mock.module is process-wide and permanent: hand the real modules back.
const restores: (() => void)[] = [];
const captureReal = async (specifier: string, load: () => Promise<unknown>): Promise<() => void> => {
  const snapshot = { ...((await load()) as Record<string, unknown>) };
  return () => mock.module(specifier, () => snapshot);
};

const storage = async (appSecret = APP_SECRET, into = jar) => {
  const { cookieTokenStorage } = await import('../../src/adapters/auth/session');
  return cookieTokenStorage({ jar: into as never, appSecret, secure: true, problems });
};

/** Write a session cookie the way the server does; a test then changes one thing about it. */
const signIn = async (idToken: string | undefined, appSecret = APP_SECRET): Promise<string> => {
  loginServer.sessions.add(REFRESH_TOKEN);
  const session = { refreshToken: REFRESH_TOKEN, accessTokens: {}, ...(idToken === undefined ? {} : { idToken }) };
  await (await storage(appSecret)).set(session).unwrap();
  return jar.get(SESSION_COOKIE)?.value ?? '';
};

const assemble = async () => {
  const { serverAuth } = await import('../../src/adapters/auth/server');
  return (await serverAuth(config, 'lapras')).unwrap();
};

/** The user the server believes in, or 'nobody'. */
const signedInUser = async (): Promise<string> => {
  const state = await (await assemble()).retriever.getClaims().unwrap();
  return state.value.isAuthed ? `user ${state.value.data['sub']}` : 'nobody';
};

const visit = async (action: string, query = ''): Promise<Response> => {
  const { GET } = await import('../../src/app/api/logto/[action]/route');
  return GET(new Request(`${SITE}/api/logto/${action}${query}`), { params: Promise.resolve({ action }) });
};

beforeAll(async () => {
  restores.push(
    await captureReal('../../src/adapters/server-config', () => import('../../src/adapters/server-config')),
  );
  loginServer = await fakeLoginServer(APP_ID, APP_SECRET);
  const real = await intConfig('base');
  const changed: Record<string, unknown> = {
    auth: {
      ...real.get('auth'),
      logto: { ...real.get('auth').logto, endpoint: loginServer.endpoint, appId: APP_ID, appSecret: APP_SECRET },
    },
    seo: { ...real.get('seo'), baseUrl: SITE },
    backends: { api: { baseUrl: BACKEND, platform: 'diene', service: 'dotnet-api', module: 'api' } },
  };
  settings = changed;
  config = { get: (block: string) => changed[block] ?? real.get(block as never) } as unknown as RootConfig;
  mock.module('../../src/adapters/server-config', () => ({
    serverLandscape: () => 'lapras',
    serverConfig: async () => config,
  }));
  problems = await buildProblemRegistry(real.get('app'), real.get('seo'), 'lapras')
    .andThen(({ registry }) => registerAuthProblems(registry))
    .unwrap();
});

beforeEach(() => {
  jar = fakeJar();
  mockCookies(jar);
  loginServer.sessions.clear();
  loginServer.asked.length = 0;
  loginServer.failing.clear();
});

afterAll(() => {
  for (const restore of restores) restore();
  loginServer.stop();
});

describe('the session cookie', () => {
  it('should give back the session it stored, with times as times', async () => {
    // Arrange
    const session = {
      refreshToken: REFRESH_TOKEN,
      idToken: 'id-token',
      accessTokens: { [BACKEND]: { token: 'access', expiresAt: Temporal.Instant.from('2030-01-01T00:00:00Z') } },
    };

    // Act
    await (await storage()).set(session).unwrap();
    const read = await (await storage()).get().unwrap();

    // Assert
    should(read?.accessTokens[BACKEND]?.expiresAt).be.instanceOf(Temporal.Instant);
    should(JSON.stringify(read)).equal(JSON.stringify(session));
  });

  it('should show nothing of the tokens to whoever holds the cookie', async () => {
    // Act
    const cookie = await signIn('id-token-in-clear');

    // Assert
    const readable = cookie.split('.').map(part => Buffer.from(part, 'base64url').toString('latin1'));
    should([cookie, ...readable].join('\n')).not.match(/refresh-token-7|id-token-in-clear|accessTokens/);
  });

  const past = Math.floor(Date.now() / 1_000) - 60;
  const refused: { label: string; cookie: () => Promise<string> }[] = [
    { label: 'an empty value', cookie: async () => '' },
    { label: 'text that is no session', cookie: async () => '{not json' },
    { label: 'a session written by hand', cookie: async () => JSON.stringify({ refreshToken: 'x', accessTokens: {} }) },
    { label: 'a changed character', cookie: async () => changedCharacter(await signIn('id-token')) },
    { label: 'a session sealed with another secret', cookie: () => signIn('id-token', 'another-secret') },
    { label: 'a sealed session that is over', cookie: () => sealByHand({ exp: past, session: anySession }) },
    { label: 'a sealed session without an end', cookie: () => sealByHand({ session: anySession }) },
    {
      label: 'a sealed value of another shape',
      cookie: () => sealByHand({ exp: -past, session: { accessTokens: 1 } }),
    },
  ];
  it.each(refused)('should read $label as no session', async ({ cookie }) => {
    // Arrange
    const value = await cookie();
    jar.set(SESSION_COOKIE, value);

    // Act
    const read = await (await storage()).get().unwrap();

    // Assert
    should(read).equal(undefined);
  });

  it('should leave out the access tokens when they do not fit into a cookie', async () => {
    // Arrange
    const expiresAt = Temporal.Instant.from('2030-01-01T00:00:00Z');
    const accessTokens = { [BACKEND]: { token: 'a'.repeat(4_000), expiresAt } };

    // Act
    await (await storage()).set({ refreshToken: REFRESH_TOKEN, idToken: 'id-token', accessTokens }).unwrap();
    const read = await (await storage()).get().unwrap();

    // Assert
    should(read).deepEqual({ refreshToken: REFRESH_TOKEN, idToken: 'id-token', accessTokens: {} });
    should(jar.get(SESSION_COOKIE)?.value.length).be.below(3_900);
  });

  it('should say so when a session does not fit at all, and keep the cookie it had', async () => {
    // Arrange
    const before = await signIn('id-token');
    const tooLong = { refreshToken: REFRESH_TOKEN, idToken: 'i'.repeat(4_000), accessTokens: {} };

    // Act
    const problem = await (await storage()).set(tooLong).unwrapErr();

    // Assert
    should(problem.type).equal(createAuthRefreshFailed(problems).type);
    should(problem.detail).match(/more than a cookie can hold/);
    should(jar.get(SESSION_COOKIE)?.value).equal(before);
  });
});

describe('who is signed in', () => {
  it('should believe an id token that the login server signed for this app', async () => {
    // Arrange
    await signIn(await loginServer.idToken({ sub: 'user-9' }));

    // Act + Assert
    should(await signedInUser()).equal('user user-9');
  });

  const hour = 3_600;
  const now = Math.floor(Date.now() / 1_000);
  const refused: { label: string; idToken: () => Promise<string | undefined> }[] = [
    { label: 'there is no id token', idToken: async () => undefined },
    {
      label: 'the id token has no signature',
      idToken: async () => buildUnsignedJwt({ sub: 'user-7', exp: now + hour }),
    },
    {
      label: 'somebody else signed the id token',
      idToken: async () => loginServer.idToken({}, (await signingKeyPair()).privateKey),
    },
    { label: 'the id token has expired', idToken: () => loginServer.idToken({ exp: now - 1 }) },
    { label: 'the id token never ends', idToken: () => loginServer.idToken({ exp: undefined }) },
    { label: 'the id token is for another app', idToken: () => loginServer.idToken({ aud: 'another-app' }) },
    { label: 'another server issued the id token', idToken: () => loginServer.idToken({ iss: 'https://other.test' }) },
    { label: 'the id token names nobody', idToken: () => loginServer.idToken({ sub: undefined }) },
  ];
  it.each(refused)('should believe nobody when $label', async ({ idToken }) => {
    // Arrange
    await signIn(await idToken());

    // Act + Assert
    should(await signedInUser()).equal('nobody');
  });

  it('should believe nobody when the login server no longer knows the session', async () => {
    // Arrange
    await signIn(await loginServer.idToken());
    loginServer.sessions.clear();

    // Act + Assert
    should(await signedInUser()).equal('nobody');
  });

  it('should answer with an error, not with a user, when the login server does not answer properly', async () => {
    // Arrange
    await signIn(await loginServer.idToken());
    loginServer.failing.set('/token/introspection', 500);

    // Act
    const state = await (await assemble()).retriever.getClaims().serial();

    // Assert
    should(state[0]).equal('err');
  });

  it('should renew an expired id token in place while the session stands', async () => {
    // Arrange
    await signIn(await loginServer.idToken({ exp: now - 1 }));

    // Act
    await (await assemble()).retriever.forceTokenSet().unwrap();

    // Assert
    should(await signedInUser()).equal('user user-7');
  });

  it('should use a stored access token again in the next request', async () => {
    // Arrange
    await signIn(await loginServer.idToken());
    const tokensOfARequest = async () => {
      const state = await (await assemble()).retriever.getTokenSet().unwrap();
      return state.value.isAuthed ? state.value.data.accessTokens : undefined;
    };

    // Act
    const first = await tokensOfARequest();
    const second = await tokensOfARequest();

    // Assert
    should(first).deepEqual({ 'diene/lapras/dotnet-api/api': `access-for-${BACKEND}` });
    should(second).deepEqual(first);
    const exchanges = loginServer.asked.filter(({ path }) => path === '/token');
    should(exchanges.length).equal(1);
    should(exchanges[0]?.form.get('resource')).equal(BACKEND);
  });

  it('should stay signed in and reach every backend when their tokens are too many for a cookie', async () => {
    // Arrange — five backends, access tokens as long as the login server signs them.
    const names = ['one', 'two', 'three', 'four', 'five'];
    const one = settings['backends'];
    settings['backends'] = Object.fromEntries(
      names.map(name => [
        name,
        { baseUrl: `https://${name}.test/${'x'.repeat(700)}`, platform: 'diene', service: name, module: 'api' },
      ]),
    );
    await signIn(await loginServer.idToken({ sub: 'user-9', name: 'n'.repeat(300) }));

    // Act
    const state = await (await assemble()).retriever.getTokenSet().unwrap();
    settings['backends'] = one;

    // Assert
    const reached = state.value.isAuthed ? Object.keys(state.value.data.accessTokens) : [];
    should(reached).deepEqual(names.map(name => `diene/lapras/${name}/${name}`));
    should(jar.get(SESSION_COOKIE)?.value.length).be.below(3_900);
    should(await signedInUser()).equal('user user-7');
  });

  it('should open nothing for a cookie sealed with the public sample secret', async () => {
    // Arrange — an app that was never given its own secret; the login server knows another one.
    const auth = settings['auth'] as { logto: Record<string, unknown> };
    const sample = (await intConfig('base')).get('auth').logto.appSecret;
    settings['auth'] = { ...auth, logto: { ...auth.logto, appSecret: sample } };
    await signIn(await loginServer.idToken(), sample);

    // Act
    const state = await (await assemble()).retriever.getClaims().serial();
    settings['auth'] = auth;

    // Assert
    should(state[0]).equal('err');
  });
});

describe('the routes behind the session', () => {
  const answers = async (): Promise<Record<string, unknown>> => {
    const { GET } = await import('../../src/app/api/auth/[action]/route');
    const { POST } = await import('../../src/app/api/onboarding/sync/route');
    const ask = async (action: string): Promise<unknown> => {
      const response = await GET(new Request(SITE), { params: Promise.resolve({ action }) });
      const [kind, state] = (await response.json()) as [string, { value: { isAuthed: boolean } }];
      return [response.status, kind, state.value?.isAuthed];
    };
    const body = JSON.stringify({ landscape: 'lapras' });
    const sync = await POST(new Request(SITE, { method: 'POST', body }));
    return { claims: await ask('claims'), user: await ask('user'), tokens: await ask('tokens'), sync: sync.status };
  };
  const nobody = { claims: [200, 'ok', false], user: [200, 'ok', false], tokens: [200, 'ok', false], sync: 401 };
  const user = { claims: [200, 'ok', true], user: [200, 'ok', true], tokens: [200, 'ok', true], sync: 200 };

  it('should answer a signed-in user', async () => {
    // Arrange
    await signIn(await loginServer.idToken());

    // Act + Assert
    should(await answers()).deepEqual(user);
  });

  const refused: { label: string; spoil: (cookie: string) => Promise<string> }[] = [
    { label: 'is empty', spoil: async () => '' },
    { label: 'is an empty object', spoil: async () => '{}' },
    {
      label: 'was written by hand',
      spoil: async () =>
        JSON.stringify({ refreshToken: REFRESH_TOKEN, idToken: await loginServer.idToken(), accessTokens: {} }),
    },
    { label: 'has one changed character', spoil: async cookie => changedCharacter(cookie) },
    {
      label: 'was sealed with another secret',
      spoil: async () => signIn(await loginServer.idToken(), 'another-secret'),
    },
  ];
  it.each(refused)('should answer nobody, and no server error, when the cookie $label', async ({ spoil }) => {
    // Arrange
    jar.set(SESSION_COOKIE, await spoil(await signIn(await loginServer.idToken())));

    // Act + Assert
    should(await answers()).deepEqual(nobody);
  });
});

describe('the start of a sign-in', () => {
  it('should ask the login server for every backend the app uses', async () => {
    // Act
    const response = await visit('sign-in', '?returnTo=/profile');

    // Assert
    const asked = new URL(response.headers.get('location') ?? '').searchParams;
    should(response.status).equal(302);
    should(asked.getAll('resource')).deepEqual([BACKEND]);
  });
});

describe('the sign-in callback', () => {
  const comeBack = async (): Promise<Response> => {
    jar.set('diene.auth.state', 'state');
    jar.set('diene.auth.pkce', 'verifier');
    jar.set('diene.auth.return', '/profile?tab=1');
    return visit('callback', '?state=state&code=code');
  };

  it('should open the page the user wanted once the new session is verified', async () => {
    // Act
    const response = await comeBack();

    // Assert
    should(response.status).equal(302);
    should(response.headers.get('location')).equal(`${SITE}/profile?tab=1`);
    should(await signedInUser()).equal('user user-7');
  });

  it('should stop with an error instead of going round in circles when it cannot be verified', async () => {
    // Arrange
    loginServer.failing.set('/token/introspection', 403);

    // Act
    const response = await comeBack();

    // Assert — no redirect, and the unverified session is gone on both sides.
    should(response.status).equal(502);
    should(jar.get(SESSION_COOKIE)).equal(undefined);
    should(loginServer.sessions.size).equal(0);
  });
});

describe('the attributes of the cookies', () => {
  const sites = [
    { label: 'a site on https', baseUrl: SITE, secure: true },
    { label: 'a site on http, as on a developer machine', baseUrl: 'http://site.test', secure: false },
  ];
  it.each(sites)('should keep them from scripts and other sites on $label', async ({ baseUrl, secure }) => {
    // Arrange
    const seo = settings['seo'] as Record<string, unknown>;
    settings['seo'] = { ...seo, baseUrl };

    // Act — one whole sign-in sets every cookie there is.
    const start = await visit('sign-in', '?returnTo=/profile');
    const state = new URL(start.headers.get('location') ?? '').searchParams.get('state');
    const end = await visit('callback', `?state=${state}&code=code`);
    settings['seo'] = seo;

    // Assert
    const kept = { httpOnly: true, sameSite: 'lax', secure, path: '/' };
    const short = { ...kept, maxAge: 600 };
    should(end.status).equal(302);
    should(Object.fromEntries(jar.attributes)).deepEqual({
      'diene.auth.pkce': short,
      'diene.auth.state': short,
      'diene.auth.return': short,
      [SESSION_COOKIE]: { ...kept, maxAge: 14 * 24 * 3_600 },
    });
  });
});

describe('signing out', () => {
  it('should end the session here and at the login server', async () => {
    // Arrange
    const cookie = await signIn(await loginServer.idToken());
    should(await signedInUser()).equal('user user-7');

    // Act
    const response = await visit('sign-out');

    // Assert — the browser goes on to end the login server's own session.
    const next = new URL(response.headers.get('location') ?? '');
    should(response.status).equal(302);
    should(next.origin + next.pathname).equal(`${loginServer.issuer}/session/end`);
    should(next.searchParams.get('client_id')).equal(APP_ID);
    should(next.searchParams.get('post_logout_redirect_uri')).equal(`${SITE}/`);
    should(jar.get(SESSION_COOKIE)).equal(undefined);

    // A copy of the cookie is worth nothing afterwards, neither to read nor to renew.
    jar.set(SESSION_COOKIE, cookie);
    should(await signedInUser()).equal('nobody');
    should((await (await assemble()).retriever.forceTokenSet().serial())[0]).equal('err');
  });

  it('should drop the cookie and say so when the login server does not confirm', async () => {
    // Arrange
    await signIn(await loginServer.idToken());
    loginServer.failing.set('/token/revocation', 503);

    // Act
    const response = await visit('sign-out');

    // Assert
    should(response.status).equal(502);
    should(jar.get(SESSION_COOKIE)).equal(undefined);
  });

  it('should send somebody without a session to the login server all the same', async () => {
    // Act
    const response = await visit('sign-out');

    // Assert
    should(response.status).equal(302);
    should(loginServer.asked.length).equal(0);
  });
});

/** The same cookie with one character of its content changed. */
function changedCharacter(cookie: string): string {
  return cookie.replace(/.(?=.{40}$)/, found => (found === 'A' ? 'B' : 'A'));
}

const anySession = { refreshToken: REFRESH_TOKEN, accessTokens: {} };

/** Seal a payload with the server's own key, taken from what the storage itself wrote. */
async function sealByHand(payload: Readonly<Record<string, unknown>>): Promise<string> {
  const bytes = new TextEncoder();
  const secret = await crypto.subtle.importKey('raw', bytes.encode(APP_SECRET), 'HKDF', false, ['deriveKey']);
  const key = await crypto.subtle.deriveKey(
    { name: 'HKDF', hash: 'SHA-256', salt: new Uint8Array(), info: bytes.encode(SESSION_COOKIE) },
    secret,
    { name: 'AES-GCM', length: 256 },
    false,
    ['encrypt'],
  );
  return new EncryptJWT({ ...payload }).setProtectedHeader({ alg: 'dir', enc: 'A256GCM' }).encrypt(key);
}
