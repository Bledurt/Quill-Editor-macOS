import AppKit

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: LibraryStore?

    func library() -> LibraryStore {
        if let store { return store }
        let store = LibraryStore(url: LibraryStore.defaultURL)
        self.store = store
        return store
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if let store, !store.save() {
            let alert = NSAlert()
            alert.messageText = "Your library edits could not be saved"
            alert.informativeText = "Your edits are still in memory. Open Library and retry saving before quitting."
            alert.addButton(withTitle: "Keep Quill-Editor Open")
            alert.runModal()
            return .terminateCancel
        }
        let documents = NSDocumentController.shared
        guard !documents.documents.isEmpty else { return .terminateNow }
        documents.reviewUnsavedDocuments(withAlertTitle: "Quit Quill-Editor", cancellable: true, delegate: self, didReviewAllSelector: #selector(didReviewDocuments(_:didReviewAll:contextInfo:)), contextInfo: nil)
        return .terminateLater
    }

    @objc private func didReviewDocuments(_ controller: NSDocumentController, didReviewAll: Bool, contextInfo: UnsafeMutableRawPointer?) {
        NSApplication.shared.reply(toApplicationShouldTerminate: didReviewAll)
    }
}
