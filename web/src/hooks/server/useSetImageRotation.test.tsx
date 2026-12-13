import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { act, renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { CanvasItem } from '../../lib/trpc';
import { useSetImageRotation } from './useSetImageRotation';

vi.mock('../../api/items', () => ({
  setImageRotation: vi.fn(),
}));

import { setImageRotation } from '../../api/items';

const setImageRotationMock = vi.mocked(setImageRotation);

const BOARD_ID = 'board-1';
const QUERY_KEY = ['boards', BOARD_ID, 'items'] as const;

function makeClient() {
  return new QueryClient({
    defaultOptions: { queries: { retry: false }, mutations: { retry: false } },
  });
}

function makeWrapper(client: QueryClient) {
  return function Wrapper({ children }: { children: ReactNode }) {
    return (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    );
  };
}

function seedItem(
  client: QueryClient,
  rotation: 0 | 90 | 180 | 270 = 0,
): CanvasItem {
  const item: CanvasItem = {
    state: 'real',
    kind: 'product',
    id: 'item-1',
    addedAt: 0,
    addedBy: 'u1',
    updatedAt: 0,
    x: 10,
    y: 20,
    width: 220,
    height: 400,
    zIndex: 1,
    tags: [],
    title: 'Coat',
    brand: 'Brand',
    description: null,
    price: 100,
    currency: 'USD',
    overriddenFields: [],
    details: [],
    sourceUrl: 'https://example.com/p',
    images: [{ id: 'img-1', url: '/api/images/1', rotation }],
  };
  client.setQueryData<CanvasItem[]>([...QUERY_KEY], [item]);
  return item;
}

function getRotation(client: QueryClient) {
  const items = client.getQueryData<CanvasItem[]>([...QUERY_KEY]) ?? [];
  const item = items[0];
  if (!item || item.state !== 'real' || item.kind !== 'product') {
    throw new Error('missing item');
  }
  return item.images[0].rotation;
}

beforeEach(() => {
  vi.clearAllMocks();
});

describe('useSetImageRotation', () => {
  it('serializes and coalesces rapid clicks without losing the final angle', async () => {
    const client = makeClient();
    seedItem(client, 0);

    const pending: Array<() => void> = [];
    setImageRotationMock.mockImplementation(
      () =>
        new Promise<{ ok: true }>((resolve) => {
          pending.push(() => resolve({ ok: true }));
        }),
    );

    const { result } = renderHook(() => useSetImageRotation(), {
      wrapper: makeWrapper(client),
    });

    act(() => {
      result.current.mutate({
        id: 'item-1',
        imageId: 'img-1',
        rotation: 90,
        boardId: BOARD_ID,
      });
      result.current.mutate({
        id: 'item-1',
        imageId: 'img-1',
        rotation: 180,
        boardId: BOARD_ID,
      });
      result.current.mutate({
        id: 'item-1',
        imageId: 'img-1',
        rotation: 270,
        boardId: BOARD_ID,
      });
    });

    // UI updates immediately to 270; only the first request is in flight.
    expect(getRotation(client)).toBe(270);
    expect(setImageRotationMock).toHaveBeenCalledTimes(1);
    expect(setImageRotationMock).toHaveBeenNthCalledWith(
      1,
      'item-1',
      'img-1',
      90,
    );

    // Resolve first request → coalesced final angle (270) fires next, skipping 180.
    act(() => pending[0]());
    await waitFor(() => expect(setImageRotationMock).toHaveBeenCalledTimes(2));
    expect(setImageRotationMock).toHaveBeenNthCalledWith(
      2,
      'item-1',
      'img-1',
      270,
    );

    act(() => pending[1]());
    await waitFor(() => expect(result.current.isPending).toBe(false));
    expect(getRotation(client)).toBe(270);
  });

  it('rolls back only the image rotation to the last confirmed angle without clobbering unrelated cache edits', async () => {
    const client = makeClient();
    seedItem(client, 0);

    let resolveFirst: () => void = () => {};
    let rejectSecond: (err: Error) => void = () => {};
    setImageRotationMock
      .mockImplementationOnce(
        () =>
          new Promise<{ ok: true }>((resolve) => {
            resolveFirst = () => resolve({ ok: true });
          }),
      )
      .mockImplementationOnce(
        () =>
          new Promise<{ ok: true }>((_resolve, reject) => {
            rejectSecond = reject;
          }),
      );

    const { result } = renderHook(() => useSetImageRotation(), {
      wrapper: makeWrapper(client),
    });

    act(() => {
      result.current.mutate({
        id: 'item-1',
        imageId: 'img-1',
        rotation: 90,
        boardId: BOARD_ID,
      });
      result.current.mutate({
        id: 'item-1',
        imageId: 'img-1',
        rotation: 180,
        boardId: BOARD_ID,
      });
    });

    // Simulate an unrelated cache update (e.g. dragging the card) mid-flight.
    act(() => {
      client.setQueryData<CanvasItem[]>([...QUERY_KEY], (old = []) =>
        old.map((i) => (i.state === 'real' ? { ...i, x: 555 } : i)),
      );
    });

    // First write (90) commits; second write (180) fails.
    act(() => resolveFirst());
    await waitFor(() => expect(setImageRotationMock).toHaveBeenCalledTimes(2));

    act(() => rejectSecond(new Error('network')));
    await waitFor(() => expect(result.current.isPending).toBe(false));

    // Reverted to 90 (last server-confirmed angle), NOT 0, and x=555 survived.
    expect(getRotation(client)).toBe(90);
    const items = client.getQueryData<CanvasItem[]>([...QUERY_KEY]) ?? [];
    expect(items[0]?.x).toBe(555);
  });
});
