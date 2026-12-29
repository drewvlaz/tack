import { useState } from 'react';
import { type InviteRole } from '../../api/boards';
import { useBoardMembers } from '../../hooks/server/useBoardMembers';
import { useBoardRole } from '../../hooks/server/useBoards';
import { useInviteToBoard } from '../../hooks/server/useInviteToBoard';
import { useRemoveMember } from '../../hooks/server/useRemoveMember';
import { useUpdateMemberRole } from '../../hooks/server/useUpdateMemberRole';
import { can, P } from '../../lib/permissions';
import { useToastsStore } from '../../store/toasts';
import InviteLinkSection from '../Invite/InviteLinkSection';
import Modal from '../shared/Modal';

export default function MembersPanel({
  open,
  boardId,
  boardName,
  onClose,
}: {
  open: boolean;
  boardId: string;
  boardName: string;
  onClose: () => void;
}) {
  const role = useBoardRole(boardId);
  const canManage = can(role, P.BoardManage);
  const { members, isLoading } = useBoardMembers(open ? boardId : null);
  const invite = useInviteToBoard();
  const removeMember = useRemoveMember(boardId);
  const updateMemberRole = useUpdateMemberRole(boardId);
  const [latestLink, setLatestLink] = useState<string | null>(null);
  const [inviteRole, setInviteRole] = useState<InviteRole>('editor');
  const showToast = useToastsStore((s) => s.show);

  async function generate() {
    try {
      const { token } = await invite.mutateAsync({ boardId, role: inviteRole });
      setLatestLink(`${window.location.origin}/i/${token}`);
    } catch (err) {
      showToast({
        kind: 'error',
        message:
          err instanceof Error ? err.message : 'Failed to create invite.',
      });
    }
  }

  return (
    <Modal open={open} ariaLabel={`Share ${boardName}`} onClose={onClose}>
      <div className="flex items-baseline justify-between">
        <h3 className="text-fg text-sm font-medium">
          {canManage ? 'Share board' : 'People on this board'}
        </h3>
        <button
          type="button"
          onClick={onClose}
          aria-label="Close"
          className="text-fg-subtle hover:text-fg focus-visible:ring-focus rounded text-xs outline-none focus-visible:ring-2"
        >
          Close
        </button>
      </div>
      <p className="text-fg-muted mt-1 truncate text-xs" title={boardName}>
        {boardName}
      </p>

      {canManage && (
        <InviteLinkSection
          link={latestLink}
          isPending={invite.isPending}
          onGenerate={generate}
          leading={
            <RolePicker
              value={inviteRole}
              onChange={(r) => {
                setInviteRole(r);
                setLatestLink(null);
              }}
              ariaLabel="Invite role"
            />
          }
        />
      )}

      <section className="mt-6">
        <p className="text-fg-subtle text-[11px] font-medium tracking-wider uppercase">
          People with access
        </p>
        {isLoading ? (
          <p className="text-fg-subtle mt-2 text-xs">Loading…</p>
        ) : (
          <ul className="mt-2 max-h-60 space-y-1 overflow-y-auto">
            {members.map((m) => {
              const isMemberRow = m.role !== 'owner';
              return (
                <li
                  key={m.userId}
                  className="hover:bg-surface-muted/60 group flex items-center gap-3 rounded-md px-2 py-1.5"
                >
                  <span className="text-fg flex-1 truncate text-xs">
                    {m.email}
                  </span>
                  {canManage && isMemberRow ? (
                    <RolePicker
                      value={m.role as InviteRole}
                      onChange={(role) =>
                        updateMemberRole.mutate(
                          { userId: m.userId, role },
                          {
                            onSuccess: () =>
                              showToast({
                                kind: 'success',
                                message: `${m.email} is now ${role}`,
                              }),
                            onError: (err) =>
                              showToast({
                                kind: 'error',
                                message:
                                  err instanceof Error
                                    ? err.message
                                    : 'Failed to update role.',
                              }),
                          },
                        )
                      }
                      ariaLabel={`Role for ${m.email}`}
                      compact
                    />
                  ) : (
                    <span className="text-fg-subtle text-[11px] tracking-wider uppercase">
                      {m.role}
                    </span>
                  )}
                  {canManage && isMemberRow && (
                    <button
                      type="button"
                      onClick={() =>
                        removeMember.mutate(m.userId, {
                          onSuccess: () =>
                            showToast({
                              kind: 'success',
                              message: `Removed ${m.email}`,
                            }),
                          onError: (err) =>
                            showToast({
                              kind: 'error',
                              message:
                                err instanceof Error
                                  ? err.message
                                  : 'Failed to remove member.',
                            }),
                        })
                      }
                      disabled={removeMember.isPending}
                      className="text-fg-subtle hover:text-fg focus-visible:ring-focus rounded text-[11px] opacity-0 transition-opacity outline-none group-hover:opacity-100 focus-visible:opacity-100 focus-visible:ring-2 disabled:opacity-40"
                    >
                      Remove
                    </button>
                  )}
                </li>
              );
            })}
          </ul>
        )}
      </section>
    </Modal>
  );
}

function RolePicker({
  value,
  onChange,
  ariaLabel,
  compact = false,
}: {
  value: InviteRole;
  onChange: (role: InviteRole) => void;
  ariaLabel: string;
  compact?: boolean;
}) {
  return (
    <select
      value={value}
      onChange={(e) => onChange(e.target.value as InviteRole)}
      aria-label={ariaLabel}
      className={`ring-border/60 bg-surface text-fg rounded-md ring-1 ${
        compact ? 'px-1.5 py-0.5 text-[11px]' : 'px-2 py-1 text-xs'
      } focus-visible:ring-fg-muted focus-visible:ring-2 focus-visible:outline-none`}
    >
      <option value="editor">Editor</option>
      <option value="viewer">Viewer</option>
    </select>
  );
}
