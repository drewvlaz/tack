import { env } from 'cloudflare:test';
import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import { createDb } from '../../src/db/client';
import * as schema from '../../src/db/schema';
import type { Scope } from '../../src/db/tx';
import { ServiceCtx, withTransaction } from '../../src/db/tx';
import {
  addBoardItem,
  addTextItem,
  listBoardItems,
  patchProductItem,
  setImageRotation,
  setPrimaryImage,
} from '../../src/services/boardItems';
import { createBoard } from '../../src/services/boards';

const OWNER_ID = 'user-owner';
const VIEWER_ID = 'user-viewer';
const STRANGER_ID = 'user-stranger';
const OWNER_SCOPE: Scope = { userId: OWNER_ID };
const VIEWER_SCOPE: Scope = { userId: VIEWER_ID };
const STRANGER_SCOPE: Scope = { userId: STRANGER_ID };

function db() {
  return createDb(env.DB);
}

function ctx(scope: Scope = OWNER_SCOPE): ServiceCtx {
  return new ServiceCtx(db(), env.IMAGES, scope);
}

async function wipe() {
  await env.DB.exec('DELETE FROM board_item_images');
  await env.DB.exec('DELETE FROM board_items');
  await env.DB.exec('DELETE FROM board_members');
  await env.DB.exec('DELETE FROM boards');
  await env.DB.exec('DELETE FROM sessions');
  await env.DB.exec('DELETE FROM users');
  await db()
    .insert(schema.users)
    .values([
      {
        id: OWNER_ID,
        email: 'owner@local',
        passwordHash: 'unused',
        createdAt: 0,
        updatedAt: 0,
      },
      {
        id: VIEWER_ID,
        email: 'viewer@local',
        passwordHash: 'unused',
        createdAt: 0,
        updatedAt: 0,
      },
      {
        id: STRANGER_ID,
        email: 'stranger@local',
        passwordHash: 'unused',
        createdAt: 0,
        updatedAt: 0,
      },
    ]);
}

async function seedProduct() {
  const board = await withTransaction(db(), env.IMAGES, OWNER_SCOPE, (tx) =>
    Promise.resolve(createBoard(tx, 'Board')),
  );
  await db().insert(schema.boardMembers).values({
    id: 'member-viewer',
    boardId: board.id,
    userId: VIEWER_ID,
    role: 'viewer',
    invitedBy: OWNER_ID,
    createdAt: 0,
    updatedAt: 0,
  });
  const item = await withTransaction(db(), env.IMAGES, OWNER_SCOPE, (tx) =>
    addBoardItem(tx, board.id, {
      sourceUrl: 'https://example.com/jacket',
      title: 'Chore Jacket',
      brand: 'Workwear Co',
      description: 'Heavy canvas.',
      price: 180,
      currency: 'USD',
      details: [],
      images: [
        {
          kind: 'external',
          url: 'https://cdn.example.com/1.jpg',
          sourceUrl: 'https://cdn.example.com/1.jpg',
        },
        {
          kind: 'external',
          url: 'https://cdn.example.com/2.jpg',
          sourceUrl: 'https://cdn.example.com/2.jpg',
        },
      ],
      x: 0,
      y: 0,
    }),
  );
  if (item.kind !== 'product') {
    throw new Error('expected product');
  }
  return { board, item };
}

describe('product overrides & image rotation', () => {
  beforeEach(async () => {
    await wipe();
  });

  it('patchProductItem layers overrides over parsed fields and resets cleanly', async () => {
    const { board, item } = await seedProduct();

    const updated = await withTransaction(db(), env.IMAGES, OWNER_SCOPE, (tx) =>
      patchProductItem(tx, item.id, {
        price: 129.99,
        currency: 'EUR',
        title: '  Sale Jacket  ',
      }),
    );
    if (updated.kind !== 'product') {
      throw new Error('expected product');
    }
    expect(updated.price).toBe(129.99);
    expect(updated.currency).toBe('EUR');
    expect(updated.title).toBe('Sale Jacket');
    expect(updated.brand).toBe('Workwear Co');
    expect(updated.overriddenFields).toEqual(['title', 'price', 'currency']);

    // Persisted on subsequent listBoardItems.
    const listed = (await listBoardItems(ctx(), board.id))[0];
    if (listed.kind !== 'product') {
      throw new Error('expected product');
    }
    expect(listed.price).toBe(129.99);
    expect(listed.currency).toBe('EUR');
    expect(listed.overriddenFields).toEqual(['title', 'price', 'currency']);

    // Underlying parsed columns are still intact in DB.
    const raw = await db().query.boardItems.findFirst({
      where: eq(schema.boardItems.id, item.id),
    });
    expect(raw?.price).toBe(180);
    expect(raw?.currency).toBe('USD');
    expect(raw?.title).toBe('Chore Jacket');

    // Resetting price + currency restores the parsed values while keeping title.
    const afterReset = await withTransaction(
      db(),
      env.IMAGES,
      OWNER_SCOPE,
      (tx) => patchProductItem(tx, item.id, { reset: ['price', 'currency'] }),
    );
    if (afterReset.kind !== 'product') {
      throw new Error('expected product');
    }
    expect(afterReset.price).toBe(180);
    expect(afterReset.currency).toBe('USD');
    expect(afterReset.title).toBe('Sale Jacket');
    expect(afterReset.overriddenFields).toEqual(['title']);
  });

  it('explicit null override hides parsed price instead of falling back', async () => {
    const { board, item } = await seedProduct();

    const cleared = await withTransaction(db(), env.IMAGES, OWNER_SCOPE, (tx) =>
      patchProductItem(tx, item.id, { price: null, brand: '   ' }),
    );
    if (cleared.kind !== 'product') {
      throw new Error('expected product');
    }
    expect(cleared.price).toBeNull();
    expect(cleared.brand).toBeNull();
    expect(cleared.overriddenFields).toEqual(['brand', 'price']);

    const listed = (await listBoardItems(ctx(), board.id))[0];
    if (listed.kind !== 'product') {
      throw new Error('expected product');
    }
    expect(listed.price).toBeNull();
    expect(listed.brand).toBeNull();
  });

  it('overrides survive underlying parsed column updates (reparse semantics)', async () => {
    const { board, item } = await seedProduct();

    await withTransaction(db(), env.IMAGES, OWNER_SCOPE, (tx) =>
      patchProductItem(tx, item.id, { price: 95 }),
    );

    // Simulate reparse updating parsed price & title underneath.
    await db()
      .update(schema.boardItems)
      .set({ price: 210, title: 'Chore Jacket v2' })
      .where(eq(schema.boardItems.id, item.id));

    const listed = (await listBoardItems(ctx(), board.id))[0];
    if (listed.kind !== 'product') {
      throw new Error('expected product');
    }
    // Overridden price sticks; untouched title picks up fresh parsed value.
    expect(listed.price).toBe(95);
    expect(listed.title).toBe('Chore Jacket v2');

    // Resetting price now reveals the freshly reparsed value (210).
    const reset = await withTransaction(db(), env.IMAGES, OWNER_SCOPE, (tx) =>
      patchProductItem(tx, item.id, { reset: ['price'] }),
    );
    if (reset.kind !== 'product') {
      throw new Error('expected product');
    }
    expect(reset.price).toBe(210);
    expect(reset.overriddenFields).toEqual([]);
  });

  it('patchProductItem rejects text items, viewers, and non-members', async () => {
    const { board, item } = await seedProduct();
    const text = await withTransaction(db(), env.IMAGES, OWNER_SCOPE, (tx) =>
      addTextItem(tx, board.id, { content: 'note', x: 0, y: 0 }),
    );

    await expect(
      withTransaction(db(), env.IMAGES, OWNER_SCOPE, (tx) =>
        patchProductItem(tx, text.id, { price: 10 }),
      ),
    ).rejects.toMatchObject({ code: 'BAD_REQUEST' });

    await expect(
      withTransaction(db(), env.IMAGES, VIEWER_SCOPE, (tx) =>
        patchProductItem(tx, item.id, { price: 10 }),
      ),
    ).rejects.toMatchObject({ code: 'FORBIDDEN' });

    await expect(
      withTransaction(db(), env.IMAGES, STRANGER_SCOPE, (tx) =>
        patchProductItem(tx, item.id, { price: 10 }),
      ),
    ).rejects.toMatchObject({ code: 'NOT_FOUND' });
  });

  it('setImageRotation persists rotation per image and travels with primary promotion', async () => {
    const { board, item } = await seedProduct();
    const secondImage = item.images[1];

    await withTransaction(db(), env.IMAGES, OWNER_SCOPE, (tx) =>
      setImageRotation(tx, item.id, secondImage.id, 90),
    );
    await withTransaction(db(), env.IMAGES, OWNER_SCOPE, (tx) =>
      setPrimaryImage(tx, item.id, secondImage.id),
    );

    const listed = (await listBoardItems(ctx(), board.id))[0];
    if (listed.kind !== 'product') {
      throw new Error('expected product');
    }
    expect(listed.images[0].id).toBe(secondImage.id);
    expect(listed.images[0].rotation).toBe(90);
    expect(listed.images[1].rotation).toBe(0);
  });

  it('setImageRotation rejects foreign images, viewers, and non-members', async () => {
    const { item } = await seedProduct();
    const imgId = item.images[0].id;

    await expect(
      withTransaction(db(), env.IMAGES, OWNER_SCOPE, (tx) =>
        setImageRotation(tx, item.id, 'nonexistent-image', 90),
      ),
    ).rejects.toMatchObject({ code: 'BAD_REQUEST' });

    await expect(
      withTransaction(db(), env.IMAGES, VIEWER_SCOPE, (tx) =>
        setImageRotation(tx, item.id, imgId, 90),
      ),
    ).rejects.toMatchObject({ code: 'FORBIDDEN' });

    await expect(
      withTransaction(db(), env.IMAGES, STRANGER_SCOPE, (tx) =>
        setImageRotation(tx, item.id, imgId, 90),
      ),
    ).rejects.toMatchObject({ code: 'NOT_FOUND' });
  });
});
