import Foundation

enum SharedText {
    /// Joins the text and web links that another app handed over.
    @MainActor
    static func load(from providers: [NSItemProvider]) async -> String? {
        var parts: [String] = []
        for provider in providers {
            if let text = await load(String.self, from: provider) {
                parts.append(text)
            } else if let url = await load(URL.self, from: provider), !url.isFileURL {
                parts.append(url.absoluteString)
            }
        }
        // Some apps hand over a link twice: alone, and at the end of the text.
        let unique = parts.enumerated().filter { index, part in
            !parts.enumerated().contains { $0 != index && $1.contains(part) && ($1 != part || $0 < index) }
        }
        let text = unique.map(\.element).joined(separator: "\n")
        return text.isEmpty ? nil : text
    }

    @MainActor
    private static func load<Value: _ObjectiveCBridgeable & Sendable>(_ type: Value.Type, from provider: NSItemProvider) async -> Value?
    where Value._ObjectiveCType: NSItemProviderReading {
        guard provider.canLoadObject(ofClass: type) else { return nil }
        return await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: type) { value, _ in continuation.resume(returning: value) }
        }
    }
}
