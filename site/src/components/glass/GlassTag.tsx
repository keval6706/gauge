// A short line of facts drawn as the library's GlassBadge, its text flowing through the glass.
import { GlassBadge } from '../liquid-glass/glass-badge';

export default function GlassTag({ text }: { text: string }) {
  return <GlassBadge tint={0.3} className="text-white">{text}</GlassBadge>;
}
