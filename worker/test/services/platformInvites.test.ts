import { env } from 'cloudflare:test';
import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import { createDb } from '../../src/db/client';
import * as schema from '../../src/db/schema';
import { ServiceCtx, withTransaction } from '../../src/db/tx';
import { SignupBody } from '../../src/schemas/auth';
import { signup } from '../../src/services/auth';
import { createInvite } from '../../src/services/boardMembers';
import { createBoard, listBoards } from '../../src/services/boards';
import { createPlatformInvite } from '../../src/services/platformInvites';

const ALICE = { userId: 'user-alice' };
const AUTH_SCOPE = { userId: '__auth__' };

function db() {
  return createDb(env.DB);
}

async function wipe() {
  await env.DB.exec('DELETE FROM platform_invites');
  await env.DB.exec('DELETE FROM board_invites');
  await env.DB.exec('DELETE FROM board_members');
  await env.DB.exec('DELETE FROM board_items');
  await env.DB.exec('DELETE FROM boards');
  await env.DB.exec('DELETE FROM sessions');
  await env.DB.exec('DELETE FROM users');
  await env.DB.prepare(
    'INSERT INTO users (id, email, password_hash, created_at, updated_at) VALUES (?1, ?2, ?3, 0, 0)',
  )
    .bind(ALICE.userId, 'alice@example.com', 'hash')
    .run();
}

describe('platform invites', () => {
  beforeEach(wipe);

  it('stores only a hash of the token and sets a 7-day expiry', async () => {
    const { token, expiresAt } = await withTransaction(
      db(),
      env.IMAGES,
      ALICE,
      (tx) => createPlatformInvite(tx),
    );
    expect(token.length).toBeGreaterThan(20);

    const rows = await db().select().from(schema.platformInvites);
    expect(rows).toHaveLength(1);
    expect(rows[0].createdBy).toBe(ALICE.userId);
    expect(rows[0].tokenHash).not.toBe(token);
    expect(rows[0].tokenHash).toMatch(/^[0-9a-f]{64}$/);
    expect(rows[0].expiresAt).toBe(expiresAt);
    expect(rows[0].redeemedAt).toBeNull();
    expect(rows[0].redeemedBy).toBeNull();
  });

  it('lets a non-allowlisted user sign up with no board attached and marks redeemed', async () => {
    const { token } = await withTransaction(db(), env.IMAGES, ALICE, (tx) =>
      createPlatformInvite(tx),
    );

    const outcome = await withTransaction(db(), env.IMAGES, AUTH_SCOPE, (tx) =>
      signup(tx, 'bob@example.com', 'a-strong-password', new Set(), {
        invite: { kind: 'platform', token },
      }),
    );

    expect(outcome.user.email).toBe('bob@example.com');
    expect(outcome.invitedBoardId).toBeUndefined();

    const bobBoards = await listBoards(
      new ServiceCtx(db(), env.IMAGES, { userId: outcome.user.id }),
    );
    expect(bobBoards).toEqual([]);

    const [invite] = await db().select().from(schema.platformInvites);
    expect(invite.redeemedAt).not.toBeNull();
    expect(invite.redeemedBy).toBe(outcome.user.id);
  });

  it('rejects a second redemption and rolls back user creation', async () => {
    const { token } = await withTransaction(db(), env.IMAGES, ALICE, (tx) =>
      createPlatformInvite(tx),
    );

    await withTransaction(db(), env.IMAGES, AUTH_SCOPE, (tx) =>
      signup(tx, 'bob@example.com', 'a-strong-password', new Set(), {
        invite: { kind: 'platform', token },
      }),
    );

    await expect(
      withTransaction(db(), env.IMAGES, AUTH_SCOPE, (tx) =>
        signup(tx, 'carol@example.com', 'a-strong-password', new Set(), {
          invite: { kind: 'platform', token },
        }),
      ),
    ).rejects.toMatchObject({
      code: 'BAD_REQUEST',
      message: 'Invite link has already been used.',
    });

    const carol = await db().query.users.findFirst({
      where: eq(schema.users.email, 'carol@example.com'),
    });
    expect(carol).toBeUndefined();
  });

  it('rejects an expired token and rolls back user creation', async () => {
    const { token } = await withTransaction(db(), env.IMAGES, ALICE, (tx) =>
      createPlatformInvite(tx),
    );
    await env.DB.prepare('UPDATE platform_invites SET expires_at = 0').run();

    await expect(
      withTransaction(db(), env.IMAGES, AUTH_SCOPE, (tx) =>
        signup(tx, 'carol@example.com', 'a-strong-password', new Set(), {
          invite: { kind: 'platform', token },
        }),
      ),
    ).rejects.toMatchObject({
      code: 'BAD_REQUEST',
      message: 'Invite link has expired.',
    });

    const carol = await db().query.users.findFirst({
      where: eq(schema.users.email, 'carol@example.com'),
    });
    expect(carol).toBeUndefined();
  });

  it('rejects a soft-deleted invite token', async () => {
    const { token } = await withTransaction(db(), env.IMAGES, ALICE, (tx) =>
      createPlatformInvite(tx),
    );
    await env.DB.prepare('UPDATE platform_invites SET deleted_at = 1').run();

    await expect(
      withTransaction(db(), env.IMAGES, AUTH_SCOPE, (tx) =>
        signup(tx, 'carol@example.com', 'a-strong-password', new Set(), {
          invite: { kind: 'platform', token },
        }),
      ),
    ).rejects.toMatchObject({
      code: 'BAD_REQUEST',
      message: 'Invite link is invalid.',
    });
  });

  it('rejects unknown tokens and board invite tokens without creating a user', async () => {
    const board = await withTransaction(db(), env.IMAGES, ALICE, (tx) =>
      Promise.resolve(createBoard(tx, 'Private')),
    );
    const { token: boardToken } = await withTransaction(
      db(),
      env.IMAGES,
      ALICE,
      (tx) => createInvite(tx, board.id, 'editor'),
    );

    for (const badToken of ['not-a-real-token', boardToken]) {
      await expect(
        withTransaction(db(), env.IMAGES, AUTH_SCOPE, (tx) =>
          signup(tx, 'carol@example.com', 'a-strong-password', new Set(), {
            invite: { kind: 'platform', token: badToken },
          }),
        ),
      ).rejects.toMatchObject({
        code: 'BAD_REQUEST',
        message: 'Invite link is invalid.',
      });
    }

    const carol = await db().query.users.findFirst({
      where: eq(schema.users.email, 'carol@example.com'),
    });
    expect(carol).toBeUndefined();
  });

  it('validates the invite token before checking email existence (prevents email enumeration)', async () => {
    for (const kind of ['platform', 'board'] as const) {
      await expect(
        withTransaction(db(), env.IMAGES, AUTH_SCOPE, (tx) =>
          signup(tx, 'alice@example.com', 'a-strong-password', new Set(), {
            invite: { kind, token: 'forged-token' },
          }),
        ),
      ).rejects.toMatchObject({
        code: 'BAD_REQUEST',
        message: 'Invite link is invalid.',
      });
    }
  });

  it('does not consume the token when signup fails on duplicate email', async () => {
    const { token } = await withTransaction(db(), env.IMAGES, ALICE, (tx) =>
      createPlatformInvite(tx),
    );

    await expect(
      withTransaction(db(), env.IMAGES, AUTH_SCOPE, (tx) =>
        signup(tx, 'alice@example.com', 'a-strong-password', new Set(), {
          invite: { kind: 'platform', token },
        }),
      ),
    ).rejects.toMatchObject({ code: 'email_taken' });

    const [invite] = await db().select().from(schema.platformInvites);
    expect(invite.redeemedAt).toBeNull();
  });

  it('SignupBody rejects providing both inviteToken and platformInviteToken', () => {
    const res = SignupBody.safeParse({
      email: 'bob@example.com',
      password: 'a-strong-password',
      inviteToken: 'board-tok',
      platformInviteToken: 'platform-tok',
    });
    expect(res.success).toBe(false);
  });
});
