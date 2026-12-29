import { act, fireEvent, render, screen } from '@testing-library/react';
import type { ReactElement } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { HotkeyProvider } from '../../hooks/HotkeyProvider';
import SpotlightTour, { type SpotlightStep } from './SpotlightTour';

function renderWithHotkeys(ui: ReactElement) {
  return render(<HotkeyProvider>{ui}</HotkeyProvider>);
}

const STEPS: SpotlightStep[] = [
  {
    id: 'one',
    title: 'Step one',
    description: 'First description',
    anchor: { selectors: ['#target-a'], placement: 'right' },
  },
  {
    id: 'two',
    title: 'Step two',
    description: 'Second description',
    content: <p>Custom step content</p>,
  },
  {
    id: 'three',
    title: 'Step three',
    description: 'Final description',
  },
];

describe('SpotlightTour', () => {
  beforeEach(() => {
    document.body.innerHTML = '';
  });

  it('renders nothing when closed', () => {
    renderWithHotkeys(
      <SpotlightTour open={false} steps={STEPS} onClose={vi.fn()} />,
    );
    expect(screen.queryByRole('dialog')).toBeNull();
  });

  it('walks through steps via buttons and completes on Done', () => {
    const onClose = vi.fn();
    renderWithHotkeys(<SpotlightTour open steps={STEPS} onClose={onClose} />);

    expect(screen.getByRole('dialog', { name: 'Step one' })).toBeTruthy();
    expect(screen.getByText('1 / 3')).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Back' })).toBeNull();

    fireEvent.click(screen.getByRole('button', { name: 'Next' }));
    expect(screen.getByRole('dialog', { name: 'Step two' })).toBeTruthy();
    expect(screen.getByText('Custom step content')).toBeTruthy();

    fireEvent.click(screen.getByRole('button', { name: 'Back' }));
    expect(screen.getByRole('dialog', { name: 'Step one' })).toBeTruthy();

    fireEvent.click(screen.getByRole('button', { name: 'Next' }));
    fireEvent.click(screen.getByRole('button', { name: 'Next' }));
    expect(screen.getByRole('dialog', { name: 'Step three' })).toBeTruthy();

    fireEvent.click(screen.getByRole('button', { name: 'Done' }));
    expect(onClose).toHaveBeenCalledTimes(1);
  });

  it('supports ArrowRight, ArrowLeft, and Escape without hijacking Enter', () => {
    const onClose = vi.fn();
    renderWithHotkeys(<SpotlightTour open steps={STEPS} onClose={onClose} />);

    act(() => {
      window.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowRight' }));
    });
    expect(screen.getByRole('dialog', { name: 'Step two' })).toBeTruthy();

    act(() => {
      window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter' }));
    });
    expect(screen.getByRole('dialog', { name: 'Step two' })).toBeTruthy();

    act(() => {
      window.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowLeft' }));
    });
    expect(screen.getByRole('dialog', { name: 'Step one' })).toBeTruthy();

    act(() => {
      window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
    });
    expect(onClose).toHaveBeenCalledTimes(1);
  });

  it('clamps spotlight cutout strictly within the viewport for edge-pinned targets', () => {
    const target = document.createElement('aside');
    target.id = 'target-a';
    target.getBoundingClientRect = () =>
      ({
        left: 0,
        top: 0,
        right: 240,
        bottom: window.innerHeight,
        width: 240,
        height: window.innerHeight,
        x: 0,
        y: 0,
        toJSON: () => ({}),
      }) as DOMRect;
    document.body.appendChild(target);

    const { container } = renderWithHotkeys(
      <SpotlightTour open steps={STEPS} onClose={vi.fn()} />,
    );

    const cutoutRect = container.querySelector('mask rect[fill="black"]');
    expect(cutoutRect).toBeTruthy();
    const x = parseFloat(cutoutRect?.getAttribute('x') ?? '');
    const y = parseFloat(cutoutRect?.getAttribute('y') ?? '');
    const width = parseFloat(cutoutRect?.getAttribute('width') ?? '');
    const height = parseFloat(cutoutRect?.getAttribute('height') ?? '');
    expect(x).toBe(0);
    expect(y).toBe(0);
    expect(width).toBeGreaterThan(240);
    expect(x + width).toBeLessThanOrEqual(window.innerWidth);
    expect(height).toBe(window.innerHeight);
    expect(y + height).toBeLessThanOrEqual(window.innerHeight);
  });
});
