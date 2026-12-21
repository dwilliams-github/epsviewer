import AppKit
import UniformTypeIdentifiers

/// Finder Quick Action ("Convert to PDF" or "Repair EPS Files").
///
/// Shared by both action extensions; which action it is comes from the Info.plist
/// key `EPSBatchAction`. The extension only collects the selected items and hands
/// them to the app, which does the work outside the sandbox.
final class ActionRequestHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let providers = context.inputItems
            .compactMap { ($0 as? NSExtensionItem)?.attachments }
            .flatMap { $0 }

        Task {
            var paths: [String] = []
            for provider in providers {
                if let url = await Self.fileURL(from: provider) { paths.append(url.path) }
            }
            do {
                guard let raw = Bundle.main.object(forInfoDictionaryKey: "EPSBatchAction") as? String,
                      let action = BatchRequest.Action(rawValue: raw), !paths.isEmpty else {
                    throw CocoaError(.featureUnsupported)
                }
                let request = BatchRequest(action: action, paths: paths)
                try request.save()
                NSWorkspace.shared.open(request.url)
                context.completeRequest(returningItems: nil)
            } catch {
                context.cancelRequest(withError: error)
            }
        }
    }

    /// Finder attachments carry a file URL, registered as public.file-url or the file's own type.
    private static func fileURL(from provider: NSItemProvider) async -> URL? {
        let candidates = [UTType.fileURL.identifier] + provider.registeredTypeIdentifiers
        for type in candidates where provider.hasItemConformingToTypeIdentifier(type) {
            let item = try? await provider.loadItem(forTypeIdentifier: type)
            if let url = item as? URL { return url }
            if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) { return url }
        }
        return nil
    }
}
