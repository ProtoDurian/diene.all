import type { ConfigRecord, ConfigSource, EnvRecord } from '@atomicloud/diene.config';
import base from '../../../config/config.yaml';
import pichu from '../../../config/pichu.config.yaml';
import pikachu from '../../../config/pikachu.config.yaml';
import raichu from '../../../config/raichu.config.yaml';

/** The sparse overlay of each landscape that has one. A new file in `config/` belongs here too. */
const overlays: Readonly<Record<string, ConfigRecord>> = { pichu, pikachu, raichu };

/**
 * The files of `config/`, built into the artifact: a Worker has no files to
 * read while it runs. They are the public defaults from the repository, for
 * every landscape. Secrets never are in them; those come as runtime env, which
 * the loader applies last.
 */
export const bundledConfigSource = (buildTimeEnv: EnvRecord): ConfigSource => ({
  base: async () => base,
  overlay: async landscape => overlays[landscape] ?? {},
  buildTimeEnv: async () => buildTimeEnv,
  runtimeEnv: async () => process.env,
});
