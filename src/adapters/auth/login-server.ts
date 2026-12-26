import 'server-only';

import { ContentType, generateSignOutUri, revoke, type Requester } from '@logto/js';
import { createRemoteJWKSet, jwtVerify } from 'jose';

/** The questions only the login server can answer about a session. */
export interface LoginServer {
  /** Whether the refresh token still stands: not revoked, not used up, not expired. */
  readonly knowsSession: (refreshToken: string) => Promise<boolean>;
  /** Whether the login server signed this id token for this app, and it has not expired. */
  readonly signedIdToken: (idToken: string) => Promise<boolean>;
  /** End the grant behind a refresh token. */
  readonly revokeSession: (refreshToken: string) => Promise<void>;
  /** Where the browser goes to end the login server's own session. */
  readonly signOutUrl: (returnTo: URL) => string;
}

export interface LoginServerOptions {
  readonly endpoint: string;
  readonly appId: string;
  readonly appSecret: string;
}

/** A page must not hang on a login server that does not answer. */
const ANSWER_WITHIN_MS = 5_000;

// The signing keys are public and the same for every request; jose refetches
// them when they are old or when a token names an unknown one.
const signingKeys = new Map<string, ReturnType<typeof createRemoteJWKSet>>();

const signingKeysOf = (issuer: string): ReturnType<typeof createRemoteJWKSet> => {
  const known = signingKeys.get(issuer) ?? createRemoteJWKSet(new URL(`${issuer}/jwks`));
  signingKeys.set(issuer, known);
  return known;
};

export const createLoginServer = ({ endpoint, appId, appSecret }: LoginServerOptions): LoginServer => {
  const issuer = `${endpoint.replace(/\/+$/, '')}/oidc`;

  /** Authenticate as the app, the way the auth-engine does it: the secret in the form body. */
  const requester: Requester = async <T>(...[input, init]: Parameters<typeof fetch>): Promise<T> => {
    const form = new URLSearchParams(typeof init?.body === 'string' ? init.body : undefined);
    form.set('client_secret', appSecret);
    const response = await fetch(input, {
      ...init,
      body: form.toString(),
      signal: AbortSignal.timeout(ANSWER_WITHIN_MS),
    });
    if (!response.ok) throw new Error(`The login server answered ${response.status}.`);
    const text = await response.text();
    return (text === '' ? undefined : JSON.parse(text)) as T;
  };

  return {
    knowsSession: async refreshToken => {
      const answer = await requester<{ readonly active?: unknown }>(`${issuer}/token/introspection`, {
        method: 'POST',
        headers: ContentType.formUrlEncoded,
        body: new URLSearchParams({
          client_id: appId,
          token: refreshToken,
          token_type_hint: 'refresh_token',
        }).toString(),
      });
      return answer.active === true;
    },
    signedIdToken: idToken =>
      jwtVerify(idToken, signingKeysOf(issuer), {
        issuer,
        audience: appId,
        requiredClaims: ['sub', 'exp'],
      }).then(
        () => true,
        () => false,
      ),
    revokeSession: async refreshToken => {
      await revoke(`${issuer}/token/revocation`, appId, refreshToken, requester);
    },
    signOutUrl: returnTo =>
      generateSignOutUri({
        endSessionEndpoint: `${issuer}/session/end`,
        clientId: appId,
        postLogoutRedirectUri: returnTo.toString(),
      }),
  };
};
