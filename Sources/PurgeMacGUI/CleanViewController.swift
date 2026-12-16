// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit
@preconcurrency import PurgeMacCore

/// Junk-cleanup section: scans one category at a time, shows checkable items,
/// and moves the selected items to the Trash.
final class CleanViewController: NSViewController {
    private let itemTableView = NSTableView()
    private let itemScroll = NSScrollView()
    private let statusLabel = NSTextField(labelWithString: L("clean.status.initial"))
    private let refreshButton = NSButton()
    private let selectAllCheckbox = NSButton(checkboxWithTitle: L("clean.selectAll"), target: nil, action: nil)
    private let moveToTrashButton = NSButton(title: L("clean.button.moveToTrash"), target: nil, action: nil)
    private let selectedSizeLabel = NSTextField(labelWithString: "")
    private let progressIndicator = NSProgressIndicator()
    private let loadingOverlay = NSView()

    private var itemsByCategory: [JunkCategory: [JunkItem]] = [:]
    private var currentCategory: JunkCategory?
    private var selectedIndexes: Set<Int> = []
    private var currentMode: String = "cleanup"
    private var isLoading = false

    func setMode(_ identifier: String) {
        currentMode = identifier
        currentCategory = nil
        selectedIndexes = []
        itemTableView.reloadData()
        updateMoveToTrashButtonVisibility()

        switch identifier {
        case "clean.caches":
            autoScanCategory(.userCaches)
        case "clean.unfinishedDownloads":
            autoScanCategory(.unfinishedDownloads)
        case "clean.logs":
            autoScanCategory(.logs)
        case "clean.leftovers":
            autoScanCategory(.leftovers)
        case "clean.largeFiles":
            autoScanCategory(.largeFiles)
        case "clean.aiModels":
            autoScanCategory(.aiModels)
        case "dev.xcode":
            autoScanCategory(.devXcode)
        case "dev.homebrew":
            autoScanCategory(.devHomebrew)
        case "dev.node":
            autoScanCategory(.devNode)
        case "dev.python":
            autoScanCategory(.devPython)
        case "dev.rust":
            autoScanCategory(.devRust)
        case "dev.go":
            autoScanCategory(.devGo)
        case "dev.jetbrains":
            autoScanCategory(.devJetBrains)
        case "dev.vscode":
            autoScanCategory(.devVSCode)
        case "dev.containers":
            autoScanCategory(.devContainers)
        case "dev.dart":
            autoScanCategory(.devDart)
        case "dev.ruby":
            autoScanCategory(.devRuby)
        case "dev.php":
            autoScanCategory(.devPhp)
        case "dev.java":
            autoScanCategory(.devJava)
        case "dev.terraform":
            autoScanCategory(.devTerraform)
        case "dev.electron":
            autoScanCategory(.devElectron)
        case "dev.git":
            autoScanCategory(.devGit)
        case "dev.ci":
            autoScanCategory(.devCI)
        case "dev.shell":
            autoScanCategory(.devShell)
        case "dev.android":
            autoScanCategory(.devAndroid)
        case "dev.scala":
            autoScanCategory(.devScala)
        default:
            break
        }
    }

    private func autoScanCategory(_ category: JunkCategory) {
        isLoading = true
        itemScroll.isHidden = false
        itemTableView.isHidden = false
        // Force layout to ensure scroll view has frame before showing overlay
        view.layoutSubtreeIfNeeded()
        loadingOverlay.isHidden = false
        progressIndicator.startAnimation(nil)
        itemTableView.reloadData()
        selectAllCheckbox.isHidden = true
        moveToTrashButton.isHidden = true
        statusLabel.stringValue = L("clean.status.scanning", category.localizedDisplayName)

        // Create new scanner to read latest settings from UserDefaults
        let scanner = JunkScanner()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let items = scanner.scan(category: category)
            DispatchQueue.main.async {
                self?.isLoading = false
                self?.progressIndicator.stopAnimation(nil)
                self?.loadingOverlay.isHidden = true
                self?.itemsByCategory[category] = items
                self?.currentCategory = category
                // Select items that are selectedByDefault
                self?.selectedIndexes = Set(items.enumerated().filter { $0.element.selectedByDefault }.map { $0.offset })
                self?.itemTableView.reloadData()
                self?.adjustColumnWidth(for: items)
                self?.updateSelectAllCheckboxState()
                self?.updateMoveToTrashButtonVisibility()
                self?.selectAllCheckbox.isHidden = items.isEmpty
                self?.statusLabel.stringValue = category == .largeFiles
                    ? L("clean.status.largeFiles", items.count)
                    : L("clean.status.found", items.count, category.localizedDisplayName)
            }
        }
    }

    func reloadData() {
        if let itemColumn = itemTableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("item")) {
            itemColumn.title = L("clean.column.items")
        }
        setMoveToTrashButtonTitle()
        refreshButton.toolTip = L("clean.button.refresh.tooltip")
        selectAllCheckbox.title = L("clean.selectAll")
        if currentCategory == nil && !isLoading {
            statusLabel.stringValue = L("clean.status.initial")
        }
        itemTableView.reloadData()
    }

    override func loadView() {
        let root = NSView()

        itemTableView.delegate = self
        itemTableView.dataSource = self
        itemTableView.usesAlternatingRowBackgroundColors = true
        itemTableView.columnAutoresizingStyle = .noColumnAutoresizing
        let itemColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("item"))
        itemColumn.title = L("clean.column.items")
        itemColumn.minWidth = 200
        itemColumn.resizingMask = .userResizingMask
        itemTableView.addTableColumn(itemColumn)

        itemScroll.documentView = itemTableView
        itemScroll.hasVerticalScroller = true
        itemScroll.hasHorizontalScroller = true

        // Loading overlay with semi-transparent background (exactly like UninstallViewController)
        loadingOverlay.wantsLayer = true
        loadingOverlay.layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.7).cgColor
        loadingOverlay.isHidden = true

        progressIndicator.style = .spinning
        progressIndicator.controlSize = .regular
        progressIndicator.translatesAutoresizingMaskIntoConstraints = false
        loadingOverlay.addSubview(progressIndicator)

        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingMiddle
        statusLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        // Refresh button with SF Symbol
        refreshButton.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: L("clean.button.refresh"))
        refreshButton.bezelStyle = .smallSquare
        refreshButton.isBordered = false
        refreshButton.target = self
        refreshButton.action = #selector(refreshClicked)
        refreshButton.toolTip = L("clean.button.refresh.tooltip")

        selectAllCheckbox.target = self
        selectAllCheckbox.action = #selector(selectAllToggled)
        selectAllCheckbox.isHidden = true

        setMoveToTrashButtonTitle()
        moveToTrashButton.target = self
        moveToTrashButton.action = #selector(moveToTrashClicked)
        moveToTrashButton.bezelStyle = .rounded
        moveToTrashButton.isHidden = true

        selectedSizeLabel.textColor = .secondaryLabelColor
        selectedSizeLabel.lineBreakMode = .byTruncatingTail

        // Listen for language changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(languageDidChange),
            name: .languageChanged,
            object: nil
        )

        // Listen for large files settings changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(largeFilesSettingsChanged),
            name: .largeFilesSettingsChanged,
            object: nil
        )

        // Add all views to root (order matters for z-order - loadingOverlay must come after itemScroll)
        for subview in [statusLabel, refreshButton, selectAllCheckbox, moveToTrashButton, selectedSizeLabel, itemScroll, loadingOverlay] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(subview)
        }

        NSLayoutConstraint.activate([
            statusLabel.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
            statusLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            statusLabel.trailingAnchor.constraint(equalTo: refreshButton.leadingAnchor, constant: -8),

            refreshButton.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor),
            refreshButton.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            refreshButton.widthAnchor.constraint(equalToConstant: 28),
            refreshButton.heightAnchor.constraint(equalToConstant: 24),

            selectAllCheckbox.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 8),
            selectAllCheckbox.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),

            moveToTrashButton.centerYAnchor.constraint(equalTo: selectAllCheckbox.centerYAnchor),
            moveToTrashButton.leadingAnchor.constraint(equalTo: selectAllCheckbox.trailingAnchor, constant: 12),
            moveToTrashButton.widthAnchor.constraint(equalToConstant: 110),

            selectedSizeLabel.centerYAnchor.constraint(equalTo: selectAllCheckbox.centerYAnchor),
            selectedSizeLabel.leadingAnchor.constraint(equalTo: moveToTrashButton.trailingAnchor, constant: 8),

            itemScroll.topAnchor.constraint(equalTo: selectAllCheckbox.bottomAnchor, constant: 8),
            itemScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            itemScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            itemScroll.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12),

            loadingOverlay.topAnchor.constraint(equalTo: itemScroll.topAnchor),
            loadingOverlay.leadingAnchor.constraint(equalTo: itemScroll.leadingAnchor),
            loadingOverlay.trailingAnchor.constraint(equalTo: itemScroll.trailingAnchor),
            loadingOverlay.bottomAnchor.constraint(equalTo: itemScroll.bottomAnchor),

            progressIndicator.centerXAnchor.constraint(equalTo: loadingOverlay.centerXAnchor),
            progressIndicator.centerYAnchor.constraint(equalTo: loadingOverlay.centerYAnchor),
        ])

        view = root
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        // Set up keyboard shortcuts
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }
            
            // Cmd+R to refresh
            if event.modifierFlags.contains(.command) && event.keyCode == 15 { // R key
                if self.view.window?.firstResponder != nil {
                    self.refreshClicked()
                    return nil
                }
            }
            
            // Esc to stop loading
            if event.keyCode == 53 { // Esc key
                if self.isLoading {
                    self.stopLoading()
                    return nil
                }
            }
            
            return event
        }
    }

    @objc private func refreshClicked() {
        guard let category = currentCategory else { return }
        autoScanCategory(category)
    }

    private func stopLoading() {
        isLoading = false
        progressIndicator.stopAnimation(nil)
        loadingOverlay.isHidden = true
        statusLabel.stringValue = L("clean.status.stopped")
    }

    @objc private func languageDidChange() {
        reloadData()
    }

    @objc private func largeFilesSettingsChanged() {
        // Rescan large files if currently viewing
        if currentCategory == .largeFiles && currentMode.hasPrefix("clean.largeFiles") {
            autoScanCategory(.largeFiles)
        }
    }

    private func setMoveToTrashButtonTitle() {
        let title = L("clean.button.moveToTrash")
        let attrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor.systemRed
        ]
        moveToTrashButton.attributedTitle = NSAttributedString(string: title, attributes: attrs)
    }

    @objc private func selectAllToggled(_ sender: NSButton) {
        guard let category = currentCategory else { return }
        let items = itemsByCategory[category] ?? []
        if sender.state == .on {
            selectedIndexes = Set(0..<items.count)
        } else {
            selectedIndexes.removeAll()
        }
        itemTableView.reloadData()
        updateMoveToTrashButtonVisibility()
    }

    private func updateSelectAllCheckboxState() {
        guard let category = currentCategory else {
            selectAllCheckbox.state = .off
            selectAllCheckbox.isEnabled = false
            return
        }
        let items = itemsByCategory[category] ?? []
        if items.isEmpty {
            selectAllCheckbox.state = .off
            selectAllCheckbox.isEnabled = false
        } else if selectedIndexes.count == items.count {
            selectAllCheckbox.state = .on
            selectAllCheckbox.isEnabled = true
        } else if selectedIndexes.isEmpty {
            selectAllCheckbox.state = .off
            selectAllCheckbox.isEnabled = true
        } else {
            selectAllCheckbox.state = .mixed
            selectAllCheckbox.isEnabled = true
        }
    }

    private func updateMoveToTrashButtonVisibility() {
        moveToTrashButton.isHidden = selectedIndexes.isEmpty

        // Update selected size label
        if selectedIndexes.isEmpty {
            selectedSizeLabel.stringValue = ""
        } else {
            guard let category = currentCategory,
                  let items = itemsByCategory[category] else {
                selectedSizeLabel.stringValue = ""
                return
            }
            let totalSize = items.enumerated()
                .filter { selectedIndexes.contains($0.offset) }
                .reduce(Int64(0)) { $0 + $1.element.size }
            selectedSizeLabel.stringValue = L("clean.selectedSize", Self.formatBytes(totalSize))
        }
    }

    @objc private func itemCheckboxToggled(_ sender: NSButton) {
        if sender.state == .on {
            selectedIndexes.insert(sender.tag)
        } else {
            selectedIndexes.remove(sender.tag)
        }
        updateSelectAllCheckboxState()
        updateMoveToTrashButtonVisibility()
    }

    @objc private func moveToTrashClicked() {
        guard let category = currentCategory else { return }
        let items = itemsByCategory[category] ?? []
        let itemsToClean = items.enumerated()
            .filter { selectedIndexes.contains($0.offset) }
            .map(\.element)

        guard !itemsToClean.isEmpty else { return }

        let alert = NSAlert()
        alert.messageText = L("clean.alert.confirm.title", itemsToClean.count)
        alert.informativeText = L("clean.alert.confirm.message")
        alert.alertStyle = .warning
        alert.addButton(withTitle: L("clean.alert.confirm.clean"))
        alert.addButton(withTitle: L("uninstall.alert.confirm.cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let itemsCopy = itemsToClean
        let categoryCopy = category

        isLoading = true
        loadingOverlay.isHidden = false
        progressIndicator.startAnimation(nil)

        Task.detached(priority: .userInitiated) { [weak self] in
            let result = JunkCleaner().clean(itemsCopy)

            // Check if any failures are due to permission issues
            let permissionFailures = result.failures.filter { $0.isPermissionError }
            var finalResult = result

            if !permissionFailures.isEmpty {
                // Ask user if they want to retry with admin privileges (password prompt)
                let shouldRetry = await MainActor.run {
                    let alert = NSAlert()
                    alert.messageText = L("clean.alert.permission.title")
                    alert.informativeText = L("clean.alert.permission.message", permissionFailures.count)
                    alert.alertStyle = .warning
                    alert.addButton(withTitle: L("clean.alert.permission.retry"))
                    alert.addButton(withTitle: L("uninstall.alert.confirm.cancel"))
                    return alert.runModal() == .alertFirstButtonReturn
                }

                if shouldRetry {
                    // Retry with admin privileges via osascript
                    let retryItems = permissionFailures.compactMap { failure -> JunkItem? in
                        itemsCopy.first { $0.path == failure.path }
                    }
                    let retryResult = JunkCleaner().cleanWithAdminPrivileges(retryItems)

                    // Merge results
                    let succeededPaths = Set(result.succeeded.map(\.path))
                    let newSucceeded = result.succeeded + retryResult.succeeded.filter { !succeededPaths.contains($0.path) }
                    let newFreed = result.freedBytes + retryResult.freedBytes
                    let remainingFailures = result.failures.filter { failure in
                        !permissionFailures.contains { $0.path == failure.path } ||
                        !retryResult.succeeded.contains { $0.path == failure.path }
                    }
                    finalResult = JunkCleanResult(
                        succeeded: newSucceeded,
                        failures: remainingFailures + retryResult.failures,
                        freedBytes: newFreed
                    )
                }
            }

            let scanner = JunkScanner()
            let refreshed = scanner.scan(category: categoryCopy)
            DispatchQueue.main.async {
                self?.isLoading = false
                self?.progressIndicator.stopAnimation(nil)
                self?.loadingOverlay.isHidden = true
                self?.selectedIndexes = []
                self?.itemsByCategory[categoryCopy] = refreshed
                self?.itemTableView.reloadData()
                self?.adjustColumnWidth(for: refreshed)
                self?.updateSelectAllCheckboxState()
                self?.updateMoveToTrashButtonVisibility()

                // Show failure alert if any items still failed
                if !finalResult.failures.isEmpty {
                    let alert = NSAlert()
                    alert.messageText = L("clean.alert.failed.title")
                    let details = finalResult.failures.prefix(5).map { "\($0.path): \($0.reason)" }.joined(separator: "\n")
                    let more = finalResult.failures.count > 5 ? "\n..." : ""
                    alert.informativeText = "\(details)\(more)"
                    alert.alertStyle = .warning
                    alert.addButton(withTitle: L("uninstall.alert.ok"))
                    alert.runModal()
                }

                self?.statusLabel.stringValue = L("clean.status.freed", Self.formatBytes(finalResult.freedBytes))
                // Notify that files were deleted
                NotificationCenter.default.post(name: .filesDeleted, object: nil)
            }
        }
    }

    private static func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    private func adjustColumnWidth(for items: [JunkItem]) {
        guard let column = itemTableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("item")) else { return }

        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize)
        ]

        var maxWidth: CGFloat = 100 // Minimum width

        for item in items {
            let text = "\(item.path) — \(Self.formatBytes(item.size))"
            let size = (text as NSString).size(withAttributes: attributes)
            // Add padding for checkbox and row margins
            let width = size.width + 40
            maxWidth = max(maxWidth, width)
        }

        column.width = maxWidth
    }
}

// MARK: - Table data source and delegate

extension CleanViewController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        guard let category = currentCategory else { return 0 }
        return itemsByCategory[category]?.count ?? 0
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let category = currentCategory,
              let items = itemsByCategory[category],
              row < items.count else {
            return nil
        }
        let item = items[row]

        let checkbox = NSButton(checkboxWithTitle: "", target: self, action: #selector(itemCheckboxToggled(_:)))
        checkbox.title = "\(item.path) — \(Self.formatBytes(item.size))"
        checkbox.tag = row
        checkbox.state = selectedIndexes.contains(row) ? .on : .off
        return checkbox
    }
}