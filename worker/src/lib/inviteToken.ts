import { b64uEncode } from './b64url';

const INVITE_TOKEN_BYTES = 32;
export const INVITE_TTL_SECONDS = 60 * 60 * 24 * 7;

export function genInviteToken(): string {
  return b64uEncode(crypto.getRandomValues(new Uint8Array(INVITE_TOKEN_BYTES)));
}

export async function hashInviteToken(rawToken: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    'SHA-256',
    new TextEncoder().encode(rawToken),
  );
  return [...new Uint8Array(digest)]
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}
