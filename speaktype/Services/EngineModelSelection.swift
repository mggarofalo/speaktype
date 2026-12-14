import Foundation

/// Which model is selected after the transcription engine changes.
///
/// `selectedModelVariant` is one setting shared by every engine, but engines do
/// not run the same models: the Whisper engines share a catalog and Parakeet
/// has its own. Each engine therefore remembers the model it last used, so
/// trying another engine and coming back restores the earlier choice instead of
/// leaving a model the engine cannot run.
enum EngineModelSelection {
    static let mapKey = "selectedModelVariantByEngine"

    // MARK: - Remembered selection

    private static func map() -> [String: String] {
        guard let raw = UserDefaults.standard.string(forKey: mapKey),
            let data = raw.data(using: .utf8),
            let decoded = try? JSONDecoder().decode([String: String].self, from: data)
        else { return [:] }
        return decoded
    }

    static func rememberedVariant(for engine: TranscriptionEngineKind) -> String? {
        map()[engine.rawValue]
    }

    static func remember(_ variant: String, for engine: TranscriptionEngineKind) {
        guard !variant.isEmpty else { return }
        var current = map()
        current[engine.rawValue] = variant
        guard let data = try? JSONEncoder().encode(current),
            let raw = String(data: data, encoding: .utf8)
        else { return }
        UserDefaults.standard.set(raw, forKey: mapKey)
    }

    // MARK: - Rule

    /// The selection for an engine with catalog `models`: the current model if
    /// this engine can use it, else the one it used last, else its first
    /// downloaded model in catalog order, else none.
    static func selection(
        current: String,
        remembered: String?,
        models: [AIModel],
        isDownloaded: (String) -> Bool
    ) -> String {
        func usable(_ variant: String) -> Bool {
            models.contains { $0.variant == variant } && isDownloaded(variant)
        }
        if usable(current) { return current }
        if let remembered, usable(remembered) { return remembered }
        return models.first(where: { isDownloaded($0.variant) })?.variant ?? ""
    }

    /// Records the outgoing engine's model and returns the selection for the
    /// incoming one.
    static func selectionAfterSwitch(
        from old: TranscriptionEngineKind,
        to new: TranscriptionEngineKind,
        current: String,
        isDownloaded: (String) -> Bool
    ) -> String {
        remember(current, for: old)
        return selection(
            current: current,
            remembered: rememberedVariant(for: new),
            models: AIModel.models(for: new),
            isDownloaded: isDownloaded)
    }
}
