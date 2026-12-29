import { useState } from 'react';
import { AuthFetchError } from '../../api/auth';
import { useMe } from '../../hooks/server/useMe';
import { useSignup } from '../../hooks/server/useSignup';
import Button from '../shared/Button';
import PasswordField from '../shared/PasswordField';
import TextField from '../shared/TextField';
import InviteCard from './InviteCard';

export default function JoinScreen({
  token,
  onDone,
}: {
  token: string;
  onDone: () => void;
}) {
  const { data: me, isLoading: meLoading } = useMe();
  const signup = useSignup();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');

  if (meLoading) {
    return <div className="bg-surface h-screen w-screen" />;
  }

  if (me) {
    return (
      <InviteCard
        title="You're already signed in"
        subtitle={`Signed in as ${me.email}. This invite link is for creating a new Tack account.`}
      >
        <Button block onClick={onDone}>
          Go to Tack
        </Button>
      </InviteCard>
    );
  }

  function submit(e: React.FormEvent) {
    e.preventDefault();
    signup.mutate(
      {
        email: email.trim(),
        password,
        invite: { kind: 'platform', token },
      },
      { onSuccess: onDone },
    );
  }

  const errorMessage =
    signup.error instanceof AuthFetchError
      ? signup.error.message
      : signup.error
        ? 'Something went wrong. Try again.'
        : null;

  return (
    <InviteCard
      title="You've been invited to Tack"
      subtitle="Create your account to get started."
    >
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
          autoComplete="new-password"
          required
          minLength={8}
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          error={errorMessage}
        />

        <Button type="submit" block loading={signup.isPending}>
          {signup.isPending ? 'Creating account…' : 'Create account'}
        </Button>
      </form>

      <p className="text-fg-subtle mt-4 text-center text-xs">
        Already have an account?{' '}
        <button
          type="button"
          onClick={onDone}
          className="text-fg-muted hover:text-fg focus-visible:ring-focus rounded underline underline-offset-2 outline-none focus-visible:ring-2"
        >
          Sign in
        </button>
      </p>
    </InviteCard>
  );
}
