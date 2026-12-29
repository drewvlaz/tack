import type { ReactNode } from 'react';

export default function Kbd({ children }: { children: ReactNode }) {
  return (
    <kbd className="bg-surface-muted text-fg ring-border/70 rounded px-1.5 py-0.5 font-mono text-[11px] ring-1">
      {children}
    </kbd>
  );
}
