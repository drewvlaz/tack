import { animate, type MotionValue } from 'framer-motion';
import { useLayoutEffect } from 'react';
import { spring } from '../../config';
import { panelAvoidanceOffset } from '../../lib/canvasMath';
import type { CanvasItem } from '../../lib/trpc';

const PANEL_EDGE_MARGIN = 24;
const MIN_DELTA = 0.5;

type Params = {
  primaryId: string | null;
  rightWidth: number;
  leftInset: number;
  items: CanvasItem[];
  panX: MotionValue<number>;
  zoom: MotionValue<number>;
};

// Closing the panel must never move the board, so the shift is not undone on
// deselect. Text items keep primaryId but don't open the panel.
export function usePanForPanel({
  primaryId,
  rightWidth,
  leftInset,
  items,
  panX,
  zoom,
}: Params): void {
  const selected = findPanelItem(items, primaryId);
  const selectedX = selected?.x;
  const selectedWidth = selected?.width;
  const selectedId = selected?.id ?? null;

  useLayoutEffect(() => {
    if (
      selectedId === null ||
      selectedX === undefined ||
      selectedWidth === undefined
    ) {
      return;
    }

    const offset = panelAvoidanceOffset({
      itemX: selectedX,
      itemWidth: selectedWidth,
      zoom: zoom.get(),
      panX: panX.get(),
      viewportWidth: window.innerWidth,
      panelWidth: rightWidth,
      leftInset,
      margin: PANEL_EDGE_MARGIN,
    });
    if (Math.abs(offset) < MIN_DELTA) {
      return;
    }

    const controls = animate(panX, panX.get() + offset, spring.panelPan);
    return () => controls.stop();
  }, [selectedId, selectedX, selectedWidth, rightWidth, leftInset, panX, zoom]);
}

function findPanelItem(
  items: CanvasItem[],
  primaryId: string | null,
): Extract<CanvasItem, { state: 'real'; kind: 'product' }> | null {
  if (primaryId === null) {
    return null;
  }
  for (const item of items) {
    if (item.state === 'real' && item.kind === 'product' && item.id === primaryId) {
      return item;
    }
  }
  return null;
}
