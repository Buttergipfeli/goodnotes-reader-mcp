import AppKit

@MainActor
enum SetupApp {
    static func run() {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApp.activate()
        let folderAccess = FolderAccess()

        if folderAccess.restore(), folderAccess.scope == .full {
            let choice = alert(
                "Already set up",
                "Your AI tools can read your Goodnotes notebooks. Nothing runs in the background.",
                buttons: ["Done", "Choose Folder Again…"]
            )
            if choice == .alertSecondButtonReturn { grantAccess(folderAccess) }
            return
        }

        guard FolderAccess.isGoodnotesInstalled else {
            let choice = alert(
                "Goodnotes for Mac not found",
                "Install Goodnotes from the Mac App Store and sign in so your notes sync to this Mac. Then open this app again.",
                buttons: ["Quit", "Choose Folder Manually…"]
            )
            if choice == .alertSecondButtonReturn { grantAccess(folderAccess) }
            return
        }

        alert(
            "Allow read access to Goodnotes",
            "In the next window, just click \"Grant Read Access\". The Goodnotes folder is already selected.\n\nAccess is read-only and limited to this one folder. It covers the text as well as PDFs, images and drawings.",
            buttons: ["Continue"]
        )
        grantAccess(folderAccess)
    }

    private static func grantAccess(_ folderAccess: FolderAccess) {
        guard folderAccess.choose() else { return }
        alert(
            "Done",
            "Your AI tools can now read your Goodnotes notebooks. You can close this app, it does not run in the background.",
            buttons: ["Done"]
        )
    }

    @discardableResult
    private static func alert(_ title: String, _ message: String, buttons: [String]) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        buttons.forEach { alert.addButton(withTitle: $0) }
        return alert.runModal()
    }
}
