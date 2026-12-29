import type { ReactNode } from 'react';

export default function InviteCard({
  title,
  subtitle,
  children,
}: {
  title: string;
  subtitle?: string;
  children: ReactNode;
}) {
  return (
    <div className="bg-surface flex h-screen w-screen items-center justify-center">
      <div className="w-full max-w-sm px-8">
        <p className="text-fg-subtle mb-8 text-center text-[11px] font-medium tracking-[0.18em] uppercase">
          Tack
        </p>
        <h1 className="text-fg mb-1 text-base font-medium">{title}</h1>
        {subtitle && <p className="text-fg-muted mb-6 text-xs">{subtitle}</p>}
        {children}
      </div>
    </div>
  );
}
