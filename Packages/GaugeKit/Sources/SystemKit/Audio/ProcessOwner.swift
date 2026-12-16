import Darwin
import Foundation

/// Finds which app a process belongs to, for audio that plays from a helper: a browser's
/// audio service, or a WebKit process working for Safari, Mail or an app's web view.
public enum ProcessOwner {
    /// The process macOS holds responsible for `pid` (its app, for a helper or XPC service), or
    /// nil when it is `pid` itself or can't be told. Uses the private
    /// `responsibility_get_pid_responsible_for_pid`, looked up at run time so its absence only
    /// skips this step (see PRIVATE_APIS.md).
    public static func responsiblePID(for pid: pid_t) -> pid_t? {
        guard let lookup = responsibleLookup else { return nil }
        let owner = lookup(pid)
        return owner > 0 && owner != pid ? owner : nil
    }

    /// The path of `pid`'s executable, or nil.
    public static func executablePath(_ pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(bytes: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, encoding: .utf8)
    }

    /// The outermost `.app` bundle that `path` lies in, or nil: for a helper deep inside an app
    /// (`Google Chrome.app/…/Helpers/Google Chrome Helper.app/…`) it is the app itself.
    public static func outermostApp(containing path: String) -> String? {
        let components = (path as NSString).pathComponents
        guard let index = components.firstIndex(where: { $0.hasSuffix(".app") }) else { return nil }
        return NSString.path(withComponents: Array(components[...index]))
    }

    /// How far up the parent chain `regularAppOwner` looks for an app.
    public static let parentSearchDepth = 6

    /// The Dock app `pid` plays for, or nil: `pid` itself when it is one, else the process
    /// responsible for it or one of that process's parents, else one of `pid`'s own parents.
    /// Daemons, agents and menu bar apps with no Dock icon have none.
    public static func regularAppOwner(
        of pid: pid_t, responsible: pid_t?, isRegularApp: (pid_t) -> Bool, parent: (pid_t) -> pid_t
    ) -> pid_t? {
        guard pid > 0 else { return nil }
        if isRegularApp(pid) { return pid }
        for start in [responsible, pid].compactMap({ $0 }) where start > 0 {
            var current = start
            for _ in 0...parentSearchDepth {
                if isRegularApp(current) { return current }
                current = parent(current)
                guard current > 1 else { break }
            }
        }
        return nil
    }

    /// The parent of `pid`, or 0 when it can't be read.
    public static func parentPID(_ pid: pid_t) -> pid_t {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return 0 }
        return pid_t(info.pbi_ppid)
    }

    private typealias ResponsibleLookup = @convention(c) (pid_t) -> pid_t

    private static let responsibleLookup: ResponsibleLookup? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
        else { return nil }
        return unsafeBitCast(symbol, to: ResponsibleLookup.self)
    }()
}
