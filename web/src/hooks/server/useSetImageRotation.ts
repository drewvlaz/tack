import {
  useMutation,
  useQueryClient,
  type QueryClient,
} from '@tanstack/react-query';
import { useCallback, useState } from 'react';
import { setImageRotation, type ImageRotation } from '../../api/items';
import type { CanvasItem } from '../../lib/trpc';

type Args = {
  id: string;
  imageId: string;
  rotation: ImageRotation;
  boardId: string;
};

type QueueEntry = {
  // Last server-confirmed rotation (captured before the first optimistic write
  // in a burst and advanced whenever a request succeeds).
  committed: ImageRotation;
  // Latest rotation requested while a write is already in flight; coalesces
  // intermediate clicks so rapid presses never race or commit out of order.
  pending: ImageRotation | null;
};

const queues = new Map<string, QueueEntry>();

function readCurrentRotation(
  queryClient: QueryClient,
  boardId: string,
  id: string,
  imageId: string,
): ImageRotation {
  const items = queryClient.getQueryData<CanvasItem[]>([
    'boards',
    boardId,
    'items',
  ]);
  const item = items?.find(
    (i) => i.state === 'real' && i.kind === 'product' && i.id === id,
  );
  if (!item || item.state !== 'real' || item.kind !== 'product') {
    return 0;
  }
  return item.images.find((img) => img.id === imageId)?.rotation ?? 0;
}

function writeImageRotation(
  queryClient: QueryClient,
  boardId: string,
  id: string,
  imageId: string,
  rotation: ImageRotation,
) {
  const queryKey = ['boards', boardId, 'items'];
  queryClient.setQueryData<CanvasItem[]>(queryKey, (old = []) =>
    old.map((item) => {
      if (item.state !== 'real' || item.kind !== 'product' || item.id !== id) {
        return item;
      }
      return {
        ...item,
        images: item.images.map((img) =>
          img.id === imageId ? { ...img, rotation } : img,
        ),
      };
    }),
  );
}

export function useSetImageRotation() {
  const queryClient = useQueryClient();
  const [inFlight, setInFlight] = useState(0);
  // Registers the queue as a pending mutation so polling pauses until it drains.
  const { mutate: trackQueue } = useMutation({
    mutationFn: (drained: Promise<void>) => drained,
  });

  const mutate = useCallback(
    ({ id, imageId, rotation, boardId }: Args) => {
      const key = `${boardId}:${id}:${imageId}`;
      const existing = queues.get(key);

      // Update UI immediately so rapid quarter-turns feel instant.
      const prevRotation = existing
        ? existing.committed
        : readCurrentRotation(queryClient, boardId, id, imageId);
      void queryClient.cancelQueries({
        queryKey: ['boards', boardId, 'items'],
      });
      writeImageRotation(queryClient, boardId, id, imageId, rotation);

      if (existing) {
        existing.pending = rotation;
        return;
      }

      const entry: QueueEntry = { committed: prevRotation, pending: null };
      queues.set(key, entry);
      setInFlight((n) => n + 1);

      const drained = (async () => {
        let target: ImageRotation | null = rotation;
        try {
          while (target !== null) {
            const current = target;
            try {
              await setImageRotation(id, imageId, current);
              entry.committed = current;
            } catch {
              // If another rotation was queued while this one was in flight,
              // let the newer target proceed; only roll back if the final
              // request fails, and only touch this image's rotation so
              // unrelated cache updates aren't clobbered.
              if (entry.pending === null) {
                writeImageRotation(
                  queryClient,
                  boardId,
                  id,
                  imageId,
                  entry.committed,
                );
              }
            }
            target = entry.pending;
            entry.pending = null;
          }
        } finally {
          queues.delete(key);
          setInFlight((n) => Math.max(0, n - 1));
        }
      })();
      trackQueue(drained);
    },
    [queryClient, trackQueue],
  );

  return { mutate, isPending: inFlight > 0 };
}
