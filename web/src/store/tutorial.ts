import { create } from 'zustand';

type TutorialStore = {
  open: boolean;
  openTour: () => void;
  closeTour: () => void;
};

export const useTutorialStore = create<TutorialStore>((set) => ({
  open: false,
  openTour: () => set({ open: true }),
  closeTour: () => set({ open: false }),
}));
