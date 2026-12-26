import { act, renderHook } from '@testing-library/react';
import { MotionGlobalConfig, motionValue } from 'framer-motion';
import { afterEach, describe, expect, it } from 'vitest';
import type { CanvasItem } from '../../lib/trpc';
import { usePanForPanel } from './usePanForPanel';

const item: CanvasItem = {
  state: 'real',
  kind: 'product',
  id: 'a',
  title: null,
  brand: null,
  description: null,
  price: null,
  currency: 'USD',
  overriddenFields: [],
  details: [],
  sourceUrl: 'https://example.com',
  images: [],
  addedAt: 0,
  addedBy: null,
  updatedAt: 0,
  x: window.innerWidth - 220,
  y: 0,
  width: 220,
  height: 280,
  zIndex: 0,
  tags: [],
};

function setup() {
  const panX = motionValue(0);
  const zoom = motionValue(1);
  const hook = renderHook(
    ({ primaryId }: { primaryId: string | null }) =>
      usePanForPanel({
        primaryId,
        rightWidth: 380,
        leftInset: 0,
        items: [item],
        panX,
        zoom,
      }),
    { initialProps: { primaryId: null as string | null } },
  );
  return { panX, ...hook };
}

const wait = (ms: number) =>
  act(() => new Promise<void>((resolve) => setTimeout(resolve, ms)));

describe('usePanForPanel', () => {
  afterEach(() => {
    MotionGlobalConfig.skipAnimations = false;
  });

  it('pans on select and stays put on deselect', async () => {
    MotionGlobalConfig.skipAnimations = true;
    const { panX, rerender } = setup();

    rerender({ primaryId: 'a' });
    await wait(50);
    const shifted = panX.get();
    expect(shifted).toBe(-404);

    rerender({ primaryId: null });
    await wait(50);
    expect(panX.get()).toBe(shifted);
  });

  it('stops moving when deselected mid-animation', async () => {
    const { panX, rerender } = setup();

    rerender({ primaryId: 'a' });
    await wait(100);
    rerender({ primaryId: null });
    const atDeselect = panX.get();
    expect(atDeselect).toBeLessThan(0);
    expect(atDeselect).toBeGreaterThan(-404);

    await wait(150);
    expect(panX.get()).toBe(atDeselect);
  });
});
