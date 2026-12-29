import { trpc } from '../lib/trpc';

export async function createPlatformInvite(): Promise<{
  token: string;
  expiresAt: number;
}> {
  return trpc.invites.create.mutate();
}
