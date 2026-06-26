import OSLog

/// Centralized loggers, so diagnostics are greppable in Console without `print`.
enum Log {
    static let app = Logger(subsystem: "com.jac.LAbonne", category: "app")
    static let ai = Logger(subsystem: "com.jac.LAbonne", category: "ai")
    static let notif = Logger(subsystem: "com.jac.LAbonne", category: "notifications")
}
