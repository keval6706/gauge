// A link drawn as the library's GlassButton. `primary` is the solid white call to action.
import { GlassButton } from '../liquid-glass/glass-button';

const ICONS = {
  download: 'M12 3v12M7 10l5 5 5-5M5 21h14',
  arrow: 'M5 12h14M13 6l6 6-6 6',
};

type Props = { href: string; label: string; size?: 'sm' | 'md' | 'lg'; primary?: boolean; icon?: keyof typeof ICONS };

export default function GlassLink({ href, label, size = 'lg', primary = false, icon }: Props) {
  const glyph = icon && (
    <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2.2} strokeLinecap="round" strokeLinejoin="round"><path d={ICONS[icon]} /></svg>
  );
  return (
    <GlassButton asChild size={size} material={primary ? 'tinted' : 'clear'} tint={primary ? undefined : 0.25} icon={glyph} iconPosition={icon === 'download' ? 'start' : 'end'}
      className={primary ? 'bg-white font-semibold text-neutral-900' : 'font-semibold text-white'}>
      <a href={href}>{label}</a>
    </GlassButton>
  );
}
