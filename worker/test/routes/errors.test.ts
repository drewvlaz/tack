import { TRPCError } from '@trpc/server';
import { Hono } from 'hono';
import { describe, expect, it } from 'vitest';
import { authErrorResponse } from '../../src/routes/auth/errors';
import { AuthError } from '../../src/services/auth';

function runWith(err: unknown) {
  const app = new Hono();
  app.get('/t', (c) => authErrorResponse(c, err));
  return app.request('/t');
}

describe('authErrorResponse', () => {
  it('maps TRPCError BAD_REQUEST from invite redemption to 400 with message', async () => {
    const res = await runWith(
      new TRPCError({
        code: 'BAD_REQUEST',
        message: 'Invite link has already been used.',
      }),
    );
    expect(res.status).toBe(400);
    expect(await res.json()).toEqual({
      error: 'invalid_invite',
      message: 'Invite link has already been used.',
    });
  });

  it('maps AuthError codes to expected HTTP statuses', async () => {
    const taken = await runWith(new AuthError('email_taken', 'Taken'));
    expect(taken.status).toBe(409);

    const creds = await runWith(
      new AuthError('invalid_credentials', 'Invalid'),
    );
    expect(creds.status).toBe(401);
  });

  it('returns 500 for unexpected errors', async () => {
    const res = await runWith(new Error('boom'));
    expect(res.status).toBe(500);
  });
});
