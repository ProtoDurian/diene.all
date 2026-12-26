import type { CanonicalResourceKey } from '@atomicloud/diene.auth-engine';
import type { RootConfig } from '@/adapters/server-config';

/** The name under which a backend's access token is stored and looked up. */
export const resourceKey = (
  name: string,
  backend: { readonly platform: string; readonly service: string },
  landscape: string,
): CanonicalResourceKey => `${backend.platform}/${landscape}/${backend.service}/${name}`;

/** Per-backend resource audiences derived from the config registration point. */
export const resourceAudiences = (config: RootConfig, landscape: string): Record<CanonicalResourceKey, string> =>
  Object.fromEntries(
    Object.entries(config.get('backends')).map(([name, backend]) => [
      resourceKey(name, backend, landscape),
      backend.baseUrl,
    ]),
  );
