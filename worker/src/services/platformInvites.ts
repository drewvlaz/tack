import { TRPCError } from '@trpc/server';
import { and, eq, isNull } from 'drizzle-orm';
import type { Db } from '../db/client';
import * as schema from '../db/schema';
import type { Tx } from '../db/tx';
import { genId } from '../lib/id';
import {
  genInviteToken,
  hashInviteToken,
  INVITE_TTL_SECONDS,
} from '../lib/inviteToken';
import { nowSec } from '../lib/time';

export async function createPlatformInvite(
  tx: Tx,
): Promise<{ token: string; expiresAt: number }> {
  const now = nowSec();
  const token = genInviteToken();
  const tokenHash = await hashInviteToken(token);
  const expiresAt = now + INVITE_TTL_SECONDS;
  tx.stage(
    tx.db.insert(schema.platformInvites).values({
      id: genId(),
      tokenHash,
      createdBy: tx.scope.userId,
      expiresAt,
      createdAt: now,
      updatedAt: now,
    }),
  );
  return { token, expiresAt };
}

export async function findRedeemablePlatformInvite(
  db: Db,
  token: string,
): Promise<{ id: string }> {
  const tokenHash = await hashInviteToken(token);
  const invite = await db.query.platformInvites.findFirst({
    where: and(
      eq(schema.platformInvites.tokenHash, tokenHash),
      isNull(schema.platformInvites.deletedAt),
    ),
  });
  if (!invite) {
    throw new TRPCError({
      code: 'BAD_REQUEST',
      message: 'Invite link is invalid.',
    });
  }
  if (invite.redeemedAt !== null) {
    throw new TRPCError({
      code: 'BAD_REQUEST',
      message: 'Invite link has already been used.',
    });
  }
  if (invite.expiresAt < nowSec()) {
    throw new TRPCError({
      code: 'BAD_REQUEST',
      message: 'Invite link has expired.',
    });
  }
  return { id: invite.id };
}

// D1 batches don't hold read locks across the read-then-stage window; the
// `redeemedAt IS NULL` guard preserves first-redeemer attribution if two
// signups race the same token.
export function stageRedeemPlatformInvite(
  tx: Tx,
  inviteId: string,
  userId: string,
  now: number,
): void {
  tx.stage(
    tx.db
      .update(schema.platformInvites)
      .set({ redeemedAt: now, redeemedBy: userId, updatedAt: now })
      .where(
        and(
          eq(schema.platformInvites.id, inviteId),
          isNull(schema.platformInvites.redeemedAt),
        ),
      ),
  );
}
