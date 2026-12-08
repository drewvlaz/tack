import { ChevronLeft, ChevronRight, RotateCw } from 'lucide-react';
import { useState } from 'react';
import type { ImageRotation } from '../../api/items';
import { useBoardRole } from '../../hooks/server/useBoards';
import { useSetImageRotation } from '../../hooks/server/useSetImageRotation';
import { useSetPrimaryImage } from '../../hooks/server/useSetPrimaryImage';
import { useHotkey } from '../../hooks/useHotkey';
import { can, P } from '../../lib/permissions';
import Pulse from '../shared/Pulse';
import ImageLightbox from './ImageLightbox';

type HeroImage = { id: string; url: string; rotation: ImageRotation };

type HeroProps = {
  images: HeroImage[];
  alt: string;
  // Placement id (board_items.id post-fold). The image strip + setPrimary
  // belong to this placement.
  id: string;
  boardId: string;
};

export default function Hero({ images, alt, id, boardId }: HeroProps) {
  const [heroIdx, setHeroIdx] = useState(0);
  const [heroAspect, setHeroAspect] = useState(1);
  const [heroLoaded, setHeroLoaded] = useState(false);
  const [trackedHeroUrl, setTrackedHeroUrl] = useState<string | null>(null);
  const [lightboxOpen, setLightboxOpen] = useState(false);
  const setPrimary = useSetPrimaryImage();
  const setRotation = useSetImageRotation();
  const canEdit = can(useBoardRole(boardId), P.BoardEdit);

  const hero = images[heroIdx] ?? images[0] ?? null;
  const heroUrl = hero?.url ?? null;
  const rotation: ImageRotation = hero?.rotation ?? 0;
  const isQuarterTurn = rotation === 90 || rotation === 270;
  const visualAspect = isQuarterTurn ? 1 / heroAspect : heroAspect;

  if (heroUrl !== trackedHeroUrl) {
    setTrackedHeroUrl(heroUrl);
    setHeroLoaded(false);
  }

  function handleHeroLoad(e: React.SyntheticEvent<HTMLImageElement>) {
    const { naturalWidth, naturalHeight } = e.currentTarget;
    if (naturalWidth > 0 && naturalHeight > 0) {
      setHeroAspect(naturalWidth / naturalHeight);
    }
    setHeroLoaded(true);
  }

  const canCycle = images.length > 1;
  const cycle = (dir: 1 | -1) =>
    setHeroIdx((i) => (i + dir + images.length) % images.length);

  // setPrimary re-sorts so the chosen image lands at index 0 — keep heroIdx
  // pointing at it so the rail keeps showing the picture the user just promoted.
  function promoteActive() {
    const img = images[heroIdx];
    if (!img) {
      return;
    }
    setPrimary.mutate({ id, imageId: img.id, boardId });
    setHeroIdx(0);
  }

  function rotateActive() {
    if (!hero) {
      return;
    }
    const next = ((hero.rotation + 90) % 360) as ImageRotation;
    setRotation.mutate({ id, imageId: hero.id, rotation: next, boardId });
  }

  // Arrow keys cycle the hero. Modal scope while the lightbox is open so we
  // beat the panel-level Escape/Delete handlers; panel scope otherwise.
  useHotkey(
    ['ArrowLeft', 'ArrowRight'],
    (e) => cycle(e.key === 'ArrowLeft' ? -1 : 1),
    {
      scope: lightboxOpen ? 'modal' : 'panel',
      enabled: canCycle,
    },
  );

  const activeIsCover = heroIdx === 0;
  const showControls = images.length > 0 && (canCycle || canEdit);

  return (
    <>
      <div
        className="bg-surface-muted group/hero relative overflow-hidden"
        style={{ aspectRatio: visualAspect }}
      >
        {heroUrl ? (
          <img
            src={heroUrl}
            alt={alt}
            className={
              isQuarterTurn
                ? `absolute top-1/2 left-1/2 block cursor-zoom-in object-cover transition-opacity duration-200 ${heroLoaded ? 'opacity-100' : 'opacity-0'}`
                : `w-full cursor-zoom-in object-cover transition-opacity duration-200 ${heroLoaded ? 'opacity-100' : 'opacity-0'}`
            }
            style={
              isQuarterTurn
                ? {
                    width: `${100 / visualAspect}%`,
                    height: `${100 * visualAspect}%`,
                    maxWidth: 'none',
                    transform: `translate(-50%, -50%) rotate(${rotation}deg)`,
                  }
                : {
                    aspectRatio: visualAspect,
                    transform: rotation ? `rotate(${rotation}deg)` : undefined,
                  }
            }
            onLoad={handleHeroLoad}
            onClick={() => setLightboxOpen(true)}
          />
        ) : null}
        {!heroLoaded && <Pulse className="absolute inset-0" />}
        {canCycle && (
          <>
            <CycleButton side="left" onClick={() => cycle(-1)} />
            <CycleButton side="right" onClick={() => cycle(1)} />
          </>
        )}
      </div>

      {showControls && (
        <div className="px-7 pt-4 pb-1">
          <CaptionRow
            index={heroIdx + 1}
            total={images.length}
            activeIsCover={activeIsCover}
            onPromote={canEdit && canCycle ? promoteActive : undefined}
            onRotate={canEdit ? rotateActive : undefined}
          />
          {canCycle && (
            <div className="mt-3 flex gap-1.5 overflow-x-auto pb-1.5">
              {images.map((img, i) => (
                <ThumbButton
                  key={img.id}
                  url={img.url}
                  rotation={img.rotation}
                  active={i === heroIdx}
                  label={`Show frame ${i + 1}`}
                  onSelect={() => setHeroIdx(i)}
                />
              ))}
            </div>
          )}
        </div>
      )}

      <ImageLightbox
        open={lightboxOpen}
        src={heroUrl}
        alt={alt}
        rotation={rotation}
        naturalAspect={heroAspect}
        onClose={() => setLightboxOpen(false)}
        index={heroIdx}
        total={images.length}
        onCycle={canCycle ? cycle : undefined}
      />
    </>
  );
}

type CaptionRowProps = {
  index: number;
  total: number;
  activeIsCover: boolean;
  // Undefined when the viewer lacks edit permission — the "Set as cover"
  // button is hidden in that case (the index counter alone remains).
  onPromote?: () => void;
  onRotate?: () => void;
};

function CaptionRow({
  index,
  total,
  activeIsCover,
  onPromote,
  onRotate,
}: CaptionRowProps) {
  const pad = (n: number) => n.toString().padStart(2, '0');
  const multi = total > 1;
  return (
    <div className="text-fg-subtle flex items-center justify-between gap-2 text-[10px] font-medium tracking-[0.16em] uppercase">
      {multi ? (
        <span className="tabular-nums">
          Frame {pad(index)} <span aria-hidden>/</span> {pad(total)}
        </span>
      ) : (
        <span className="text-fg-muted">Cover</span>
      )}
      <div className="flex items-center gap-3">
        {onRotate && (
          <button
            type="button"
            onClick={onRotate}
            aria-label="Rotate image 90 degrees clockwise"
            title="Rotate 90°"
            className="text-fg-muted hover:text-fg focus-visible:ring-focus inline-flex min-h-6 items-center gap-1 rounded-sm px-1 tracking-[0.16em] uppercase transition-colors outline-none focus-visible:ring-2"
          >
            <RotateCw size={11} strokeWidth={1.75} aria-hidden />
            <span>Rotate</span>
          </button>
        )}
        {multi &&
          (activeIsCover ? (
            <span className="text-fg-muted">Cover</span>
          ) : onPromote ? (
            <button
              type="button"
              onClick={onPromote}
              className="text-fg-muted hover:text-fg focus-visible:ring-focus min-h-6 rounded-sm px-1 tracking-[0.16em] uppercase transition-colors outline-none focus-visible:ring-2"
            >
              Set as cover
            </button>
          ) : null)}
      </div>
    </div>
  );
}

type ThumbButtonProps = {
  url: string;
  rotation: ImageRotation;
  active: boolean;
  label: string;
  onSelect: () => void;
};

function ThumbButton({
  url,
  rotation,
  active,
  label,
  onSelect,
}: ThumbButtonProps) {
  return (
    <div className="relative shrink-0">
      <button
        type="button"
        onClick={onSelect}
        aria-label={label}
        aria-pressed={active}
        className={`ring-border/60 focus-visible:ring-focus block h-14 w-14 overflow-hidden rounded-md ring-1 transition-opacity outline-none focus-visible:ring-2 ${active ? 'opacity-100' : 'opacity-60 hover:opacity-100'}`}
      >
        <Thumbnail url={url} rotation={rotation} />
      </button>
      <span
        aria-hidden
        className={`bg-focus pointer-events-none absolute -bottom-1 left-1/2 h-0.5 w-5 -translate-x-1/2 rounded-full transition-opacity ${active ? 'opacity-100' : 'opacity-0'}`}
      />
    </div>
  );
}

function CycleButton({
  side,
  onClick,
}: {
  side: 'left' | 'right';
  onClick: () => void;
}) {
  const Icon = side === 'left' ? ChevronLeft : ChevronRight;
  return (
    <button
      type="button"
      onClick={(e) => {
        e.stopPropagation();
        onClick();
      }}
      aria-label={side === 'left' ? 'Previous image' : 'Next image'}
      className={`focus-visible:ring-focus absolute top-1/2 flex h-8 w-8 -translate-y-1/2 items-center justify-center rounded-full bg-black/55 text-white opacity-0 transition-all outline-none group-hover/hero:opacity-100 hover:bg-black/70 focus-visible:opacity-100 focus-visible:ring-2 ${side === 'left' ? 'left-3' : 'right-3'}`}
    >
      <Icon size={16} strokeWidth={1.75} aria-hidden />
    </button>
  );
}

function Thumbnail({
  url,
  rotation,
}: {
  url: string;
  rotation: ImageRotation;
}) {
  const [loaded, setLoaded] = useState(false);
  const [trackedUrl, setTrackedUrl] = useState(url);
  if (url !== trackedUrl) {
    setTrackedUrl(url);
    setLoaded(false);
  }

  return (
    <div className="relative h-full w-full">
      {!loaded && <Pulse className="absolute inset-0" />}
      <img
        src={url}
        alt=""
        className={`h-full w-full object-cover transition-opacity duration-200 ${loaded ? 'opacity-100' : 'opacity-0'}`}
        style={rotation ? { transform: `rotate(${rotation}deg)` } : undefined}
        draggable={false}
        loading="lazy"
        decoding="async"
        onLoad={() => setLoaded(true)}
      />
    </div>
  );
}
