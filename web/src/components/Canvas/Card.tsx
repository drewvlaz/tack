import { motion, useSpring } from 'framer-motion';
import { forwardRef, useCallback, useMemo, useRef } from 'react';
import type { ImageRotation } from '../../api/items';
import { spring } from '../../config';
import { useCardGesture } from '../../hooks/interaction/useCardGesture';
import { useCardResize } from '../../hooks/interaction/useCardResize';
import { useRegisterDragTarget } from '../../hooks/interaction/useSelectionDrag';
import { useSyncedMotionValue } from '../../hooks/interaction/useSyncedMotionValue';
import { useCardImage } from '../../hooks/useCardImage';

type CardProps = {
  id: string;
  title: string;
  imageUrl: string;
  imageRotation?: ImageRotation;
  savedX?: number;
  savedY?: number;
  width: number;
  height: number;
  zIndex?: number;
  isSkeleton?: boolean;
  isSelected?: boolean;
  // Canvas seeds true when the card's rect intersects the visible viewport at
  // mount; lets us mount the <img> on the first frame instead of waiting for
  // an IntersectionObserver tick. Also drives `fetchpriority="high"` on those.
  initiallyVisible?: boolean;
  getZoom?: () => number;
  onTap?: (e: { shiftKey: boolean; metaKey: boolean; ctrlKey: boolean }) => void;
  // onBringToFront is gated by the caller — if it's omitted (e.g. when the
  // card is part of a multi-selection group), pointerdown won't reorder z.
  onBringToFront?: () => void;
  onDragStart?: (mods: {
    shiftKey: boolean;
    metaKey: boolean;
    ctrlKey: boolean;
  }) => void;
  onDragMove?: (canvasDx: number, canvasDy: number) => void;
  onDragEnd?: (x: number, y: number) => void;
  onResizeEnd?: (next: {
    x: number;
    y: number;
    width: number;
    height: number;
  }) => void;
  // Drag + resize toggle. When false the card is non-mutating (tap still
  // works so selection / SidePanel-open are unaffected) — for read-only
  // viewers.
  interactionsEnabled?: boolean;
};

export default function Card({
  id,
  title,
  imageUrl,
  imageRotation = 0,
  savedX,
  savedY,
  width,
  height,
  zIndex = 0,
  isSkeleton = false,
  isSelected = false,
  initiallyVisible = false,
  getZoom,
  onTap,
  onBringToFront,
  onDragStart,
  onDragMove,
  onDragEnd,
  onResizeEnd,
  interactionsEnabled = true,
}: CardProps) {
  const w = useSyncedMotionValue(width);
  const h = useSyncedMotionValue(height);
  const springW = useSpring(w, spring.card);
  const springH = useSpring(h, spring.card);

  const lastTapModifiers = useRef({
    shiftKey: false,
    metaKey: false,
    ctrlKey: false,
  });

  const { ref, x, y, springX, springY } = useCardGesture({
    savedX,
    savedY,
    getZoom,
    onTap: onTap ? () => onTap(lastTapModifiers.current) : undefined,
    onDragStart,
    onDragMove,
    onDragEnd,
    dragEnabled: interactionsEnabled,
  });

  // Publish position MVs to the group-drag coordinator. Skeleton cards opt
  // out (no real id yet). The coordinator decides whether to drive them; the
  // card itself stays selection-agnostic.
  const handles = useMemo(
    () => ({ x, y, springX, springY }),
    [x, y, springX, springY],
  );
  useRegisterDragTarget(isSkeleton ? null : id, handles);

  const { nwRef, neRef, swRef, seRef } = useCardResize({
    x,
    y,
    width: w,
    height: h,
    springX,
    springY,
    springWidth: springW,
    springHeight: springH,
    getZoom,
    onResizeEnd,
  });

  const { inViewRef, status, markLoaded } = useCardImage(
    imageUrl,
    initiallyVisible,
  );

  const setOuterRef = useCallback(
    (node: HTMLDivElement | null) => {
      ref.current = node;
      inViewRef(node);
    },
    [ref, inViewRef],
  );

  if (isSkeleton) {
    return (
      <motion.div
        ref={ref}
        style={{
          x: springX,
          y: springY,
          width: springW,
          height: springH,
          zIndex,
          touchAction: 'none',
        }}
        className="bg-surface-muted absolute overflow-hidden rounded-2xl shadow-md select-none"
        animate={{ opacity: [0.5, 1, 0.5] }}
        transition={{ duration: 1.4, repeat: Infinity, ease: 'easeInOut' }}
      />
    );
  }

  const isQuarterTurn = imageRotation === 90 || imageRotation === 270;

  return (
    <motion.div
      ref={setOuterRef}
      onPointerDown={(e) => {
        lastTapModifiers.current = {
          shiftKey: e.shiftKey,
          metaKey: e.metaKey,
          ctrlKey: e.ctrlKey,
        };
        // Caller gates this by omitting the callback when the card is in a
        // multi-selection group (so the dragged card doesn't pop out of
        // the group's z-order).
        onBringToFront?.();
      }}
      style={{
        x: springX,
        y: springY,
        width: springW,
        zIndex,
        touchAction: 'none',
      }}
      whileHover={{ scale: 1.02 }}
      whileTap={{ scale: 0.98 }}
      transition={{ type: 'spring', stiffness: 500, damping: 40 }}
      className={`group absolute rounded-2xl shadow-md select-none ${
        interactionsEnabled
          ? 'cursor-grab active:cursor-grabbing'
          : 'cursor-pointer'
      } ${isSelected ? 'ring-2 ring-fg/70 ring-offset-2 ring-offset-bg' : ''}`}
    >
      {/* Inner clip wrapper keeps rotated images bounded to rounded-2xl without
          clipping the corner ResizeHandles that protrude outside the card. */}
      <motion.div
        style={{ height: springH }}
        className="relative w-full overflow-hidden rounded-2xl"
      >
        {status !== 'loaded' && (
          <motion.div
            className="bg-surface-muted absolute inset-0"
            animate={{ opacity: [0.5, 1, 0.5] }}
            transition={{ duration: 1.4, repeat: Infinity, ease: 'easeInOut' }}
          />
        )}
        {status !== 'idle' && imageUrl && (
          <motion.img
            src={imageUrl}
            alt={title}
            width={width}
            height={height}
            style={{
              width: isQuarterTurn ? springH : springW,
              height: isQuarterTurn ? springW : springH,
              maxWidth: 'none',
              x: '-50%',
              y: '-50%',
              rotate: imageRotation,
              opacity: status === 'loaded' ? 1 : 0,
            }}
            className="absolute top-1/2 left-1/2 block object-cover transition-opacity duration-200"
            draggable={false}
            decoding="async"
            fetchPriority={initiallyVisible ? 'high' : 'auto'}
            onLoad={markLoaded}
          />
        )}
      </motion.div>
      {interactionsEnabled && (
        <>
          <ResizeHandle ref={nwRef} corner="nw" />
          <ResizeHandle ref={neRef} corner="ne" />
          <ResizeHandle ref={swRef} corner="sw" />
          <ResizeHandle ref={seRef} corner="se" />
        </>
      )}
    </motion.div>
  );
}

const cornerClass: Record<'nw' | 'ne' | 'sw' | 'se', string> = {
  nw: 'top-0 left-0 -translate-x-1/2 -translate-y-1/2 cursor-nwse-resize',
  ne: 'top-0 right-0 translate-x-1/2 -translate-y-1/2 cursor-nesw-resize',
  sw: 'bottom-0 left-0 -translate-x-1/2 translate-y-1/2 cursor-nesw-resize',
  se: 'bottom-0 right-0 translate-x-1/2 translate-y-1/2 cursor-nwse-resize',
};

const ResizeHandle = forwardRef<
  HTMLDivElement,
  { corner: 'nw' | 'ne' | 'sw' | 'se' }
>(({ corner }, ref) => (
  <div
    ref={ref}
    onPointerDown={(e) => e.stopPropagation()}
    style={{ touchAction: 'none' }}
    className={`absolute z-10 flex h-4 w-4 items-center justify-center opacity-0 transition-opacity group-hover:opacity-100 ${cornerClass[corner]}`}
  >
    <div className="bg-fg h-2 w-2 rounded-full" />
  </div>
));
ResizeHandle.displayName = 'ResizeHandle';
