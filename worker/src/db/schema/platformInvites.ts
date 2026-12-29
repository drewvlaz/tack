import { integer, sqliteTable, text } from 'drizzle-orm/sqlite-core';
import { baseColumns } from './base';
import { users } from './users';

export const platformInvites = sqliteTable('platform_invites', {
  ...baseColumns(),
  tokenHash: text('token_hash').notNull().unique(),
  createdBy: text('created_by')
    .notNull()
    .references(() => users.id, { onDelete: 'cascade' }),
  expiresAt: integer('expires_at').notNull(),
  redeemedAt: integer('redeemed_at'),
  redeemedBy: text('redeemed_by').references(() => users.id, {
    onDelete: 'set null',
  }),
});
