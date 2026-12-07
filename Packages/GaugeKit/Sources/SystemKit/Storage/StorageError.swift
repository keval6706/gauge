/// Errors raised while reading storage devices, mounts and volume capacity.
public enum StorageError: Error, Equatable, Sendable {
    /// `getfsstat` failed; `errno` is the C error number it set.
    case mountTable(errno: Int32)
    /// The capacity of the volume mounted at `mountPoint` could not be read.
    case capacityUnavailable(mountPoint: String)
}
