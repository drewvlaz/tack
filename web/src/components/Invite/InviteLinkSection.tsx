import type { ReactNode } from 'react';
import { useToastsStore } from '../../store/toasts';
import Button from '../shared/Button';

export default function InviteLinkSection({
  link,
  isPending,
  onGenerate,
  leading,
}: {
  link: string | null;
  isPending: boolean;
  onGenerate: () => void;
  leading?: ReactNode;
}) {
  const showToast = useToastsStore((s) => s.show);

  async function copy() {
    if (!link) {
      return;
    }
    try {
      await navigator.clipboard.writeText(link);
      showToast({ kind: 'success', message: 'Invite link copied.' });
    } catch {
      showToast({
        kind: 'error',
        message: 'Copy failed — select the link manually.',
      });
    }
  }

  return (
    <section className="mt-5">
      <p className="text-fg-subtle text-[11px] font-medium tracking-wider uppercase">
        Invite link
      </p>
      <div className="mt-2 flex items-center gap-2">
        {leading}
        <Button size="sm" loading={isPending} onClick={onGenerate}>
          {link ? 'New link' : 'Generate link'}
        </Button>
        <span className="text-fg-subtle text-[11px]">Single-use, 7 days.</span>
      </div>
      {link && (
        <div className="ring-border/60 bg-surface-muted mt-2 flex items-center gap-2 rounded-md p-2 ring-1">
          <code className="text-fg flex-1 truncate text-[11px]">{link}</code>
          <Button size="sm" variant="secondary" onClick={copy}>
            Copy
          </Button>
        </div>
      )}
    </section>
  );
}
