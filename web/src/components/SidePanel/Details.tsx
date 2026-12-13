import { format, formatDistanceToNow } from 'date-fns';
import { AnimatePresence, motion } from 'framer-motion';
import {
  ArrowUpRight,
  ChevronDown,
  Pencil,
  RotateCcw,
} from 'lucide-react';
import {
  useId,
  useRef,
  useState,
  type FormEvent,
  type KeyboardEvent,
} from 'react';
import type { OverridableField, ProductItemPatch } from '../../api/items';
import { usePatchProductItem } from '../../hooks/server/usePatchProductItem';
import type { BoardItem } from '../../lib/trpc';
import Button from '../shared/Button';

type ProductBoardItem = Extract<BoardItem, { kind: 'product' }>;

const COMMON_CURRENCIES = [
  'USD',
  'EUR',
  'GBP',
  'CAD',
  'AUD',
  'JPY',
  'CHF',
  'SEK',
  'KRW',
  'CNY',
];

function hostname(url: string): string | null {
  try {
    return new URL(url).hostname.replace(/^www\./, '');
  } catch {
    return null;
  }
}

function formatPrice(amount: number, currency: string): string {
  // Intl handles symbol + locale formatting (so EUR becomes €, GBP becomes £,
  // JPY drops decimals, etc). Pinning to en-US for consistent grouping while
  // still surfacing the right symbol.
  try {
    return new Intl.NumberFormat('en-US', {
      style: 'currency',
      currency,
    }).format(amount);
  } catch {
    // Unknown currency code → fall back to a plain decimal + ISO suffix.
    return `${amount.toFixed(2)} ${currency}`;
  }
}

function parsePriceDraft(
  raw: string,
): { ok: true; value: number | null } | { ok: false; error: string } {
  const cleaned = raw.trim().replace(/,/g, '');
  if (!cleaned) {
    return { ok: true, value: null };
  }
  if (!/^\d*(?:\.\d+)?$/.test(cleaned) || cleaned === '.') {
    return { ok: false, error: 'Enter a valid non-negative price' };
  }
  const value = Number(cleaned);
  if (!Number.isFinite(value) || value < 0) {
    return { ok: false, error: 'Enter a valid non-negative price' };
  }
  return { ok: true, value };
}

type DetailsProps = {
  item: ProductBoardItem;
  boardId: string;
  canEdit: boolean;
};

// If the item was reparsed at least a minute after being added, surface that
// instead — otherwise the added/refreshed timestamps are effectively the same.
const REFRESH_THRESHOLD_SEC = 60;

export default function Details({ item, boardId, canEdit }: DetailsProps) {
  const sourceHost = hostname(item.sourceUrl);
  const wasRefreshed = item.updatedAt - item.addedAt > REFRESH_THRESHOLD_SEC;
  const stampLabel = wasRefreshed ? 'Refreshed' : 'Added';
  const stamp = new Date((wasRefreshed ? item.updatedAt : item.addedAt) * 1000);
  const hasDetails = item.details.length > 0;
  const hasOverrides = item.overriddenFields.length > 0;
  const [expanded, setExpanded] = useState(false);
  const [editing, setEditing] = useState(false);

  return (
    <div className="px-7 py-6">
      {editing && canEdit ? (
        <DetailsEditor
          item={item}
          boardId={boardId}
          onDone={() => setEditing(false)}
        />
      ) : (
        <>
          {(item.brand || canEdit || hasOverrides) && (
            <div className="flex items-center justify-between gap-2">
              {item.brand ? (
                <p className="text-fg-subtle text-[10px] font-medium tracking-[0.14em] uppercase">
                  {item.brand}
                </p>
              ) : (
                <span />
              )}
              {(canEdit || hasOverrides) && (
                <div className="flex shrink-0 items-center gap-2.5">
                  {hasOverrides && (
                    <span
                      className="text-fg-subtle text-[10px] font-medium tracking-[0.14em] uppercase"
                      title="Manual overrides are preserved when refreshing from source"
                    >
                      Edited
                    </span>
                  )}
                  {canEdit && (
                    <button
                      type="button"
                      onClick={() => setEditing(true)}
                      className="text-fg-muted hover:text-fg focus-visible:ring-focus inline-flex min-h-6 items-center gap-1 rounded-sm px-1 text-[10px] font-medium tracking-[0.16em] uppercase transition-colors outline-none focus-visible:ring-2"
                    >
                      <Pencil size={11} strokeWidth={1.75} aria-hidden />
                      <span>Edit</span>
                    </button>
                  )}
                </div>
              )}
            </div>
          )}

          {item.title && (
            <h2 className="text-fg mt-1.5 text-xl leading-snug font-medium">
              {item.title}
            </h2>
          )}
          {item.price !== null && (
            <p className="text-fg mt-3 text-base tabular-nums">
              {formatPrice(item.price, item.currency)}
            </p>
          )}

          {item.description && (
            <>
              <div className="bg-border my-6 h-px" />
              <p className="text-fg-muted text-[13.5px] leading-relaxed whitespace-pre-line">
                {item.description}
              </p>
            </>
          )}
        </>
      )}

      {hasDetails && (
        <>
          <div className="bg-border my-6 h-px" />
          <button
            type="button"
            onClick={() => setExpanded((v) => !v)}
            aria-expanded={expanded}
            className="text-fg-muted hover:text-fg focus-visible:ring-focus flex w-full items-center justify-between rounded-sm text-[11px] font-medium tracking-[0.14em] uppercase transition-colors outline-none focus-visible:ring-2"
          >
            <span>Details</span>
            <motion.span
              className="inline-flex"
              animate={{ rotate: expanded ? 180 : 0 }}
              transition={{ type: 'spring', stiffness: 320, damping: 28 }}
            >
              <ChevronDown size={11} strokeWidth={1.75} aria-hidden />
            </motion.span>
          </button>
          <AnimatePresence initial={false}>
            {expanded && (
              <motion.dl
                initial={{ height: 0, opacity: 0 }}
                animate={{ height: 'auto', opacity: 1 }}
                exit={{ height: 0, opacity: 0 }}
                transition={{ type: 'spring', stiffness: 280, damping: 32 }}
                className="grid grid-cols-[auto_1fr] gap-x-4 gap-y-2 overflow-hidden pt-4 text-[13px]"
              >
                {item.details.map((d, i) => (
                  <div key={`${d.label}-${i}`} className="contents">
                    <dt className="text-fg-subtle whitespace-nowrap">
                      {d.label}
                    </dt>
                    <dd className="text-fg-muted leading-relaxed">{d.value}</dd>
                  </div>
                ))}
              </motion.dl>
            )}
          </AnimatePresence>
        </>
      )}

      <div className="text-fg-subtle mt-6 flex flex-wrap items-center gap-x-3 gap-y-1 text-xs">
        <span title={format(stamp, 'PPpp')}>
          {stampLabel} {formatDistanceToNow(stamp, { addSuffix: true })}
        </span>
        {sourceHost && (
          <>
            <span aria-hidden="true">·</span>
            <a
              href={item.sourceUrl}
              target="_blank"
              rel="noopener noreferrer"
              className="text-fg-muted hover:text-fg focus-visible:ring-focus inline-flex items-center gap-1.5 rounded-sm transition-colors outline-none focus-visible:ring-2"
            >
              <span>View on {sourceHost}</span>
              <ArrowUpRight size={11} strokeWidth={1.75} aria-hidden />
            </a>
          </>
        )}
      </div>
    </div>
  );
}

const INPUT_CLASS =
  'w-full bg-surface-raised text-fg ring-1 ring-border/60 rounded-md px-2.5 py-1.5 text-sm outline-none transition-shadow focus-visible:ring-2 focus-visible:ring-focus placeholder:text-fg-subtle disabled:opacity-50 aria-[invalid=true]:ring-danger aria-[invalid=true]:ring-2';

type DetailsEditorProps = {
  item: ProductBoardItem;
  boardId: string;
  onDone: () => void;
};

function DetailsEditor({ item, boardId, onDone }: DetailsEditorProps) {
  const patchProduct = usePatchProductItem();
  const baseId = useId();
  const [brand, setBrand] = useState(item.brand ?? '');
  const [title, setTitle] = useState(item.title ?? '');
  const [price, setPrice] = useState(
    item.price !== null ? String(item.price) : '',
  );
  const [currency, setCurrency] = useState(item.currency);
  const [description, setDescription] = useState(item.description ?? '');
  const [priceError, setPriceError] = useState<string | null>(null);
  const [currencyError, setCurrencyError] = useState<string | null>(null);
  const [submitError, setSubmitError] = useState<string | null>(null);

  // Baseline snapshot captured when the editor opens (and updated per-field
  // on reset). Diffing against this instead of the live `item` prop ensures a
  // background refresh while editing won't turn untouched inputs into sticky
  // manual overrides.
  const baselineRef = useRef({
    brand: item.brand?.trim() || null,
    title: item.title?.trim() || null,
    description: item.description?.trim() || null,
    price: item.price,
    currency: item.currency.trim().toUpperCase(),
  });

  const overridden = new Set<OverridableField>(item.overriddenFields);

  function resetFields(fields: OverridableField[]) {
    setSubmitError(null);
    patchProduct.mutate(
      { id: item.id, boardId, patch: { reset: fields } },
      {
        onSuccess: (updated) => {
          if (updated.kind !== 'product') {
            return;
          }
          for (const field of fields) {
            if (field === 'brand') {
              setBrand(updated.brand ?? '');
              baselineRef.current.brand = updated.brand?.trim() || null;
            } else if (field === 'title') {
              setTitle(updated.title ?? '');
              baselineRef.current.title = updated.title?.trim() || null;
            } else if (field === 'price') {
              setPrice(updated.price !== null ? String(updated.price) : '');
              baselineRef.current.price = updated.price;
              setPriceError(null);
            } else if (field === 'currency') {
              setCurrency(updated.currency);
              baselineRef.current.currency = updated.currency
                .trim()
                .toUpperCase();
              setCurrencyError(null);
            } else if (field === 'description') {
              setDescription(updated.description ?? '');
              baselineRef.current.description =
                updated.description?.trim() || null;
            }
          }
        },
        onError: () => {
          setSubmitError('Could not reset override. Please try again.');
        },
      },
    );
  }

  function handleSubmit(e: FormEvent) {
    e.preventDefault();
    setSubmitError(null);

    const parsedPrice = parsePriceDraft(price);
    const nextCurrency = currency.trim().toUpperCase();
    const validCurrency = /^[A-Z]{3}$/.test(nextCurrency);

    setPriceError(parsedPrice.ok ? null : parsedPrice.error);
    setCurrencyError(validCurrency ? null : '3-letter code (e.g. USD)');

    if (!parsedPrice.ok || !validCurrency) {
      return;
    }

    const patch: ProductItemPatch = {};
    const nextBrand = brand.trim() || null;
    const nextTitle = title.trim() || null;
    const nextDescription = description.trim() || null;
    const baseline = baselineRef.current;

    if (nextBrand !== baseline.brand) {
      patch.brand = nextBrand;
    }
    if (nextTitle !== baseline.title) {
      patch.title = nextTitle;
    }
    if (nextDescription !== baseline.description) {
      patch.description = nextDescription;
    }
    if (parsedPrice.value !== baseline.price) {
      patch.price = parsedPrice.value;
    }
    if (nextCurrency !== baseline.currency) {
      patch.currency = nextCurrency;
    }

    if (Object.keys(patch).length === 0) {
      onDone();
      return;
    }

    patchProduct.mutate(
      { id: item.id, boardId, patch },
      {
        onSuccess: () => onDone(),
        onError: () => {
          setSubmitError('Could not save changes. Please try again.');
        },
      },
    );
  }

  function handleKeyDown(e: KeyboardEvent<HTMLFormElement>) {
    if (e.key === 'Escape') {
      e.stopPropagation();
      onDone();
    } else if (e.key === 'Enter' && (e.metaKey || e.ctrlKey)) {
      e.preventDefault();
      e.currentTarget.requestSubmit();
    }
  }

  const brandId = `${baseId}-brand`;
  const titleId = `${baseId}-title`;
  const priceId = `${baseId}-price`;
  const priceErrId = `${baseId}-price-err`;
  const currencyId = `${baseId}-currency`;
  const currencyErrId = `${baseId}-currency-err`;
  const currencyListId = `${baseId}-currencies`;
  const descId = `${baseId}-desc`;

  return (
    <form
      onSubmit={handleSubmit}
      onKeyDown={handleKeyDown}
      className="space-y-3.5"
      noValidate
    >
      <div>
        <FieldLabel
          htmlFor={brandId}
          label="Brand"
          overridden={overridden.has('brand')}
          disabled={patchProduct.isPending}
          onReset={() => resetFields(['brand'])}
        />
        <input
          id={brandId}
          type="text"
          value={brand}
          onChange={(e) => setBrand(e.target.value)}
          maxLength={120}
          placeholder="Brand"
          className={INPUT_CLASS}
        />
      </div>

      <div>
        <FieldLabel
          htmlFor={titleId}
          label="Title"
          overridden={overridden.has('title')}
          disabled={patchProduct.isPending}
          onReset={() => resetFields(['title'])}
        />
        <input
          id={titleId}
          type="text"
          value={title}
          onChange={(e) => setTitle(e.target.value)}
          maxLength={300}
          placeholder="Product title"
          className={INPUT_CLASS}
        />
      </div>

      <div className="grid grid-cols-[1fr_5.5rem] gap-2.5">
        <div>
          <FieldLabel
            htmlFor={priceId}
            label="Price"
            overridden={overridden.has('price')}
            disabled={patchProduct.isPending}
            onReset={() => resetFields(['price'])}
          />
          <input
            id={priceId}
            type="text"
            inputMode="decimal"
            value={price}
            onChange={(e) => {
              setPrice(e.target.value);
              if (priceError) {
                setPriceError(null);
              }
            }}
            placeholder="0.00"
            aria-invalid={priceError ? true : undefined}
            aria-describedby={priceError ? priceErrId : undefined}
            className={`${INPUT_CLASS} tabular-nums`}
          />
          {priceError && (
            <p id={priceErrId} role="alert" className="text-danger mt-1 text-xs">
              {priceError}
            </p>
          )}
        </div>

        <div>
          <FieldLabel
            htmlFor={currencyId}
            label="Currency"
            overridden={overridden.has('currency')}
            disabled={patchProduct.isPending}
            onReset={() => resetFields(['currency'])}
          />
          <input
            id={currencyId}
            type="text"
            value={currency}
            onChange={(e) => {
              setCurrency(e.target.value.toUpperCase());
              if (currencyError) {
                setCurrencyError(null);
              }
            }}
            maxLength={3}
            list={currencyListId}
            placeholder="USD"
            aria-invalid={currencyError ? true : undefined}
            aria-describedby={currencyError ? currencyErrId : undefined}
            className={`${INPUT_CLASS} uppercase`}
          />
          <datalist id={currencyListId}>
            {COMMON_CURRENCIES.map((code) => (
              <option key={code} value={code} />
            ))}
          </datalist>
          {currencyError && (
            <p
              id={currencyErrId}
              role="alert"
              className="text-danger mt-1 text-xs"
            >
              {currencyError}
            </p>
          )}
        </div>
      </div>

      <div>
        <FieldLabel
          htmlFor={descId}
          label="Description"
          overridden={overridden.has('description')}
          disabled={patchProduct.isPending}
          onReset={() => resetFields(['description'])}
        />
        <textarea
          id={descId}
          rows={4}
          value={description}
          onChange={(e) => setDescription(e.target.value)}
          maxLength={5000}
          placeholder="Notes or description"
          className={`${INPUT_CLASS} resize-y leading-relaxed`}
        />
      </div>

      {submitError && (
        <p role="alert" className="text-danger text-xs">
          {submitError}
        </p>
      )}

      <div className="flex items-center justify-between gap-2 pt-1">
        <div className="flex items-center gap-2">
          <Button
            type="submit"
            variant="primary"
            size="sm"
            loading={patchProduct.isPending}
          >
            Save
          </Button>
          <Button
            type="button"
            variant="ghost"
            size="sm"
            disabled={patchProduct.isPending}
            onClick={onDone}
          >
            Cancel
          </Button>
        </div>
        {item.overriddenFields.length > 1 && (
          <Button
            type="button"
            variant="ghost"
            size="sm"
            disabled={patchProduct.isPending}
            onClick={() => resetFields([...item.overriddenFields])}
          >
            Reset all
          </Button>
        )}
      </div>
    </form>
  );
}

function FieldLabel({
  htmlFor,
  label,
  overridden,
  disabled,
  onReset,
}: {
  htmlFor: string;
  label: string;
  overridden: boolean;
  disabled: boolean;
  onReset: () => void;
}) {
  return (
    <div className="flex items-center justify-between pb-1">
      <label htmlFor={htmlFor} className="text-fg-muted text-xs">
        {label}
      </label>
      {overridden && (
        <button
          type="button"
          onClick={onReset}
          disabled={disabled}
          aria-label={`Reset ${label.toLowerCase()} to parsed value`}
          title="Revert to parsed value"
          className="text-fg-subtle hover:text-fg focus-visible:ring-focus inline-flex items-center gap-1 rounded-sm px-1 text-[10px] font-medium tracking-[0.12em] uppercase transition-colors outline-none focus-visible:ring-2 disabled:opacity-40"
        >
          <RotateCcw size={10} strokeWidth={1.75} aria-hidden />
          <span>Reset</span>
        </button>
      )}
    </div>
  );
}
