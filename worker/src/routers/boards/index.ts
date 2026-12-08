import { z } from 'zod';
import { P } from '../../db/schema';
import { ServiceCtx, withTransaction } from '../../db/tx';
import {
  AddItemBody,
  AddTextItemBody,
  CreateBoardBody,
  DeleteItemsManyBody,
  ImageRotationSchema,
  InviteRoleSchema,
  PatchBoardItemBody,
  PatchItemsManyBody,
  PatchProductItemBody,
  PatchTextItemBody,
  RenameBoardBody,
  TagsMutationBody,
} from '../../schemas/board';
import {
  addTags,
  listBoardTags,
  removeTags,
} from '../../services/boardItemTags';
import {
  addBoardItem,
  addTextItem,
  deleteBoardItem,
  deleteBoardItems,
  emptyBoardTrash,
  listBoardItems,
  listTrashedBoardItems,
  patchBoardItem,
  patchBoardItems,
  patchProductItem,
  patchTextItem,
  purgeBoardItem,
  reparseItem,
  restoreBoardItem,
  setImageRotation,
  setPrimaryImage,
} from '../../services/boardItems';
import {
  acceptInvite,
  createInvite,
  leaveBoard,
  listMembers,
  removeMember,
  updateMemberRole,
} from '../../services/boardMembers';
import {
  createBoard,
  deleteBoard,
  listBoards,
  renameBoard,
} from '../../services/boards';
import { protectedProcedure, router } from '../../trpc/init';
import { toBoardItemWire } from './wire';

export const boardsRouter = router({
  list: protectedProcedure.query(({ ctx }) =>
    listBoards(new ServiceCtx(ctx.db, ctx.images, { userId: ctx.userId })),
  ),

  create: protectedProcedure
    .input(CreateBoardBody)
    .mutation(({ ctx, input }) =>
      withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, async (tx) =>
        createBoard(tx, input.name),
      ),
    ),

  delete: protectedProcedure
    .input(z.object({ id: z.string() }))
    .mutation(async ({ ctx, input }) => {
      await withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        deleteBoard(tx, input.id),
      );
      return { ok: true as const };
    }),

  rename: protectedProcedure
    .input(RenameBoardBody)
    .mutation(({ ctx, input }) =>
      withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        renameBoard(tx, input.id, input.name),
      ),
    ),

  getItems: protectedProcedure
    .input(z.object({ boardId: z.string() }))
    .query(async ({ ctx, input }) => {
      const rows = await listBoardItems(
        new ServiceCtx(ctx.db, ctx.images, { userId: ctx.userId }),
        input.boardId,
      );
      return rows.map(toBoardItemWire);
    }),

  patchItem: protectedProcedure
    .input(z.object({ id: z.string(), patch: PatchBoardItemBody }))
    .mutation(async ({ ctx, input }) => {
      await withTransaction(
        ctx.db,
        ctx.images,
        { userId: ctx.userId },
        async (tx) => patchBoardItem(tx, input.id, input.patch),
      );
      return { ok: true as const };
    }),

  addItem: protectedProcedure
    .input(z.object({ boardId: z.string(), item: AddItemBody }))
    .mutation(async ({ ctx, input }) => {
      const row = await withTransaction(
        ctx.db,
        ctx.images,
        { userId: ctx.userId },
        async (tx) => addBoardItem(tx, input.boardId, input.item),
      );
      return toBoardItemWire(row);
    }),

  addTextItem: protectedProcedure
    .input(z.object({ boardId: z.string(), item: AddTextItemBody }))
    .mutation(async ({ ctx, input }) => {
      const row = await withTransaction(
        ctx.db,
        ctx.images,
        { userId: ctx.userId },
        async (tx) => addTextItem(tx, input.boardId, input.item),
      );
      return toBoardItemWire(row);
    }),

  patchTextItem: protectedProcedure
    .input(z.object({ id: z.string(), patch: PatchTextItemBody }))
    .mutation(async ({ ctx, input }) => {
      await withTransaction(
        ctx.db,
        ctx.images,
        { userId: ctx.userId },
        async (tx) => patchTextItem(tx, input.id, input.patch),
      );
      return { ok: true as const };
    }),

  deleteItem: protectedProcedure
    .input(z.object({ id: z.string() }))
    .mutation(async ({ ctx, input }) => {
      await withTransaction(
        ctx.db,
        ctx.images,
        { userId: ctx.userId },
        async (tx) => deleteBoardItem(tx, input.id),
      );
      return { ok: true as const };
    }),

  patchItemsMany: protectedProcedure
    .input(PatchItemsManyBody)
    .mutation(async ({ ctx, input }) => {
      await withTransaction(
        ctx.db,
        ctx.images,
        { userId: ctx.userId },
        async (tx) => patchBoardItems(tx, input.patches),
      );
      return { ok: true as const };
    }),

  deleteItemsMany: protectedProcedure
    .input(DeleteItemsManyBody)
    .mutation(async ({ ctx, input }) => {
      await withTransaction(
        ctx.db,
        ctx.images,
        { userId: ctx.userId },
        async (tx) => deleteBoardItems(tx, input.ids),
      );
      return { ok: true as const };
    }),

  listTrash: protectedProcedure
    .input(z.object({ boardId: z.string() }))
    .query(async ({ ctx, input }) => {
      const rows = await listTrashedBoardItems(
        new ServiceCtx(ctx.db, ctx.images, { userId: ctx.userId }),
        input.boardId,
      );
      return rows.map(toBoardItemWire);
    }),

  restoreItem: protectedProcedure
    .input(z.object({ id: z.string() }))
    .mutation(async ({ ctx, input }) => {
      await withTransaction(
        ctx.db,
        ctx.images,
        { userId: ctx.userId },
        async (tx) => restoreBoardItem(tx, input.id),
      );
      return { ok: true as const };
    }),

  purgeItem: protectedProcedure
    .input(z.object({ id: z.string() }))
    .mutation(async ({ ctx, input }) => {
      await withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        purgeBoardItem(tx, input.id),
      );
      return { ok: true as const };
    }),

  emptyTrash: protectedProcedure
    .input(z.object({ boardId: z.string() }))
    .mutation(async ({ ctx, input }) => {
      await withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        emptyBoardTrash(tx, input.boardId),
      );
      return { ok: true as const };
    }),

  // Re-fetch the placement's sourceUrl and refresh its metadata + images.
  // Editor-allowed: any member can refresh any placement on a board they
  // belong to.
  reparseItem: protectedProcedure
    .input(z.object({ id: z.string() }))
    .mutation(({ ctx, input }) =>
      withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        reparseItem(tx, input.id, ctx.anthropicKey),
      ),
    ),

  // Pick which image is shown first / used as the placement's hero.
  setPrimaryImage: protectedProcedure
    .input(
      z.object({
        id: z.string(),
        imageId: z.string().nullable(),
      }),
    )
    .mutation(({ ctx, input }) =>
      withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        setPrimaryImage(tx, input.id, input.imageId),
      ),
    ),

  setImageRotation: protectedProcedure
    .input(
      z.object({
        id: z.string(),
        imageId: z.string(),
        rotation: ImageRotationSchema,
      }),
    )
    .mutation(async ({ ctx, input }) => {
      await withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        setImageRotation(tx, input.id, input.imageId, input.rotation),
      );
      return { ok: true as const };
    }),

  patchProductItem: protectedProcedure
    .input(z.object({ id: z.string(), patch: PatchProductItemBody }))
    .mutation(async ({ ctx, input }) => {
      const row = await withTransaction(
        ctx.db,
        ctx.images,
        { userId: ctx.userId },
        async (tx) => patchProductItem(tx, input.id, input.patch),
      );
      return toBoardItemWire(row);
    }),

  // ---------- tags ----------

  listTags: protectedProcedure
    .input(z.object({ boardId: z.string() }))
    .query(({ ctx, input }) =>
      listBoardTags(
        new ServiceCtx(ctx.db, ctx.images, { userId: ctx.userId }),
        input.boardId,
      ),
    ),

  addTags: protectedProcedure
    .input(TagsMutationBody)
    .mutation(async ({ ctx, input }) => {
      await withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        addTags(tx, input.boardItemIds, input.names),
      );
      return { ok: true as const };
    }),

  removeTags: protectedProcedure
    .input(TagsMutationBody)
    .mutation(async ({ ctx, input }) => {
      await withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        removeTags(tx, input.boardItemIds, input.names),
      );
      return { ok: true as const };
    }),

  // ---------- collab: invites + membership ----------

  invite: protectedProcedure
    .input(
      z.object({
        boardId: z.string(),
        // Default to 'editor' so any pre-update clients that don't send a
        // role still hit the existing semantics.
        role: InviteRoleSchema.default('editor'),
      }),
    )
    .mutation(({ ctx, input }) =>
      withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        createInvite(tx, input.boardId, input.role),
      ),
    ),

  acceptInvite: protectedProcedure
    .input(z.object({ token: z.string().min(1) }))
    .mutation(({ ctx, input }) =>
      withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        acceptInvite(tx, input.token),
      ),
    ),

  // Member list is P.BoardView — everyone with access sees who else has
  // access (matches Figma / Linear / Notion). Mutating the list is still
  // P.BoardManage (invite / removeMember / updateMemberRole).
  listMembers: protectedProcedure
    .input(z.object({ boardId: z.string() }))
    .query(async ({ ctx, input }) => {
      const svcCtx = new ServiceCtx(ctx.db, ctx.images, {
        userId: ctx.userId,
      });
      await svcCtx.boards.require(input.boardId, P.BoardView);
      return listMembers(svcCtx, input.boardId);
    }),

  removeMember: protectedProcedure
    .input(z.object({ boardId: z.string(), userId: z.string() }))
    .mutation(async ({ ctx, input }) => {
      await withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        removeMember(tx, input.boardId, input.userId),
      );
      return { ok: true as const };
    }),

  updateMemberRole: protectedProcedure
    .input(
      z.object({
        boardId: z.string(),
        userId: z.string(),
        role: InviteRoleSchema,
      }),
    )
    .mutation(async ({ ctx, input }) => {
      await withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        updateMemberRole(tx, input.boardId, input.userId, input.role),
      );
      return { ok: true as const };
    }),

  leave: protectedProcedure
    .input(z.object({ boardId: z.string() }))
    .mutation(async ({ ctx, input }) => {
      await withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
        leaveBoard(tx, input.boardId),
      );
      return { ok: true as const };
    }),
});
