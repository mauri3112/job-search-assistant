import Foundation
import os

public struct RedactedLogger: Sendable {
    private let logger: Logger

    public init(subsystem: String, category: String) {
        logger = Logger(subsystem: subsystem, category: category)
    }

    public func info(_ message: String) {
        logger.info("\(SecretRedactor.redact(message), privacy: .private(mask: .hash))")
    }

    public func error(_ message: String) {
        logger.error("\(SecretRedactor.redact(message), privacy: .private(mask: .hash))")
    }
}
