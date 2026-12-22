import Foundation

enum Resource {
    static func url(_ filename: String) -> URL {
        #if VERIFY
        return URL(fileURLWithPath: ProcessInfo.processInfo.environment["PT_RESOURCES"] ?? ".")
            .appendingPathComponent(filename)
        #else
        return Bundle.main.resourceURL!.appendingPathComponent(filename)
        #endif
    }
}
