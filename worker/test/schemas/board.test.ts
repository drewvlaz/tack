import { describe, expect, it } from 'vitest';
import {
  AddItemBody,
  ImageRotationSchema,
  PatchBoardItemBody,
  PatchProductItemBody,
} from '../../src/schemas/board';

describe('PatchBoardItemBody', () => {
  it('accepts ordinary numeric coordinates', () => {
    expect(() =>
      PatchBoardItemBody.parse({
        x: 12,
        y: -3.5,
        width: 200,
        height: 280,
        zIndex: 4,
      }),
    ).not.toThrow();
  });

  it('rejects NaN and Infinity for x/y', () => {
    expect(() => PatchBoardItemBody.parse({ x: NaN })).toThrow();
    expect(() => PatchBoardItemBody.parse({ y: Infinity })).toThrow();
    expect(() => PatchBoardItemBody.parse({ x: -Infinity })).toThrow();
  });

  it('rejects non-positive width and height', () => {
    expect(() => PatchBoardItemBody.parse({ width: 0 })).toThrow();
    expect(() => PatchBoardItemBody.parse({ height: -1 })).toThrow();
  });

  it('rejects non-integer zIndex', () => {
    expect(() => PatchBoardItemBody.parse({ zIndex: 1.5 })).toThrow();
  });
});

describe('AddItemBody.sourceUrl', () => {
  const base = {
    title: null,
    brand: null,
    description: null,
    price: null,
    currency: null,
    details: [],
    images: [],
    x: 0,
    y: 0,
  };

  it('rejects file: and data: schemes', () => {
    expect(() =>
      AddItemBody.parse({ ...base, sourceUrl: 'file:///etc/passwd' }),
    ).toThrow();
    expect(() =>
      AddItemBody.parse({ ...base, sourceUrl: 'data:text/html,<script>' }),
    ).toThrow();
  });

  it('rejects private IP literals', () => {
    expect(() =>
      AddItemBody.parse({ ...base, sourceUrl: 'http://169.254.169.254/' }),
    ).toThrow();
    expect(() =>
      AddItemBody.parse({ ...base, sourceUrl: 'http://10.0.0.1/' }),
    ).toThrow();
  });

  it('accepts a normal https product URL', () => {
    expect(() =>
      AddItemBody.parse({
        ...base,
        sourceUrl: 'https://lemaire.fr/products/x',
      }),
    ).not.toThrow();
  });
});

describe('PatchProductItemBody', () => {
  it('accepts partial overrides, null clears, and uppercases currency', () => {
    const parsed = PatchProductItemBody.parse({
      price: 49.5,
      currency: 'eur',
      brand: null,
      reset: ['title'],
    });
    expect(parsed).toEqual({
      price: 49.5,
      currency: 'EUR',
      brand: null,
      reset: ['title'],
    });
  });

  it('rejects negative or non-finite price', () => {
    expect(() => PatchProductItemBody.parse({ price: -1 })).toThrow();
    expect(() => PatchProductItemBody.parse({ price: NaN })).toThrow();
    expect(() => PatchProductItemBody.parse({ price: Infinity })).toThrow();
  });

  it('rejects malformed currency codes', () => {
    expect(() => PatchProductItemBody.parse({ currency: 'US' })).toThrow();
    expect(() => PatchProductItemBody.parse({ currency: 'USDD' })).toThrow();
    expect(() => PatchProductItemBody.parse({ currency: '123' })).toThrow();
  });
});

describe('ImageRotationSchema', () => {
  it('accepts quarter turns only', () => {
    for (const deg of [0, 90, 180, 270]) {
      expect(ImageRotationSchema.parse(deg)).toBe(deg);
    }
    for (const bad of [-90, 45, 360, 90.5]) {
      expect(() => ImageRotationSchema.parse(bad)).toThrow();
    }
  });
});
