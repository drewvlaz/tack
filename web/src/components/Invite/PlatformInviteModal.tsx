import { useState } from 'react';
import { useCreatePlatformInvite } from '../../hooks/server/useCreatePlatformInvite';
import { useToastsStore } from '../../store/toasts';
import Modal from '../shared/Modal';
import InviteLinkSection from './InviteLinkSection';

export default function PlatformInviteModal({
  open,
  onClose,
}: {
  open: boolean;
  onClose: () => void;
}) {
  const createInvite = useCreatePlatformInvite();
  const [latestLink, setLatestLink] = useState<string | null>(null);
  const showToast = useToastsStore((s) => s.show);

  async function generate() {
    try {
      const { token } = await createInvite.mutateAsync();
      setLatestLink(`${window.location.origin}/join/${token}`);
    } catch (err) {
      showToast({
        kind: 'error',
        message:
          err instanceof Error ? err.message : 'Failed to create invite.',
      });
    }
  }

  return (
    <Modal open={open} ariaLabel="Invite to Tack" onClose={onClose}>
      <div className="flex items-baseline justify-between">
        <h3 className="text-fg text-sm font-medium">Invite to Tack</h3>
        <button
          type="button"
          onClick={onClose}
          aria-label="Close"
          className="text-fg-subtle hover:text-fg focus-visible:ring-focus rounded text-xs outline-none focus-visible:ring-2"
        >
          Close
        </button>
      </div>
      <p className="text-fg-muted mt-1 text-xs">
        Share a link to let someone create their own Tack account without adding
        them to any of your boards.
      </p>

      <InviteLinkSection
        link={latestLink}
        isPending={createInvite.isPending}
        onGenerate={generate}
      />
    </Modal>
  );
}
