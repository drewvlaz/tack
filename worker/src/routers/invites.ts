import { withTransaction } from '../db/tx';
import { createPlatformInvite } from '../services/platformInvites';
import { protectedProcedure, router } from '../trpc/init';

export const invitesRouter = router({
  create: protectedProcedure.mutation(({ ctx }) =>
    withTransaction(ctx.db, ctx.images, { userId: ctx.userId }, (tx) =>
      createPlatformInvite(tx),
    ),
  ),
});
