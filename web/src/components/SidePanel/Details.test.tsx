import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { fireEvent, render, waitFor } from '@testing-library/react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { BoardItem } from '../../lib/trpc';
import Details from './Details';

vi.mock('../../api/items', () => ({
  patchProductItem: vi.fn(),
}));

import { patchProductItem } from '../../api/items';

const patchProductMock = vi.mocked(patchProductItem);

type ProductItem = Extract<BoardItem, { kind: 'product' }>;

function makeItem(overrides: Partial<ProductItem> = {}): ProductItem {
  return {
    kind: 'product',
    id: 'item-1',
    addedAt: 1_700_000_000,
    addedBy: 'u1',
    updatedAt: 1_700_000_000,
    x: 0,
    y: 0,
    width: 220,
    height: 400,
    zIndex: 1,
    tags: [],
    title: 'Wool Coat',
    brand: 'Lemaire',
    description: 'Double-breasted.',
    price: 890,
    currency: 'USD',
    overriddenFields: [],
    details: [],
    sourceUrl: 'https://example.com/coat',
    images: [],
    ...overrides,
  };
}

function renderDetails(item: ProductItem, canEdit = true) {
  const client = new QueryClient({
    defaultOptions: { queries: { retry: false }, mutations: { retry: false } },
  });
  return render(
    <QueryClientProvider client={client}>
      <Details item={item} boardId="board-1" canEdit={canEdit} />
    </QueryClientProvider>,
  );
}

beforeEach(() => {
  vi.clearAllMocks();
});

describe('Details overrides editor', () => {
  it('hides Edit affordance for read-only viewers', () => {
    const { queryByRole } = renderDetails(makeItem(), false);
    expect(queryByRole('button', { name: 'Edit' })).toBeNull();
  });

  it('sends only changed fields so untouched fields stay un-overridden', async () => {
    const item = makeItem();
    patchProductMock.mockResolvedValue({
      ...item,
      price: 650,
      overriddenFields: ['price'],
    });

    const { getByRole, getByLabelText } = renderDetails(item);
    fireEvent.click(getByRole('button', { name: 'Edit' }));

    fireEvent.change(getByLabelText('Price'), { target: { value: '650' } });
    fireEvent.click(getByRole('button', { name: 'Save' }));

    await waitFor(() =>
      expect(patchProductMock).toHaveBeenCalledWith('item-1', { price: 650 }),
    );
  });

  it('rejects invalid price and currency inline without calling API', () => {
    const { getByRole, getByLabelText, getByText } = renderDetails(makeItem());
    fireEvent.click(getByRole('button', { name: 'Edit' }));

    fireEvent.change(getByLabelText('Price'), { target: { value: '-5' } });
    fireEvent.change(getByLabelText('Currency'), { target: { value: 'US' } });
    fireEvent.click(getByRole('button', { name: 'Save' }));

    expect(patchProductMock).not.toHaveBeenCalled();
    expect(getByText('Enter a valid non-negative price')).toBeInTheDocument();
    expect(getByText('3-letter code (e.g. USD)')).toBeInTheDocument();
  });

  it('resets an overridden field to the server-returned parsed value', async () => {
    const item = makeItem({ price: 500, overriddenFields: ['price'] });
    patchProductMock.mockResolvedValue(
      makeItem({ price: 890, overriddenFields: [] }),
    );

    const { getByRole, getByLabelText } = renderDetails(item);
    fireEvent.click(getByRole('button', { name: 'Edit' }));

    fireEvent.click(
      getByRole('button', { name: 'Reset price to parsed value' }),
    );

    await waitFor(() =>
      expect(patchProductMock).toHaveBeenCalledWith('item-1', {
        reset: ['price'],
      }),
    );
    await waitFor(() =>
      expect((getByLabelText('Price') as HTMLInputElement).value).toBe('890'),
    );
  });

  it('cancels on Escape without saving', () => {
    const { getByRole, getByLabelText, queryByLabelText } = renderDetails(
      makeItem(),
    );
    fireEvent.click(getByRole('button', { name: 'Edit' }));

    const priceInput = getByLabelText('Price');
    fireEvent.change(priceInput, { target: { value: '123' } });
    fireEvent.keyDown(priceInput, { key: 'Escape' });

    expect(patchProductMock).not.toHaveBeenCalled();
    expect(queryByLabelText('Price')).toBeNull();
  });

  it('does not override untouched fields when item refreshes while editor is open', async () => {
    const initial = makeItem({ title: 'Wool Coat', price: 890 });
    patchProductMock.mockResolvedValue(
      makeItem({
        title: 'Wool Coat (Refreshed)',
        price: 700,
        overriddenFields: ['price'],
      }),
    );

    const client = new QueryClient({
      defaultOptions: { queries: { retry: false }, mutations: { retry: false } },
    });
    const { rerender, getByRole, getByLabelText } = render(
      <QueryClientProvider client={client}>
        <Details item={initial} boardId="board-1" canEdit />
      </QueryClientProvider>,
    );

    fireEvent.click(getByRole('button', { name: 'Edit' }));

    // Simulate a background refresh changing `title` while the user is editing `price`.
    rerender(
      <QueryClientProvider client={client}>
        <Details
          item={makeItem({ title: 'Wool Coat (Refreshed)', price: 890 })}
          boardId="board-1"
          canEdit
        />
      </QueryClientProvider>,
    );

    fireEvent.change(getByLabelText('Price'), { target: { value: '700' } });
    fireEvent.click(getByRole('button', { name: 'Save' }));

    await waitFor(() =>
      expect(patchProductMock).toHaveBeenCalledWith('item-1', { price: 700 }),
    );
  });
});
