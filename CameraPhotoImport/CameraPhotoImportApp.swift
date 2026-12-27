//
//  CameraPhotoImportApp.swift
//  CameraPhotoImport
//
//  Created by Federico Merlin on 03/04/2026.
//

import SwiftUI

@main
struct CameraPhotoImportApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    private var viewModel: ImportViewModel { appDelegate.viewModel }

    var body: some Scene {
        Window("RAW Camera Import", id: "main") {
            ContentView(viewModel: viewModel)
        }
        .defaultSize(width: 920, height: 680)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Choose Source…") { viewModel.browseSource() }
                    .keyboardShortcut("o")
                    .disabled(viewModel.isImporting)
                Button("Choose Destination…") { viewModel.browseDestination() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
                    .disabled(viewModel.isImporting)
                Divider()
                Button("Rescan Source") { viewModel.scan() }
                    .keyboardShortcut("r")
                    .disabled(!viewModel.canRescan)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let viewModel = ImportViewModel()

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard viewModel.isImporting else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "An import is still running"
        alert.informativeText = "If you quit now, the remaining photos won’t be imported."
        alert.addButton(withTitle: "Keep Importing")
        alert.addButton(withTitle: "Quit")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
}
