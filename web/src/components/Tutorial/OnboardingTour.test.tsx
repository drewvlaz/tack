import { act, fireEvent, render, screen } from '@testing-library/react';
import type { ReactElement } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { HotkeyProvider } from '../../hooks/HotkeyProvider';
import { useTutorialStore } from '../../store/tutorial';
import OnboardingTour from './OnboardingTour';

function renderWithHotkeys(ui: ReactElement) {
  return render(<HotkeyProvider>{ui}</HotkeyProvider>);
}

const mockUseMe = vi.fn();

vi.mock('../../hooks/server/useMe', () => ({
  useMe: () => mockUseMe(),
}));

describe('OnboardingTour', () => {
  beforeEach(() => {
    localStorage.clear();
    useTutorialStore.setState({ open: false });
    mockUseMe.mockReset();
  });

  it('auto-opens once on first login for a user and persists dismissal', () => {
    mockUseMe.mockReturnValue({
      data: { id: 'user-1', email: 'a@example.com' },
    });

    const { unmount } = renderWithHotkeys(<OnboardingTour />);
    expect(
      screen.getByRole('dialog', { name: 'First, create a board' }),
    ).toBeTruthy();

    fireEvent.click(screen.getByRole('button', { name: 'Skip' }));
    expect(localStorage.getItem('tutorial.seen:user-1')).toBe('1');
    expect(useTutorialStore.getState().open).toBe(false);

    unmount();

    renderWithHotkeys(<OnboardingTour />);
    expect(screen.queryByRole('dialog')).toBeNull();
  });

  it('reopens on demand via the tutorial store or ? hotkey', () => {
    localStorage.setItem('tutorial.seen:user-2', '1');
    mockUseMe.mockReturnValue({
      data: { id: 'user-2', email: 'b@example.com' },
    });

    renderWithHotkeys(<OnboardingTour />);
    expect(screen.queryByRole('dialog')).toBeNull();

    act(() => {
      useTutorialStore.getState().openTour();
    });
    expect(
      screen.getByRole('dialog', { name: 'First, create a board' }),
    ).toBeTruthy();

    fireEvent.click(screen.getByRole('button', { name: 'Skip' }));
    expect(useTutorialStore.getState().open).toBe(false);

    act(() => {
      window.dispatchEvent(
        new KeyboardEvent('keydown', { key: '?', shiftKey: true }),
      );
    });
    expect(
      screen.getByRole('dialog', { name: 'First, create a board' }),
    ).toBeTruthy();
  });
});
