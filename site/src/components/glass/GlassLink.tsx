// A link drawn as the library's GlassButton in its tinted material: Apple's blue pill.
import { GlassButton } from '../liquid-glass/glass-button';

const ICONS = { download: 'M12 3v12M7 10l5 5 5-5M5 21h14' };

type Props = { href: string; label: string; size?: 'sm' | 'md' | 'lg'; icon?: keyof typeof ICONS };

export default function GlassLink({ href, label, size = 'lg', icon }: Props) {
  const glyph = icon && (
    <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2.2} strokeLinecap="round" strokeLinejoin="round"><path d={ICONS[icon]} /></svg>
  );
  return (
    <GlassButton asChild size={size} material="tinted" icon={glyph} iconPosition="start" className="bg-[#0071e3] font-normal text-white">
      <a href={href}>{label}</a>
    </GlassButton>
  );
}
