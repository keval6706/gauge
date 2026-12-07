/// Splits history points into continuous runs.
public enum HistorySegments {
    /// Splits `points` wherever neighbours are more than `gapThreshold` seconds apart.
    public static func split(_ points: [HistoryPoint], gapThreshold: Int64) -> [[HistoryPoint]] {
        var segments: [[HistoryPoint]] = []
        var current: [HistoryPoint] = []
        for point in points {
            if let previous = current.last, point.time - previous.time > gapThreshold {
                segments.append(current)
                current = []
            }
            current.append(point)
        }
        if !current.isEmpty { segments.append(current) }
        return segments
    }
}
