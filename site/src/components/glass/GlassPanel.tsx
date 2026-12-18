// A panel drawn as the library's GlassCard: dark glass over the page's coloured backdrop.
import type { ReactNode } from 'react';
import { GlassCard } from '../liquid-glass/glass-card';

type Props = { children?: ReactNode; className?: string; tint?: number; blur?: number };

export default function GlassPanel({ children, className = '', tint = 0.45, blur = 12 }: Props) {
  return (
    <GlassCard tint={tint} blur={blur} className={`text-white ${className}`}>
      {children}
    </GlassCard>
  );
}
