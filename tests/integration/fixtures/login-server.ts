import { SignJWT, exportJWK, generateKeyPair } from 'jose';

/**
 * A login server for the int tier: it signs id tokens with a key it publishes,
 * remembers which refresh tokens stand, and records what it was asked. The
 * paths and answers follow Logto's OIDC endpoints.
 */
export interface FakeLoginServer {
  readonly endpoint: string;
  readonly issuer: string;
  /** An id token for `sub`, signed by this server unless a claim or key says otherwise. */
  readonly idToken: (claims?: Readonly<Record<string, unknown>>, signer?: CryptoKey) => Promise<string>;
  /** Refresh tokens that stand. */
  readonly sessions: Set<string>;
  /** Every form this server received, by path below the issuer. */
  readonly asked: { readonly path: string; readonly form: URLSearchParams }[];
  /** Answer the next requests to a path with this status instead. */
  readonly failing: Map<string, number>;
  readonly stop: () => void;
}

const KEY_ID = 'signing-key';
const HOUR = 3_600;

export const signingKeyPair = async (): Promise<CryptoKeyPair> => generateKeyPair('ES384', { extractable: true });

export const fakeLoginServer = async (appId: string, appSecret: string): Promise<FakeLoginServer> => {
  const own = await signingKeyPair();
  const jwk = { ...(await exportJWK(own.publicKey)), kid: KEY_ID, use: 'sig', alg: 'ES384' };
  const sessions = new Set<string>();
  const asked: { path: string; form: URLSearchParams }[] = [];
  const failing = new Map<string, number>();

  const server = Bun.serve({
    port: 0,
    fetch: async request => {
      const path = new URL(request.url).pathname.replace('/oidc', '');
      if (path === '/jwks') return Response.json({ keys: [jwk] });
      const form = new URLSearchParams(await request.text());
      asked.push({ path, form });
      const failure = failing.get(path);
      if (failure !== undefined) return Response.json({ error: 'server_error' }, { status: failure });
      if (form.get('client_id') !== appId || form.get('client_secret') !== appSecret) {
        return Response.json({ error: 'invalid_client' }, { status: 401 });
      }
      const token = form.get('token') ?? '';
      if (path === '/token/introspection') return Response.json({ active: sessions.has(token) });
      if (path === '/token/revocation') {
        sessions.delete(token);
        return new Response(null, { status: 200 });
      }
      const refreshing = form.get('grant_type') === 'refresh_token';
      if (refreshing && !sessions.has(form.get('refresh_token') ?? '')) {
        return Response.json({ error: 'invalid_grant' }, { status: 400 });
      }
      const refreshToken = refreshing ? (form.get('refresh_token') ?? '') : `refresh-${form.get('code')}`;
      sessions.add(refreshToken);
      return Response.json({
        access_token: `access-for-${form.get('resource')}`,
        refresh_token: refreshToken,
        id_token: await idToken(),
        expires_in: HOUR,
        token_type: 'Bearer',
      });
    },
  });
  const endpoint = `http://127.0.0.1:${server.port}`;
  const issuer = `${endpoint}/oidc`;

  const idToken: FakeLoginServer['idToken'] = async (claims = {}, signer = own.privateKey) => {
    const now = Math.floor(Date.now() / 1_000);
    return new SignJWT({ sub: 'user-7', iss: issuer, aud: appId, iat: now, exp: now + HOUR, ...claims })
      .setProtectedHeader({ alg: 'ES384', kid: KEY_ID })
      .sign(signer);
  };

  return { endpoint, issuer, idToken, sessions, asked, failing, stop: () => server.stop(true) };
};
