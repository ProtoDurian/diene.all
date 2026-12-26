import { afterAll, beforeAll, describe, it } from 'bun:test';
import should from 'should';
import { installBrowser, fakeStorage } from './fixtures/browser';
import { mockReact, renderHook, restoreReact } from './fixtures/hook-harness';
import { intConfig } from './fixtures/config';
import type { ThemeStore } from '@atomicloud/diene.frontend-utils/theme';
import type { ClientSafeConfig } from '../../src/config';

// Integration: the client provider stack's MOUNT effects — the module registry
// builds, the runtime theme store attaches and detaches, and faro initializes.
// SSR cannot reach these (they are effects), so they run through the hook
// harness in their own file, where the React substitute is isolated from the
// react-dom/server specs.

let clientConfig: ClientSafeConfig;
let restore: () => void;
const storage = fakeStorage();

/** The theme store a rendered `Providers` tree hands to everything below it. */
const themeStoreOf = (tree: unknown): ThemeStore => {
  const { props } = tree as { props: { store?: ThemeStore; children?: unknown } };
  return props.store ?? themeStoreOf(props.children);
};

beforeAll(async () => {
  mockReact();
  const installed = installBrowser(storage);
  restore = installed.restore;
  const { clientSafeConfig } = await import('../../src/adapters/server-config');
  clientConfig = clientSafeConfig(await intConfig('base'), 'lapras');
});

afterAll(() => {
  restoreReact();
  restore();
});

describe('Providers mount effects', () => {
  it('should build the module registry and attach the runtime theme store on mount', async () => {
    // Arrange
    const { Providers } = await import('../../src/adapters/atomi/Providers');

    // Act — calling the component runs its effects through the harness.
    const hook = renderHook(() => Providers({ config: clientConfig, children: null }));
    await Promise.resolve();
    await Promise.resolve();
    hook.rerender();

    // Assert — the theme store applied a resolved theme to the document element.
    const applied = (globalThis as unknown as { document: { documentElement: { dataset: Record<string, string> } } })
      .document.documentElement.dataset['theme'];
    should(applied).be.a.String().and.not.empty();

    // Act — unmount must tear the theme store down.
    hook.unmount();

    // Assert — no throw on teardown is the contract; the store owns its own cleanup.
    should(hook.current()).be.ok();
  });

  it('should start on a store that changes nothing, then hand over to the browser store', async () => {
    // Arrange — every render's store, first paint to mounted.
    const { Providers } = await import('../../src/adapters/atomi/Providers');
    const stores: ThemeStore[] = [];
    const hook = renderHook(() => {
      const tree = Providers({ config: clientConfig, children: null });
      stores.push(themeStoreOf(tree));
      return tree;
    });
    const [first, mounted] = [stores[0] as ThemeStore, stores.at(-1) as ThemeStore];
    const page = (
      globalThis as unknown as { document: { documentElement: { classList: { has: (n: string) => boolean } } } }
    ).document.documentElement.classList;
    let told = 0;

    // Act — a consumer uses the first store as it would the real one.
    const stop = first.subscribe(() => {
      told += 1;
    });
    first.setTheme('dark');
    stop();
    first.destroy();

    // Assert — no page, no storage and no listener was touched.
    should(first.getPreference()).equal('system');
    should(first.getResolved()).deepEqual({ preference: 'system', name: 'light', appearance: 'light' });
    should(told).equal(0);
    should(page.has('dark')).be.false();
    should([...storage.map.keys()]).deepEqual([]);

    // Act — the same choice on the store that took over.
    mounted.setTheme('dark');

    // Assert — this one is real.
    should(mounted).not.equal(first);
    should(page.has('dark')).be.true();
    should(storage.map.get(clientConfig.theme.storageKey)).equal('dark');
    hook.unmount();
  });

  it('should abandon a module build whose provider unmounted before it resolved', async () => {
    // Arrange — unmounting mid-build must not set state on a dead tree.
    const { Providers } = await import('../../src/adapters/atomi/Providers');
    const hook = renderHook(() => Providers({ config: clientConfig, children: null }));

    // Act
    hook.unmount();
    await Promise.resolve();
    await Promise.resolve();

    // Assert
    should(hook.current()).be.ok();
  });
});
