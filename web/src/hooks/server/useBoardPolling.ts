import {
  focusManager,
  useQueryClient,
  type QueryClient,
} from '@tanstack/react-query';
import { useEffect } from 'react';
import { boardPollMs } from '../../config';
import type { CanvasItem } from '../../lib/trpc';
import { useSelectionStore } from '../../store/selection';

// Discards in-flight item refetches, whose results may predate a local change.
// First loads are left alone.
export function cancelBoardRefetches(queryClient: QueryClient) {
  return queryClient.cancelQueries({
    predicate: ({ queryKey, state }) =>
      queryKey[0] === 'boards' &&
      queryKey[2] === 'items' &&
      state.data !== undefined,
  });
}

function deselectMissing(items: CanvasItem[]) {
  const { ids, primaryId, set } = useSelectionStore.getState();
  const existing = new Set(
    items.flatMap((item) => (item.state === 'real' ? [item.id] : [])),
  );
  const kept = [...ids].filter((id) => existing.has(id));
  if (kept.length < ids.size) {
    set(kept, primaryId);
  }
}

/**
 * Keeps the open board current with changes made on other devices.
 *
 * Pauses while the tab is hidden, a pointer is down, or a write is pending.
 */
export function useBoardPolling(boardId: string | null) {
  const queryClient = useQueryClient();

  useEffect(() => {
    if (!boardId) {
      return;
    }
    const queryKey = ['boards', boardId, 'items'];
    const pointersDown = new Set<number>();
    const listeners = new AbortController();
    const { signal } = listeners;

    async function poll() {
      if (
        !focusManager.isFocused() ||
        pointersDown.size > 0 ||
        queryClient.isMutating() > 0
      ) {
        return;
      }
      await queryClient.refetchQueries({ queryKey }, { cancelRefetch: false });
      const items = queryClient.getQueryData<CanvasItem[]>(queryKey);
      if (items && !signal.aborted) {
        deselectMissing(items);
      }
    }

    const release = (e: PointerEvent) => pointersDown.delete(e.pointerId);
    window.addEventListener(
      'pointerdown',
      (e) => {
        pointersDown.add(e.pointerId);
        void cancelBoardRefetches(queryClient);
      },
      { capture: true, signal },
    );
    window.addEventListener('pointerup', release, { capture: true, signal });
    window.addEventListener('pointercancel', release, {
      capture: true,
      signal,
    });
    window.addEventListener('blur', () => pointersDown.clear(), { signal });

    const timer = setInterval(poll, boardPollMs);
    const unsubscribeFocus = focusManager.subscribe(() => void poll());
    return () => {
      clearInterval(timer);
      unsubscribeFocus();
      listeners.abort();
    };
  }, [boardId, queryClient]);
}
