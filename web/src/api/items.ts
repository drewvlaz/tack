import type { AppRouter } from '@tack/worker/router';
import type { inferRouterInputs } from '@trpc/server';
import { trpc, type BoardItem } from '../lib/trpc';

type RouterInputs = inferRouterInputs<AppRouter>;
export type ProductItemPatch =
  RouterInputs['boards']['patchProductItem']['patch'];
export type ImageRotation =
  RouterInputs['boards']['setImageRotation']['rotation'];
export type OverridableField = NonNullable<ProductItemPatch['reset']>[number];

// After fold 0009 these are placement-keyed (board_items.id). The file
// name stays for now as the call-site label — the conceptual "item edit
// ops" haven't moved, just their underlying identifier.
export function reparseItem(id: string) {
  return trpc.boards.reparseItem.mutate({ id });
}

export function setPrimaryImage(id: string, imageId: string | null) {
  return trpc.boards.setPrimaryImage.mutate({ id, imageId });
}

export function setImageRotation(
  id: string,
  imageId: string,
  rotation: ImageRotation,
): Promise<{ ok: true }> {
  return trpc.boards.setImageRotation.mutate({ id, imageId, rotation });
}

export function patchProductItem(
  id: string,
  patch: ProductItemPatch,
): Promise<BoardItem> {
  return trpc.boards.patchProductItem.mutate({ id, patch });
}
