import { useEffect, useRef, useState } from 'react';
import { AuthFetchError } from '../../api/auth';
import { useAcceptInvite } from '../../hooks/server/useAcceptInvite';
import { useLogin } from '../../hooks/server/useLogin';
import { useMe } from '../../hooks/server/useMe';
import { useSignup } from '../../hooks/server/useSignup';
import { useBoardsStore } from '../../store/boards';
import Button from '../shared/Button';
import PasswordField from '../shared/PasswordField';
import TextField from '../shared/TextField';
import InviteCard from './InviteCard';

type Mode = 'login' | 'signup';

// Landing for `/i/:token`. Three branches:
//   1. Logged in: one-click accept, then drop into the board.
//   2. Logged out (login tab): credentials → login → auto-accept → drop in.
//   3. Logged out (signup tab): credentials + token → signup-with-bypass
//      atomically grants membership and returns invitedBoardId; we skip the
//      separate accept step.
//
// `onAccepted` lets the parent (App) swap us out for the main canvas + clean
// the URL (replaceState '/'). We also pre-set activeBoardId so the canvas
// opens on the joined board.
export default function InviteScreen({
  token,
  onAccepted,
}: {
  token: string;
  onAccepted: (boardId: string) => void;
}) {
  const { data: me, isLoading: meLoading } = useMe();
  const accept = useAcceptInvite();
  const login = useLogin();
  const signup = useSignup();
  const setActiveBoardId = useBoardsStore((s) => s.setActiveBoardId);

  // Logged-in path: kick off the accept exactly once when we know who the
  // user is. Skip during/after signup — signup-with-token already redeemed
  // the invite atomically, and useSignup populates ME_QUERY_KEY before the
  // mutate onSuccess unmounts this screen.
  const { mutate: acceptMutate } = accept;
  const acceptedRef = useRef(false);
  useEffect(() => {
    if (
      meLoading ||
      !me ||
      acceptedRef.current ||
      signup.isPending ||
      signup.isSuccess
    ) {
      return;
    }
    acceptedRef.current = true;
    acceptMutate(token, {
      onSuccess: ({ boardId }) => {
        setActiveBoardId(boardId);
        onAccepted(boardId);
      },
    });
  }, [
    me,
    meLoading,
    token,
    acceptMutate,
    setActiveBoardId,
    onAccepted,
    signup.isPending,
    signup.isSuccess,
  ]);

  if (meLoading) {
    return <div className="bg-surface h-screen w-screen" />;
  }

  if (me) {
    return (
      <InviteCard title="Joining board…" subtitle={`Signed in as ${me.email}`}>
        {accept.error ? (
          <div className="space-y-3">
            <p className="text-danger text-xs">
              {accept.error instanceof Error
                ? accept.error.message
                : 'Invite link is invalid.'}
            </p>
            <Button
              block
              onClick={() => {
                acceptedRef.current = false;
                accept.mutate(token, {
                  onSuccess: ({ boardId }) => {
                    setActiveBoardId(boardId);
                    onAccepted(boardId);
                  },
                });
              }}
            >
              Try again
            </Button>
          </div>
        ) : (
          <p className="text-fg-muted text-xs">Hang tight…</p>
        )}
      </InviteCard>
    );
  }

  return (
    <LoggedOutInvite
      token={token}
      login={login}
      signup={signup}
      onSignupAccepted={(boardId) => {
        setActiveBoardId(boardId);
        onAccepted(boardId);
      }}
    />
  );
}

function LoggedOutInvite({
  token,
  login,
  signup,
  onSignupAccepted,
}: {
  token: string;
  login: ReturnType<typeof useLogin>;
  signup: ReturnType<typeof useSignup>;
  onSignupAccepted: (boardId: string) => void;
}) {
  const [mode, setMode] = useState<Mode>('signup');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');

  const active = mode === 'login' ? login : signup;

  function submit(e: React.FormEvent) {
    e.preventDefault();
    if (mode === 'login') {
      login.mutate({ email: email.trim(), password });
    } else {
      signup.mutate(
        {
          email: email.trim(),
          password,
          invite: { kind: 'board', token },
        },
        {
          onSuccess: (res) => {
            if (res.invitedBoardId) {
              onSignupAccepted(res.invitedBoardId);
            }
          },
        },
      );
    }
  }

  const errorMessage =
    active.error instanceof AuthFetchError
      ? active.error.message
      : active.error
        ? 'Something went wrong. Try again.'
        : null;

  return (
    <InviteCard
      title="You've been invited"
      subtitle="Sign in or create an account to join the board."
    >
      <div
        role="tablist"
        aria-label="Authentication mode"
        className="ring-border/60 bg-surface-raised mb-4 flex rounded-md p-1 ring-1"
      >
        {(['signup', 'login'] as const).map((m) => (
          <button
            key={m}
            type="button"
            role="tab"
            aria-selected={mode === m}
            onClick={() => setMode(m)}
            className={`focus-visible:ring-focus flex-1 rounded px-3 py-1.5 text-xs font-medium transition-colors outline-none focus-visible:ring-2 ${
              mode === m
                ? 'bg-surface-muted text-fg'
                : 'text-fg-muted hover:text-fg'
            }`}
          >
            {m === 'signup' ? 'Create account' : 'Sign in'}
          </button>
        ))}
      </div>

      <form onSubmit={submit} className="space-y-3">
        <TextField
          label="Email"
          name="email"
          type="email"
          autoComplete="email"
          required
          value={email}
          onChange={(e) => setEmail(e.target.value)}
        />
        <PasswordField
          autoComplete={mode === 'login' ? 'current-password' : 'new-password'}
          required
          minLength={mode === 'signup' ? 8 : undefined}
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          error={errorMessage}
        />

        <Button type="submit" block loading={active.isPending}>
          {active.isPending
            ? mode === 'login'
              ? 'Signing in…'
              : 'Creating account…'
            : mode === 'login'
              ? 'Sign in & join'
              : 'Create account & join'}
        </Button>
      </form>
    </InviteCard>
  );
}
