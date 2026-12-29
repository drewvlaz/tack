import { motion } from 'framer-motion';
import { useCallback, useEffect, useMemo, useState } from 'react';
import { canvas, zoom as zoomConfig } from '../../config';
import { useAddTextFlow } from '../../hooks/interaction/useAddTextFlow';
import { useAddUrlFlow } from '../../hooks/interaction/useAddUrlFlow';
import { useCanvasGesture } from '../../hooks/interaction/useCanvasGesture';
import { useDotGridSync } from '../../hooks/interaction/useDotGridSync';
import {
  useMarquee,
  type Selectable,
} from '../../hooks/interaction/useMarquee';
import { usePanForPanel } from '../../hooks/interaction/usePanForPanel';
import { SelectionDragProvider } from '../../hooks/interaction/useSelectionDrag';
import { useBoardItems } from '../../hooks/server/useBoardItems';
import { useBoardPolling } from '../../hooks/server/useBoardPolling';
import { useBoardRole, useBoards } from '../../hooks/server/useBoards';
import { isPendingBoard, useCreateBoard } from '../../hooks/server/useCreateBoard';
import { getVisibleCanvasRect, rectsIntersect } from '../../lib/canvasMath';
import { can, P } from '../../lib/permissions';
import { useBoardsStore } from '../../store/boards';
import { useCanvasActionsStore } from '../../store/canvasActions';
import { useRailsStore } from '../../store/rails';
import { useSelectionStore } from '../../store/selection';
import Button from '../shared/Button';
import Kbd from '../shared/Kbd';
import TextField from '../shared/TextField';
import AddUrlModal from './AddUrlModal';
import CanvasCard from './CanvasCard';
import MarqueeOverlay from './MarqueeOverlay';
import ZoomBar from './ZoomBar';

const LAZY_LOAD_MARGIN_PX = 300;

export default function Canvas() {
  return (
    <SelectionDragProvider>
      <CanvasInner />
    </SelectionDragProvider>
  );
}

function CanvasInner() {
  const activeBoardId = useBoardsStore((s) => s.activeBoardId);
  const { boards, isLoading: boardsLoading } = useBoards();
  const { items, isLoading } = useBoardItems(activeBoardId);
  useBoardPolling(activeBoardId);
  const rightWidth = useRailsStore((s) => s.rightWidth);
  const leftCollapsed = useRailsStore((s) => s.leftCollapsed);
  const leftWidth = useRailsStore((s) => s.leftWidth);
  const primaryId = useSelectionStore((s) => s.primaryId);

  const { canvasRef, zoomMV, panX, panY, zoomTo, isPanModifierHeld } =
    useCanvasGesture(activeBoardId);

  // Clear selection when the active board changes — selections don't cross
  // board boundaries.
  useEffect(() => {
    useSelectionStore.getState().clear();
  }, [activeBoardId]);

  const getSelectables = useCallback((): Selectable[] => {
    const result: Selectable[] = [];
    for (const item of items) {
      if (item.state !== 'real') {
        continue;
      }
      result.push({
        id: item.id,
        rect: { x: item.x, y: item.y, width: item.width, height: item.height },
      });
    }
    return result;
  }, [items]);

  const { rect: marqueeRect } = useMarquee({
    canvasRef,
    panX,
    panY,
    zoomMV,
    getSelectables,
    isPanModifierHeld,
  });

  usePanForPanel({
    primaryId,
    rightWidth,
    leftInset: leftCollapsed ? 0 : leftWidth,
    items,
    panX,
    zoom: zoomMV,
  });

  const bgStyle = useDotGridSync(zoomMV, panX, panY);

  const canEdit = can(useBoardRole(activeBoardId), P.BoardEdit);
  const { handleAddUrl, addOpen, setAddOpen, isPending } = useAddUrlFlow(
    activeBoardId,
    panX,
    panY,
    zoomMV,
    canEdit,
  );
  const { spawnAtCenter: spawnText } = useAddTextFlow(
    activeBoardId,
    panX,
    panY,
    zoomMV,
    canEdit,
  );

  // Expose the imperative center-spawn and Add URL modal triggers to
  // screen-space chrome (AppUI's TopBar) — it lives outside the canvas tree.
  useEffect(() => {
    const store = useCanvasActionsStore.getState();
    store.setSpawnText(canEdit && activeBoardId ? spawnText : null);
    store.setOpenAddUrl(
      canEdit && activeBoardId ? () => setAddOpen(true) : null,
    );
    return () => {
      const s = useCanvasActionsStore.getState();
      s.setSpawnText(null);
      s.setOpenAddUrl(null);
    };
  }, [spawnText, setAddOpen, canEdit, activeBoardId]);

  // Computed once per board (and re-evaluated when items.length changes) so
  // the per-item initiallyVisible flag picks up newly-mounted items. The
  // motion-value snapshot intentionally trails — pan/zoom don't trigger
  // re-renders.
  const visibleRect = useMemo(
    () =>
      getVisibleCanvasRect(
        panX.get(),
        panY.get(),
        zoomMV.get(),
        window.innerWidth,
        window.innerHeight,
        LAZY_LOAD_MARGIN_PX,
      ),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [activeBoardId, items.length],
  );

  return (
    <div
      ref={canvasRef}
      className="absolute inset-0 z-0 cursor-default overflow-hidden select-none"
      onDragStart={(e) => e.preventDefault()}
      style={{
        background: canvas.background,
        backgroundImage: `radial-gradient(circle, ${canvas.dotColor} ${canvas.dotSize}px, transparent ${canvas.dotSize}px)`,
        ...bgStyle,
      }}
    >
      <motion.div
        style={{ x: panX, y: panY, scale: zoomMV, transformOrigin: '0 0' }}
      >
        {activeBoardId &&
          !isLoading &&
          items.map((item) => {
            const key = item.state === 'real' ? item.id : item.tempId;
            const initiallyVisible =
              item.state === 'real'
                ? rectsIntersect(visibleRect, {
                    x: item.x,
                    y: item.y,
                    width: item.width,
                    height: item.height,
                  })
                : false;
            return (
              <CanvasCard
                key={key}
                item={item}
                activeBoardId={activeBoardId}
                initiallyVisible={initiallyVisible}
                zoomMV={zoomMV}
              />
            );
          })}
      </motion.div>

      <MarqueeOverlay rect={marqueeRect} />

      {!activeBoardId && !boardsLoading && (
        <div
          style={{ paddingLeft: leftCollapsed ? 0 : leftWidth }}
          className="pointer-events-none absolute inset-0 flex items-center justify-center px-6"
        >
          {boards.some((b) => !isPendingBoard(b.id)) ? (
            <p className="text-fg-subtle text-sm">
              Select a board from the sidebar
            </p>
          ) : (
            <CreateFirstBoardCard />
          )}
        </div>
      )}

      {activeBoardId && !isLoading && items.length === 0 && canEdit && (
        <div
          style={{ paddingLeft: leftCollapsed ? 0 : leftWidth }}
          className="pointer-events-none absolute inset-0 flex items-center justify-center px-6"
        >
          <p className="text-fg-subtle text-center text-xs leading-relaxed">
            Press <Kbd>A</Kbd> or paste a product link to add your first item ·
            Press <Kbd>T</Kbd> for a note
          </p>
        </div>
      )}

      <ZoomBar
        zoomMV={zoomMV}
        onZoomIn={() => zoomTo(zoomMV.get() + zoomConfig.step)}
        onZoomOut={() => zoomTo(zoomMV.get() - zoomConfig.step)}
        onReset={() => zoomTo(zoomConfig.initial)}
      />

      {canEdit && (
        <AddUrlModal
          open={addOpen}
          isPending={isPending}
          onClose={() => setAddOpen(false)}
          onSubmit={handleAddUrl}
        />
      )}
    </div>
  );
}

function CreateFirstBoardCard() {
  const [name, setName] = useState('');
  const createBoard = useCreateBoard();

  function submit(e: React.FormEvent) {
    e.preventDefault();
    const trimmed = name.trim();
    if (!trimmed || createBoard.isPending) {
      return;
    }
    createBoard.mutate(trimmed);
  }

  return (
    <form
      onSubmit={submit}
      onPointerDown={(e) => e.stopPropagation()}
      className="bg-surface-raised ring-border/70 pointer-events-auto w-full max-w-xs rounded-xl p-5 shadow-lg ring-1"
    >
      <h2 className="text-fg text-sm font-medium">Create your first board</h2>
      <p className="text-fg-muted mt-1 text-xs leading-relaxed">
        Boards hold your canvas items — start with an outfit, trip, or wishlist.
      </p>
      <div className="mt-4 space-y-3">
        <TextField
          label="Board name"
          name="first-board-name"
          placeholder="e.g. Fall wardrobe"
          value={name}
          onChange={(e) => setName(e.target.value)}
          required
        />
        <Button
          type="submit"
          block
          loading={createBoard.isPending}
          disabled={!name.trim()}
        >
          {createBoard.isPending ? 'Creating…' : 'Create board'}
        </Button>
      </div>
    </form>
  );
}
