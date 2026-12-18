// The library's GlassBadge, its text flowing through the glass: marks the latest release.
import { GlassBadge } from '../liquid-glass/glass-badge';

export default function GlassNew() {
  return <GlassBadge tint={0.5} className="align-middle text-neutral-900">New</GlassBadge>;
}
