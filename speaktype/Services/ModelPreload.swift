import Foundation

/// Loads the selected model ahead of the first dictation, so that dictation
/// does not wait for it.
///
/// Safe to call more than once: `WhisperService.loadModel` joins a load that is
/// already running and returns at once when the model is already active.
@MainActor
enum ModelPreload {
    /// The UserDefaults key the model pickers store the selection under.
    static let selectedModelKey = "selectedModelVariant"

    /// Starts the load and returns its task, or nil when no model is selected
    /// or the app is quitting. A failed load is only reported to `log`: the
    /// first transcription loads the model again and surfaces the error then.
    ///
    /// `service` and `lifecycle` default to the shared instances. They are
    /// optional because a default argument cannot reference main-actor state.
    @discardableResult
    static func start(
        service: WhisperService? = nil,
        defaults: UserDefaults = .standard,
        lifecycle: TranscriptionLifecycle? = nil,
        log: @escaping @MainActor (String) -> Void = { _ in }
    ) -> Task<Void, Never>? {
        let service = service ?? .shared
        let lifecycle = lifecycle ?? .shared
        let variant = defaults.string(forKey: selectedModelKey) ?? ""
        guard !variant.isEmpty else {
            log("No model selected - skipping initialization")
            return nil
        }

        // Registered with the lifecycle so quitting mid-load waits for it.
        return lifecycle.perform {
            log("Initializing WhisperService with model: \(variant)")
            do {
                try await service.loadModel(variant: variant)
                log("Model preloaded successfully")
            } catch {
                log("Model preload failed: \(error.localizedDescription)")
            }
        }
    }
}
