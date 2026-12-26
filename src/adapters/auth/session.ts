import 'server-only';

import {
  createAuthRefreshFailed,
  type AuthProblems,
  type LogtoTokenSession,
  type LogtoTokenStorage,
} from '@atomicloud/diene.auth-engine';
import type { Problem } from '@atomicloud/diene.problems';
import { Err, Ok, Res, type Result } from '@atomicloud/diene.result';
import { Temporal } from '@js-temporal/polyfill';
import { EncryptJWT, jwtDecrypt } from 'jose';
import type { cookies } from 'next/headers';
import { z } from 'zod';

const SESSION_COOKIE = 'diene.auth.session';

/** Refresh lifetime bounds the session: 14 days rotating (ARCHITECTURE §5). */
const SESSION_SECONDS = 14 * 24 * 60 * 60;

/** Browsers silently drop a cookie over 4096 bytes, its name and attributes included. */
const MAX_SEALED_LENGTH = 3_900;

/** Times are text inside the cookie and Temporal instants outside of it. */
const instant = z.codec(z.string(), z.instanceof(Temporal.Instant), {
  decode: text => Temporal.Instant.from(text),
  encode: time => time.toString(),
});

const sessionSchema = z.object({
  refreshToken: z.string(),
  idToken: z.string().optional(),
  accessTokens: z.record(z.string(), z.object({ token: z.string(), expiresAt: instant })),
});

/**
 * The sealing key is derived from the app secret (HKDF). There is no second
 * secret to deploy, and a landscape that forgot to set its own app secret
 * cannot sign anybody in at all.
 */
const sealingKey = async (appSecret: string): Promise<CryptoKey> => {
  const bytes = new TextEncoder();
  const secret = await crypto.subtle.importKey('raw', bytes.encode(appSecret), 'HKDF', false, ['deriveKey']);
  return crypto.subtle.deriveKey(
    { name: 'HKDF', hash: 'SHA-256', salt: new Uint8Array(), info: bytes.encode(SESSION_COOKIE) },
    secret,
    { name: 'AES-GCM', length: 256 },
    false,
    ['encrypt', 'decrypt'],
  );
};

const seal = async (session: LogtoTokenSession, appSecret: string): Promise<string> =>
  new EncryptJWT({ session: sessionSchema.encode({ ...session, accessTokens: { ...session.accessTokens } }) })
    .setProtectedHeader({ alg: 'dir', enc: 'A256GCM' })
    .setIssuedAt()
    .setExpirationTime(`${SESSION_SECONDS}s`)
    .encrypt(await sealingKey(appSecret));

export interface CookieTokenStorageOptions {
  readonly jar: Awaited<ReturnType<typeof cookies>>;
  readonly appSecret: string;
  readonly secure: boolean;
  readonly problems: Pick<AuthProblems, 'AuthRefreshFailed'>;
}

/**
 * Cookie-backed LogtoTokenStorage: the auth-engine provider holds no session
 * state itself; this adapter persists the token session in an httpOnly cookie,
 * encrypted and authenticated. Only this server can read or write one. A
 * cookie that does not open is no session.
 */
export const cookieTokenStorage = ({
  jar,
  appSecret,
  secure,
  problems,
}: CookieTokenStorageOptions): LogtoTokenStorage => ({
  get: (): Result<LogtoTokenSession | undefined, Problem> =>
    Res.async<LogtoTokenSession | undefined, Problem>(async () => {
      const sealed = jar.get(SESSION_COOKIE)?.value;
      if (sealed === undefined || sealed === '') return Ok(undefined);
      try {
        const { payload } = await jwtDecrypt(sealed, await sealingKey(appSecret), {
          keyManagementAlgorithms: ['dir'],
          contentEncryptionAlgorithms: ['A256GCM'],
          requiredClaims: ['exp'],
        });
        return Ok(sessionSchema.parse(payload['session']));
      } catch {
        return Ok(undefined);
      }
    }),
  set: (session: LogtoTokenSession): Result<void, Problem> =>
    Res.async<void, Problem>(async () => {
      const whole = await seal(session, appSecret);
      // Access tokens are only a cache: without them the next request asks for new ones.
      const sealed = whole.length > MAX_SEALED_LENGTH ? await seal({ ...session, accessTokens: {} }, appSecret) : whole;
      if (sealed.length > MAX_SEALED_LENGTH) {
        return Err(
          createAuthRefreshFailed(problems, `The session needs ${sealed.length} bytes, more than a cookie can hold.`),
        );
      }
      jar.set(SESSION_COOKIE, sealed, {
        httpOnly: true,
        sameSite: 'lax',
        secure,
        path: '/',
        maxAge: SESSION_SECONDS,
      });
      return Ok(undefined);
    }),
  clear: (): Result<void, Problem> => {
    jar.delete(SESSION_COOKIE);
    return Ok(undefined);
  },
});
