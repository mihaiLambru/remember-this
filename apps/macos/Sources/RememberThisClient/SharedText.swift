import Foundation
import UniformTypeIdentifiers

/// Reads the text and web links that another app copied or shared.
public enum SharedText {
    @MainActor
    public static func load(from providers: [NSItemProvider]) async -> String? {
        var parts: [String] = []
        // A file would otherwise turn into the text of its local path.
        for provider in providers where !provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            if let text = await load(String.self, from: provider) {
                parts.append(text)
            } else if let url = await load(URL.self, from: provider) {
                parts.append(url.absoluteString)
            }
        }
        return combine(parts)
    }

    /// Some apps hand over a link twice: alone, and inside the text. Keeps every
    /// part that the others do not already contain.
    static func combine(_ parts: [String]) -> String? {
        let unique = parts.enumerated().filter { index, part in
            !parts.enumerated().contains { other, text in
                other != index && text.contains(part) && (text != part || other < index)
            }
        }
        let text = unique.map(\.element).joined(separator: "\n")
        return text.isEmpty ? nil : text
    }

    @MainActor
    private static func load<Value>(_ type: Value.Type, from provider: NSItemProvider) async -> Value?
    where Value: _ObjectiveCBridgeable & Sendable, Value._ObjectiveCType: NSItemProviderReading {
        guard provider.canLoadObject(ofClass: type) else { return nil }
        return await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: type) { value, _ in continuation.resume(returning: value) }
        }
    }
}
