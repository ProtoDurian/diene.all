import { afterAll, beforeAll, describe, it, mock } from 'bun:test';
import should from 'should';
import { fakeJar, mockCookies, type FakeJar } from './fixtures/cookie-jar';
import { intConfig } from './fixtures/config';
import type { RootConfig } from '../../src/adapters/server-config';

// Integration: server auth assembly FAILS CLOSED. With no session cookie the
// retriever reports the unauthed wire state, and the SSR guard sends an
// unauthenticated request to sign-in carrying returnTo (path AND query). What a
// session cookie has to look like to count is in session.test.ts.

const SESSION_COOKIE = 'diene.auth.session';

let config: RootConfig;
let jar: FakeJar;

// Substituted repo modules are handed back in afterAll: mock.module is
// process-wide and permanent, and bun orders files by filesystem, not name.
const restores: (() => void)[] = [];

/**
 * Snapshot a repo module and return a restorer. `mock.module` is process-wide
 * and permanent, and bun orders test files by filesystem rather than name, so a
 * substituted module must be handed back or it breaks whichever spec runs next.
 * The specifier is resolved by the CALLER (mock.module is caller-relative).
 */
const captureReal = async (specifier: string, load: () => Promise<unknown>): Promise<() => void> => {
  const snapshot = { ...((await load()) as Record<string, unknown>) };
  return () => mock.module(specifier, () => snapshot);
};

beforeAll(async () => {
  restores.push(await captureReal('../../src/adapters/auth/server', () => import('../../src/adapters/auth/server')));
  restores.push(await captureReal('next/navigation', () => import('next/navigation')));
  jar = fakeJar();
  mockCookies(jar);
  config = await intConfig('base');
});

describe('serverAuth', () => {
  it('should assemble the provider, problem set, and retriever from config', async () => {
    // Arrange
    const { serverAuth } = await import('../../src/adapters/auth/server');

    // Act
    const assembled = await (await serverAuth(config, 'base')).serial();

    // Assert
    should(assembled[0]).equal('ok');
    if (assembled[0] !== 'ok') return;
    should(assembled[1].provider).be.ok();
    should(assembled[1].retriever).be.ok();
    should(assembled[1].problems.Unauthorized).be.ok();
  });

  it('should fail closed with the unauthed wire state when no session cookie exists', async () => {
    // Arrange — the shared jar carries no session cookie for this assertion.
    jar.delete(SESSION_COOKIE);
    const { serverAuth } = await import('../../src/adapters/auth/server');

    // Act
    const state = await (await serverAuth(config, 'base')).andThen(({ retriever }) => retriever.getClaims()).serial();

    // Assert — unauthed, never a claim payload.
    should(state[0]).equal('ok');
    if (state[0] !== 'ok') return;
    should(state[1].__kind).equal('unauthed');
    should(state[1].value.isAuthed).be.false();
  });
});

describe('requireSession', () => {
  it('should redirect an unauthenticated request to sign-in carrying returnTo with its query', async () => {
    // Arrange — next/navigation's redirect() throws a control-flow signal; capture the target.
    const { mock } = await import('bun:test');
    let redirected = '';
    mock.module('next/navigation', () => ({
      redirect: (target: string) => {
        redirected = target;
        throw new Error('NEXT_REDIRECT');
      },
    }));
    jar.delete(SESSION_COOKIE);
    const { requireSession } = await import('../../src/adapters/auth/guard');

    // Act
    const outcome = await requireSession('/reminders?filter=today').then(
      () => 'returned',
      (error: Error) => error.message,
    );

    // Assert — fail closed to login, and the whole returnTo survives.
    should(outcome).equal('NEXT_REDIRECT');
    should(redirected).startWith('/api/logto/sign-in');
    should(decodeURIComponent(redirected)).containEql('/reminders?filter=today');
  });

  it('should route a session whose claims omit the home landscape to pre-onboarding', async () => {
    // Arrange — a claims-bearing retriever is substituted for the cookie provider.
    const { mock } = await import('bun:test');
    const { authed } = await import('@atomicloud/diene.auth-engine');
    const { Ok } = await import('@atomicloud/diene.result');
    mock.module('../../src/adapters/auth/server', () => ({
      serverAuth: async () =>
        Ok({
          provider: {},
          problems: {},
          retriever: { getClaims: () => Ok(authed({ sub: 'user-1' })) },
        }),
    }));
    const { requireSession } = await import('../../src/adapters/auth/guard');

    // Act
    const session = await requireSession('/');

    // Assert
    should(session.claims.sub).equal('user-1');
    should(session.home).deepEqual({ phase: 'pre-onboarding' });
  });

  it('should route a session carrying the home landscape claim to its home landscape', async () => {
    // Arrange
    const { mock } = await import('bun:test');
    const { authed } = await import('@atomicloud/diene.auth-engine');
    const { Ok } = await import('@atomicloud/diene.result');
    mock.module('../../src/adapters/auth/server', () => ({
      serverAuth: async () =>
        Ok({
          provider: {},
          problems: {},
          retriever: { getClaims: () => Ok(authed({ sub: 'user-2', home_landscape: 'lapras' })) },
        }),
    }));
    const { requireSession } = await import('../../src/adapters/auth/guard');

    // Act
    const session = await requireSession('/');

    // Assert
    should(session.home).deepEqual({ phase: 'home', landscape: 'lapras' });
  });
});

describe('pkce', () => {
  it('should mint distinct base64url tokens with no padding', async () => {
    // Arrange
    const { randomToken } = await import('../../src/adapters/auth/pkce');

    // Act
    const first = randomToken();
    const second = randomToken();

    // Assert
    should(first).not.equal(second);
    should(first).match(/^[A-Za-z0-9_-]+$/);
  });

  it('should derive the S256 challenge for a known verifier', async () => {
    // Arrange — RFC 7636 appendix B vector.
    const { codeChallengeS256 } = await import('../../src/adapters/auth/pkce');
    const verifier = 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';

    // Act
    const challenge = await codeChallengeS256(verifier);

    // Assert
    should(challenge).equal('E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM');
  });
});

afterAll(() => {
  for (const restore of restores) restore();
});
