import { AnimatePresence, motion } from 'framer-motion';
import type { ReactNode } from 'react';
import { spring } from '../../config';
import { useHotkey } from '../../hooks/useHotkey';

type ModalProps = {
  open: boolean;
  ariaLabel: string;
  onClose: () => void;
  maxWidthClass?: string;
  children: ReactNode;
};

export default function Modal({
  open,
  ariaLabel,
  onClose,
  maxWidthClass = 'max-w-[440px]',
  children,
}: ModalProps) {
  useHotkey('Escape', onClose, {
    scope: 'modal',
    enabled: open,
    allowInInputs: true,
  });

  return (
    <AnimatePresence>
      {open && (
        <motion.div
          className="pointer-events-auto fixed inset-0 z-50 flex items-center justify-center bg-black/40 backdrop-blur-sm"
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.15 }}
          onClick={onClose}
        >
          <motion.div
            role="dialog"
            aria-modal="true"
            aria-label={ariaLabel}
            className={`bg-surface-raised ring-border/60 mx-4 w-full ${maxWidthClass} rounded-xl p-5 shadow-2xl ring-1`}
            initial={{ opacity: 0, scale: 0.96, y: 8 }}
            animate={{ opacity: 1, scale: 1, y: 0 }}
            exit={{ opacity: 0, scale: 0.96, y: 8 }}
            transition={{ type: 'spring', ...spring.panel }}
            onClick={(e) => e.stopPropagation()}
          >
            {children}
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
