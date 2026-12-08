import { useMutation, useQueryClient } from '@tanstack/react-query';
import { setImageRotation, type ImageRotation } from '../../api/items';
import type { CanvasItem } from '../../lib/trpc';

type Args = {
  id: string;
  imageId: string;
  rotation: ImageRotation;
  boardId: string;
};

export function useSetImageRotation() {
  const queryClient = useQueryClient();

  return useMutation({
    mutationFn: ({ id, imageId, rotation }: Args) =>
      setImageRotation(id, imageId, rotation),

    onMutate: async ({ id, imageId, rotation, boardId }) => {
      const queryKey = ['boards', boardId, 'items'];
      await queryClient.cancelQueries({ queryKey });
      const previous = queryClient.getQueryData<CanvasItem[]>(queryKey);

      queryClient.setQueryData<CanvasItem[]>(queryKey, (old = []) =>
        old.map((item) => {
          if (
            item.state !== 'real' ||
            item.kind !== 'product' ||
            item.id !== id
          ) {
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

      return { previous, queryKey };
    },

    onError: (_err, _vars, ctx) => {
      if (ctx) {
        queryClient.setQueryData(ctx.queryKey, ctx.previous);
      }
    },
  });
}
