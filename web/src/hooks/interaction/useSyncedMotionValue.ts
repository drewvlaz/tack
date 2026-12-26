import { useMotionValue, type MotionValue } from 'framer-motion';
import { useEffect } from 'react';

// A motion value gestures can drive freely, which moves to `saved` whenever
// the saved value changes (e.g. the card was moved on another device).
export function useSyncedMotionValue(saved: number): MotionValue<number> {
  const value = useMotionValue(saved);
  useEffect(() => value.set(saved), [value, saved]);
  return value;
}
