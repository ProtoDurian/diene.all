import 'server-only';

import {
  createLogtoAuthProvider,
  decodeToken,
  registerAuthProblems,
  systemClock,
  ServerAuthStateRetriever,
  type AuthProblems,
  type CanonicalResourceKey,
  type LogtoAuthProvider,
} from '@atomicloud/diene.auth-engine';
import type { Problem } from '@atomicloud/diene.problems';
import type { Result } from '@atomicloud/diene.result';
import { cookies } from 'next/headers';
import type { RootConfig } from '@/adapters/server-config';
import { buildProblemRegistry } from '@/adapters/problem-reporter/registry';
import { createLoginServer } from './login-server';
import { cookieTokenStorage } from './session';

export interface ServerAuth {
  readonly provider: LogtoAuthProvider;
  readonly problems: AuthProblems;
  readonly retriever: ServerAuthStateRetriever;
  /** End the session here and at the login server; answers where the browser goes next. */
  readonly signOut: (returnTo: URL) => Promise<string>;
}

/** Per-backend resource audiences derived from the config registration point. */
const resourceAudiences = (config: RootConfig, landscape: string): Record<CanonicalResourceKey, string> =>
  Object.fromEntries(
    Object.entries(config.get('backends')).map(([name, backend]) => [
      `${backend.platform}/${landscape}/${backend.service}/${name}`,
      backend.baseUrl,
    ]),
  );

/**
 * Per-request server auth assembly (Workers caveat 7 — never cached across
 * requests): logto provider over the cookie session store, with the app's
 * Problem registry supplying the typed auth failures. All endpoints and
 * client-ids come from config (R21) — nothing identity-bearing is hardcoded.
 *
 * Signed in means: the session cookie opens, the login server still knows the
 * session, and the id token carries its signature and has not expired. Any
 * other answer is signed out. An id token lives about an hour; after that the
 * guard sends a page through sign-in, where the login server answers without
 * asking, and `force_tokens` renews a session in place.
 */
export const serverAuth = async (config: RootConfig, landscape: string): Promise<Result<ServerAuth, Problem>> => {
  const jar = await cookies();
  const auth = config.get('auth');
  const secure = config.get('seo').baseUrl.startsWith('https:');
  return buildProblemRegistry(config.get('app'), config.get('seo'), landscape).andThen(({ registry }) =>
    registerAuthProblems(registry).andThen(problems => {
      const { endpoint, appId, appSecret } = auth.logto;
      const storage = cookieTokenStorage({ jar, appSecret, secure, problems });
      const loginServer = createLoginServer({ endpoint, appId, appSecret });
      const isAuthenticated = async (): Promise<boolean> => {
        const session = await storage.get().unwrap();
        if (session?.idToken === undefined) return false;
        return (await loginServer.knowsSession(session.refreshToken)) && loginServer.signedIdToken(session.idToken);
      };
      const signOut = async (returnTo: URL): Promise<string> => {
        const session = await storage.get().unwrap();
        await storage.clear().unwrap();
        if (session !== undefined) await loginServer.revokeSession(session.refreshToken);
        return loginServer.signOutUrl(returnTo);
      };
      return createLogtoAuthProvider({ endpoint, appId, appSecret, storage, problems, clock: systemClock }).map(
        provider => ({
          provider,
          problems,
          signOut,
          retriever: new ServerAuthStateRetriever({
            provider,
            resources: resourceAudiences(config, landscape),
            session: {
              isAuthenticated,
              getUserInfo: () => provider.getIdToken().andThen(idToken => decodeToken(idToken)),
            },
          }),
        }),
      );
    }),
  );
};
