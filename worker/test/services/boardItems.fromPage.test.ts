import { env } from 'cloudflare:test';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { createDb } from '../../src/db/client';
import * as schema from '../../src/db/schema';
import { ServiceCtx, withTransaction } from '../../src/db/tx';
import type { AddFromPageInput } from '../../src/schemas/parse';
import {
  addItemFromPage,
  deleteBoardItem,
  findOpenSpot,
  listBoardItems,
} from '../../src/services/boardItems';
import { createBoard } from '../../src/services/boards';

const SCOPE = { userId: 'user-page' };
const db = () => createDb(env.DB);
const inTx = <T>(fn: Parameters<typeof withTransaction<T>>[3]) =>
  withTransaction(db(), env.IMAGES, SCOPE, fn);

const HTML = `<html><head><title>Coat | Shop</title>
  <meta property="og:title" content="Wool Coat"></head><body>Coat</body></html>`;

describe('addItemFromPage', () => {
  let page: AddFromPageInput;
  const fetchMock = vi.fn(async () => new Response('blocked', { status: 403 }));

  const add = (input: AddFromPageInput) =>
    inTx((tx) => addItemFromPage(tx, input, 'test-key'));
  const items = () =>
    listBoardItems(new ServiceCtx(db(), env.IMAGES, SCOPE), page.boardId);

  beforeEach(async () => {
    vi.stubGlobal('fetch', fetchMock);
    fetchMock.mockClear();
    for (const table of ['board_items', 'boards', 'sessions', 'users']) {
      await env.DB.exec(`DELETE FROM ${table}`);
    }
    await db().insert(schema.users).values({
      id: SCOPE.userId,
      email: 'page@local',
      passwordHash: 'unused-in-tests',
      createdAt: 0,
      updatedAt: 0,
    });
    const board = await inTx((tx) => Promise.resolve(createBoard(tx, 'B')));
    page = {
      id: crypto.randomUUID(),
      boardId: board.id,
      url: 'https://shop.example.com/coat',
      title: 'Coat | Shop',
      html: HTML,
    };
  });

  afterEach(() => vi.unstubAllGlobals());

  it('adds the product it reads from the supplied page', async () => {
    await add(page);
    expect(await items()).toMatchObject([
      { id: page.id, title: 'Wool Coat', sourceUrl: page.url },
    ]);
  });

  it('adds the link and title when the page cannot be fetched', async () => {
    await add({ ...page, html: null });
    expect(await items()).toMatchObject([
      { title: 'Coat | Shop', sourceUrl: page.url, images: [] },
    ]);
  });

  it('adds an item once when the request is sent again', async () => {
    await add(page);
    await add(page);
    expect(await items()).toHaveLength(1);
  });

  it('does not bring back a trashed item when the request is sent again', async () => {
    await add(page);
    await inTx((tx) => deleteBoardItem(tx, page.id));
    await add(page);
    expect(await items()).toHaveLength(0);
  });

  it('rejects a board the caller cannot see before reading the page', async () => {
    await expect(add({ ...page, boardId: 'other' })).rejects.toMatchObject({
      code: 'NOT_FOUND',
    });
    expect(fetchMock).not.toHaveBeenCalled();
  });
});

describe('findOpenSpot', () => {
  const card = (x: number, y: number) => ({ x, y, width: 220, height: 400 });

  it('starts at the origin on an empty board', () => {
    expect(findOpenSpot([])).toEqual({ x: 0, y: 0 });
  });

  it('fills the bottom row, then starts a new one', () => {
    const cards = [card(10, 20)];
    for (let i = 0; i < 4; i++) {
      cards.push(card(findOpenSpot(cards).x, findOpenSpot(cards).y));
    }
    expect(cards.map((c) => [c.x, c.y])).toEqual([
      [10, 20],
      [270, 20],
      [530, 20],
      [790, 20],
      [10, 460],
    ]);
  });
});
