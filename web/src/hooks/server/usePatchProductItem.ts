import { useMutation, useQueryClient } from '@tanstack/react-query';
import {
  patchProductItem,
  type OverridableField,
  type ProductItemPatch,
} from '../../api/items';
import type { CanvasItem } from '../../lib/trpc';

type Args = {
  id: string;
  boardId: string;
  patch: ProductItemPatch;
};

const PATCH_KEYS: readonly OverridableField[] = [
  'title',
  'brand',
  'description',
  'price',
  'currency',
];

function nextOverriddenFields(
  current: readonly OverridableField[],
  patch: ProductItemPatch,
): OverridableField[] {
  const set = new Set<OverridableField>(current);
  for (const field of patch.reset ?? []) {
    set.delete(field);
  }
  for (const field of PATCH_KEYS) {
    if (patch[field] !== undefined) {
      set.add(field);
    }
  }
  return PATCH_KEYS.filter((f) => set.has(f));
}

export function usePatchProductItem() {
  const queryClient = useQueryClient();

  return useMutation({
    mutationFn: ({ id, patch }: Args) => patchProductItem(id, patch),

    onMutate: async ({ id, boardId, patch }) => {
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
            ...(patch.title !== undefined && {
              title: patch.title?.trim() || null,
            }),
            ...(patch.brand !== undefined && {
              brand: patch.brand?.trim() || null,
            }),
            ...(patch.description !== undefined && {
              description: patch.description?.trim() || null,
            }),
            ...(patch.price !== undefined && { price: patch.price }),
            ...(patch.currency !== undefined && {
              currency: patch.currency.trim().toUpperCase(),
            }),
            overriddenFields: nextOverriddenFields(item.overriddenFields, patch),
          };
        }),
      );

      return { previous, queryKey };
    },

    onSuccess: (updated, { boardId }) => {
      const queryKey = ['boards', boardId, 'items'];
      queryClient.setQueryData<CanvasItem[]>(queryKey, (old = []) =>
        old.map((item) =>
          item.state === 'real' && item.id === updated.id
            ? { ...updated, state: 'real' as const }
            : item,
        ),
      );
    },

    onError: (_err, _vars, ctx) => {
      if (ctx) {
        queryClient.setQueryData(ctx.queryKey, ctx.previous);
      }
    },
  });
}
