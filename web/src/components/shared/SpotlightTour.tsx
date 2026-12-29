import { AnimatePresence, motion } from 'framer-motion';
import {
  useCallback,
  useId,
  useLayoutEffect,
  useRef,
  useState,
  type ReactNode,
} from 'react';
import { spring } from '../../config';
import { useHotkey } from '../../hooks/useHotkey';
import Button from './Button';

export type AnchorPlacement = 'top' | 'bottom' | 'left' | 'right';

export type SpotlightStep = {
  id: string;
  title: string;
  description: string;
  anchor?: {
    selectors: ReadonlyArray<string>;
    placement: AnchorPlacement;
  };
  maxWidth?: number;
  content?: ReactNode;
};

type Rect = { left: number; top: number; width: number; height: number };

const SPOTLIGHT_PAD = 8;
const POPOVER_GAP = 16;
const VIEWPORT_MARGIN = 16;
const DEFAULT_CARD_WIDTH = 360;
const FALLBACK_CARD_HEIGHT = 280;

function findVisibleTarget(
  selectors: ReadonlyArray<string>,
): { el: HTMLElement; rect: Rect } | null {
  for (const selector of selectors) {
    const el = document.querySelector<HTMLElement>(selector);
    if (!el) {
      continue;
    }
    const r = el.getBoundingClientRect();
    const inViewport =
      r.width > 0 &&
      r.height > 0 &&
      r.right > 0 &&
      r.bottom > 0 &&
      r.left < window.innerWidth &&
      r.top < window.innerHeight;
    if (inViewport) {
      return {
        el,
        rect: { left: r.left, top: r.top, width: r.width, height: r.height },
      };
    }
  }
  return null;
}

function clamp(v: number, min: number, max: number): number {
  return Math.max(min, Math.min(max, v));
}

function computeCutout(spot: Rect): {
  x: number;
  y: number;
  width: number;
  height: number;
} {
  const x = Math.max(0, spot.left - SPOTLIGHT_PAD);
  const y = Math.max(0, spot.top - SPOTLIGHT_PAD);
  const right = Math.min(
    window.innerWidth,
    spot.left + spot.width + SPOTLIGHT_PAD,
  );
  const bottom = Math.min(
    window.innerHeight,
    spot.top + spot.height + SPOTLIGHT_PAD,
  );
  return {
    x,
    y,
    width: Math.max(0, right - x),
    height: Math.max(0, bottom - y),
  };
}

function computeAnchoredStyle(
  spot: Rect,
  placement: AnchorPlacement,
  cardWidth: number,
  cardHeight: number,
): React.CSSProperties {
  const vw = window.innerWidth;
  const vh = window.innerHeight;
  const w = Math.min(cardWidth, vw - VIEWPORT_MARGIN * 2);

  if (placement === 'top') {
    const left = clamp(
      spot.left + spot.width / 2 - w / 2,
      VIEWPORT_MARGIN,
      vw - w - VIEWPORT_MARGIN,
    );
    const bottom = clamp(
      vh - (spot.top - SPOTLIGHT_PAD - POPOVER_GAP),
      VIEWPORT_MARGIN,
      vh - VIEWPORT_MARGIN,
    );
    return { width: w, left, bottom };
  }

  let left = spot.left + spot.width - w;
  let top = spot.top + spot.height + SPOTLIGHT_PAD + POPOVER_GAP;

  if (placement === 'right') {
    left = spot.left + spot.width + SPOTLIGHT_PAD + POPOVER_GAP;
    top = spot.top + 16;
    if (left + w + VIEWPORT_MARGIN > vw) {
      left = spot.left - SPOTLIGHT_PAD - POPOVER_GAP - w;
    }
  } else if (placement === 'left') {
    left = spot.left - SPOTLIGHT_PAD - POPOVER_GAP - w;
    top = spot.top + 16;
  }

  const maxTop = Math.max(VIEWPORT_MARGIN, vh - cardHeight - VIEWPORT_MARGIN);
  return {
    width: w,
    left: clamp(left, VIEWPORT_MARGIN, vw - w - VIEWPORT_MARGIN),
    top: clamp(top, VIEWPORT_MARGIN, maxTop),
  };
}

export default function SpotlightTour({
  open,
  steps,
  onClose,
}: {
  open: boolean;
  steps: ReadonlyArray<SpotlightStep>;
  onClose: () => void;
}) {
  const maskId = useId();
  const [index, setIndex] = useState(0);
  const [spot, setSpot] = useState<Rect | null>(null);
  const [cardHeight, setCardHeight] = useState(FALLBACK_CARD_HEIGHT);
  const [, setViewportTick] = useState(0);
  const cardRef = useRef<HTMLDivElement>(null);

  const step = steps[index] ?? steps[0];
  const isFirst = index === 0;
  const isLast = index >= steps.length - 1;

  const close = useCallback(() => {
    setIndex(0);
    onClose();
  }, [onClose]);

  const next = useCallback(() => {
    if (isLast) {
      close();
    } else {
      setIndex((i) => Math.min(i + 1, steps.length - 1));
    }
  }, [isLast, close, steps.length]);

  const prev = useCallback(() => {
    setIndex((i) => Math.max(i - 1, 0));
  }, []);

  useHotkey('Escape', close, {
    scope: 'modal',
    enabled: open,
    allowInInputs: true,
  });
  useHotkey('ArrowRight', next, {
    scope: 'modal',
    enabled: open,
    allowInInputs: true,
  });
  useHotkey('ArrowLeft', prev, {
    scope: 'modal',
    enabled: open && !isFirst,
    allowInInputs: true,
  });

  useLayoutEffect(() => {
    if (!open || !step) {
      return;
    }
    const selectors = step.anchor?.selectors;
    const measure = () => {
      if (!selectors || selectors.length === 0) {
        setSpot(null);
      } else {
        const found = findVisibleTarget(selectors);
        setSpot(found ? found.rect : null);
      }
      if (cardRef.current) {
        setCardHeight(cardRef.current.offsetHeight || FALLBACK_CARD_HEIGHT);
      }
    };
    measure();
    const rafId = requestAnimationFrame(measure);

    const found =
      selectors && selectors.length > 0 ? findVisibleTarget(selectors) : null;
    const ro =
      typeof ResizeObserver !== 'undefined' ? new ResizeObserver(measure) : null;
    if (found && ro) {
      ro.observe(found.el);
    }
    if (cardRef.current && ro) {
      ro.observe(cardRef.current);
    }

    const onResize = () => {
      measure();
      setViewportTick((t) => t + 1);
    };
    window.addEventListener('resize', onResize);
    return () => {
      cancelAnimationFrame(rafId);
      ro?.disconnect();
      window.removeEventListener('resize', onResize);
    };
  }, [open, step]);

  if (!step) {
    return null;
  }

  const cutout = spot ? computeCutout(spot) : null;
  const cardWidth = step.maxWidth ?? DEFAULT_CARD_WIDTH;
  const isCentered = !spot || !step.anchor;
  const anchoredStyle =
    open && spot && step.anchor
      ? computeAnchoredStyle(spot, step.anchor.placement, cardWidth, cardHeight)
      : undefined;

  return (
    <AnimatePresence>
      {open && (
        <motion.div
          className="pointer-events-auto fixed inset-0 z-50"
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.16 }}
        >
          <svg
            className="fixed inset-0 h-full w-full"
            onClick={close}
            aria-hidden
          >
            <defs>
              <mask id={maskId}>
                <rect width="100%" height="100%" fill="white" />
                {cutout && (
                  <motion.rect
                    initial={false}
                    animate={{
                      attrX: cutout.x,
                      attrY: cutout.y,
                      width: cutout.width,
                      height: cutout.height,
                    }}
                    transition={{ type: 'spring', ...spring.panel }}
                    rx={12}
                    ry={12}
                    fill="black"
                  />
                )}
              </mask>
            </defs>
            <rect
              width="100%"
              height="100%"
              fill="rgba(0, 0, 0, 0.58)"
              mask={`url(#${maskId})`}
            />
          </svg>

          {cutout && (
            <motion.div
              aria-hidden
              className="ring-surface-raised/80 pointer-events-none fixed rounded-xl ring-2"
              initial={false}
              animate={{
                left: cutout.x,
                top: cutout.y,
                width: cutout.width,
                height: cutout.height,
              }}
              transition={{ type: 'spring', ...spring.panel }}
            />
          )}

          {isCentered ? (
            <div className="pointer-events-none fixed inset-0 flex items-center justify-center p-4">
              <TourCard
                cardRef={cardRef}
                step={step}
                index={index}
                total={steps.length}
                isFirst={isFirst}
                isLast={isLast}
                centered
                style={{ maxWidth: cardWidth }}
                onClose={close}
                onPrev={prev}
                onNext={next}
              />
            </div>
          ) : (
            <TourCard
              cardRef={cardRef}
              step={step}
              index={index}
              total={steps.length}
              isFirst={isFirst}
              isLast={isLast}
              centered={false}
              style={anchoredStyle}
              onClose={close}
              onPrev={prev}
              onNext={next}
            />
          )}
        </motion.div>
      )}
    </AnimatePresence>
  );
}

function TourCard({
  cardRef,
  step,
  index,
  total,
  isFirst,
  isLast,
  centered,
  style,
  onClose,
  onPrev,
  onNext,
}: {
  cardRef: React.RefObject<HTMLDivElement | null>;
  step: SpotlightStep;
  index: number;
  total: number;
  isFirst: boolean;
  isLast: boolean;
  centered: boolean;
  style?: React.CSSProperties;
  onClose: () => void;
  onPrev: () => void;
  onNext: () => void;
}) {
  return (
    <motion.div
      ref={cardRef}
      key={step.id}
      role="dialog"
      aria-modal="true"
      aria-label={step.title}
      style={style}
      onClick={(e) => e.stopPropagation()}
      initial={{ opacity: 0, scale: 0.96, y: 6 }}
      animate={{ opacity: 1, scale: 1, y: 0 }}
      exit={{ opacity: 0, scale: 0.96, y: 6 }}
      transition={{ type: 'spring', ...spring.panel }}
      className={`bg-surface-raised ring-border/70 pointer-events-auto max-h-[calc(100vh-2rem)] overflow-y-auto rounded-xl p-5 shadow-2xl ring-1 ${
        centered ? 'w-full' : 'fixed'
      }`}
    >
      <div className="flex items-center justify-between gap-2">
        <p className="text-fg-subtle text-[11px] font-medium tracking-[0.14em] uppercase tabular-nums">
          {index + 1} / {total}
        </p>
        <button
          type="button"
          onClick={onClose}
          className="text-fg-subtle hover:text-fg focus-visible:ring-focus rounded text-xs outline-none focus-visible:ring-2"
        >
          Skip
        </button>
      </div>

      <h3 className="text-fg mt-2 text-sm font-medium">{step.title}</h3>
      <p className="text-fg-muted mt-1.5 text-xs leading-relaxed">
        {step.description}
      </p>

      {step.content}

      <div className="mt-5 flex items-center justify-between gap-2">
        <div className="flex items-center gap-1" aria-hidden>
          {Array.from({ length: total }, (_, i) => (
            <span
              key={i}
              className={`h-1.5 rounded-full transition-all ${
                i === index ? 'bg-fg w-4' : 'bg-border w-1.5'
              }`}
            />
          ))}
        </div>
        <div className="flex items-center gap-2">
          {!isFirst && (
            <Button variant="ghost" size="sm" onClick={onPrev}>
              Back
            </Button>
          )}
          <Button size="sm" onClick={onNext}>
            {isLast ? 'Done' : 'Next'}
          </Button>
        </div>
      </div>
    </motion.div>
  );
}
