import { useMutation } from '@tanstack/react-query';
import { createPlatformInvite } from '../../api/invites';

export function useCreatePlatformInvite() {
  return useMutation({
    mutationFn: () => createPlatformInvite(),
  });
}
