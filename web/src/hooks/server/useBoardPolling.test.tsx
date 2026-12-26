import {
  MutationCache,
  QueryClient,
  QueryClientProvider,
} from '@tanstack/react-query';
import { act, renderHook } from '@testing-library/react';
import type { ReactNode } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { boardPollMs } from '../../config';
import type { BoardItem, CanvasItem } from '../../lib/trpc';
import { useSelectionStore } from '../../store/selection';
import { useBoardItems } from './useBoardItems';
import { cancelBoardRefetches, useBoardPolling } from './useBoardPolling';
import { usePatchItems } from './usePatchItems';

vi.mock('../../api/boards', () => ({
  getItems: vi.fn(),
  patchBoardItems: vi.fn(),
}));
vi.mock('../../store/boards', () => ({
  useBoardsStore: { getState: () => ({ activeBoardId: 'board-1' }) },
}));

import { getItems, patchBoardItems } from '../../api/boards';

const getItemsMock = vi.mocked(getItems);
const patchMock = vi.mocked(patchBoardItems);

const at = (x: number, id = 'a') => ({ id, x }) as BoardItem;

async function setup() {
  const client: QueryClient = new QueryClient({
    defaultOptions: { queries: { retry: false } },
    mutationCache: new MutationCache({
      onMutate: () => cancelBoardRefetches(client),
    }),
  });
  const wrapper = ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
  const { result } = renderHook(
    () => {
      useBoardPolling('board-1');
      useBoardItems('board-1');
      return usePatchItems();
    },
    { wrapper },
  );
  await advance(0);
  return {
    move: (x: number) => result.current.mutate([{ id: 'a', patch: { x } }]),
    x: () =>
      client.getQueryData<CanvasItem[]>(['boards', 'board-1', 'items'])?.[0]?.x,
  };
}

const advance = (ms: number) =>
  act(async () => {
    await vi.advanceTimersByTimeAsync(ms);
  });

const pointer = (type: string) => window.dispatchEvent(new MouseEvent(type));

beforeEach(() => {
  vi.useFakeTimers();
  vi.resetAllMocks();
  useSelectionStore.getState().clear();
  getItemsMock.mockResolvedValue([at(1)]);
});

afterEach(() => vi.useRealTimers());

describe('useBoardPolling', () => {
  it('picks up changes made elsewhere', async () => {
    const board = await setup();
    getItemsMock.mockResolvedValue([at(2)]);
    await advance(boardPollMs);
    expect(board.x()).toBe(2);
  });

  it('discards a response that was in flight when a write began', async () => {
    const board = await setup();
    let respond: (items: BoardItem[]) => void = () => {};
    getItemsMock.mockReturnValue(new Promise((r) => (respond = r)));
    await advance(boardPollMs);

    patchMock.mockReturnValue(new Promise(() => {}));
    act(() => board.move(50));
    await advance(0);
    respond([at(1)]);
    await advance(0);
    expect(board.x()).toBe(50);
  });

  it('waits for pending writes', async () => {
    const board = await setup();
    let saved: (r: { ok: true }) => void = () => {};
    patchMock.mockReturnValue(new Promise((r) => (saved = r)));
    act(() => board.move(50));
    await advance(boardPollMs * 2);
    expect(getItemsMock).toHaveBeenCalledTimes(1);

    getItemsMock.mockResolvedValue([at(50)]);
    saved({ ok: true });
    await advance(boardPollMs);
    expect(getItemsMock).toHaveBeenCalledTimes(2);
  });

  it('waits while a pointer is down', async () => {
    await setup();
    pointer('pointerdown');
    await advance(boardPollMs * 2);
    expect(getItemsMock).toHaveBeenCalledTimes(1);
    pointer('pointerup');
    await advance(boardPollMs);
    expect(getItemsMock).toHaveBeenCalledTimes(2);
  });

  it('deselects items deleted elsewhere', async () => {
    getItemsMock.mockResolvedValue([at(1), at(1, 'b')]);
    await setup();
    useSelectionStore.getState().set(['a', 'b'], 'b');
    getItemsMock.mockResolvedValue([at(1)]);
    await advance(boardPollMs);
    expect([...useSelectionStore.getState().ids]).toEqual(['a']);
    expect(useSelectionStore.getState().primaryId).toBe('a');
  });
});
