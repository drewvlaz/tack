import { useCallback, useEffect } from 'react';
import { useMe } from '../../hooks/server/useMe';
import { useHotkey } from '../../hooks/useHotkey';
import { getItem, setItem } from '../../lib/storage';
import { useTutorialStore } from '../../store/tutorial';
import SpotlightTour from '../shared/SpotlightTour';
import { TACK_TUTORIAL_STEPS } from './tackSteps';

function seenStorageKey(userId: string): string {
  return `tutorial.seen:${userId}`;
}

function OnboardingTourForUser({ userId }: { userId: string }) {
  const open = useTutorialStore((s) => s.open);
  const openTour = useTutorialStore((s) => s.openTour);
  const closeTour = useTutorialStore((s) => s.closeTour);

  useEffect(() => {
    if (getItem(seenStorageKey(userId)) !== '1') {
      openTour();
    }
    return () => {
      closeTour();
    };
  }, [userId, openTour, closeTour]);

  const handleClose = useCallback(() => {
    setItem(seenStorageKey(userId), '1');
    closeTour();
  }, [userId, closeTour]);

  useHotkey('shift+?', openTour, { scope: 'global', enabled: !open });

  return (
    <SpotlightTour
      open={open}
      steps={TACK_TUTORIAL_STEPS}
      onClose={handleClose}
    />
  );
}

export default function OnboardingTour() {
  const { data: me } = useMe();
  if (!me) {
    return null;
  }
  return <OnboardingTourForUser key={me.id} userId={me.id} />;
}
