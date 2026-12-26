import { describe, expect, it } from 'vitest';
import { z } from 'zod';
import boards from '../../../ios/TackTests/Fixtures/boards.json';
import items from '../../../ios/TackTests/Fixtures/items.json';
import parse from '../../../ios/TackTests/Fixtures/parse.json';
import { BoardItemSchema, BoardSchema } from '../../src/schemas/board';
import { ParseResultSchema } from '../../src/schemas/parse';

describe('iPhone app fixtures match the current wire format', () => {
  it.each([
    ['boards.json', z.array(BoardSchema), boards],
    ['items.json', z.array(BoardItemSchema), items],
    ['parse.json', ParseResultSchema, parse],
  ])('%s', (_name, schema, fixture) => {
    expect(schema.parse(fixture.result.data)).toEqual(fixture.result.data);
  });
});
