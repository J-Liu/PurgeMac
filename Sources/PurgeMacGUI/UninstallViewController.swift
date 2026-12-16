// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit
import PurgeMacCore

/// App-uninstall section: lists installed apps, shows leftovers for the
/// selected app, and moves the app (plus chosen leftovers) to the Trash.
final class UninstallViewController: NSViewController {
    private let searchField = NSSearchField()
    private let refreshButton = NSButton()
    private let appTableView = NSTableView()
    private let leftoverTableView = NSTableView()
    private let detailLabel = NSTextField(labelWithString: L("uninstall.select.prompt"))
    private let statusLabel = NSTextField(labelWithString: "")
    private let uninstallButton = NSButton(title: L("uninstall.button.uninstall"), target: nil, action: nil)
    private let selectAllCheckbox = NSButton(checkboxWithTitle: L("uninstall.selectAll"), target: nil, action: nil)
    private let appProgressIndicator = NSProgressIndicator()
    private let appLoadingOverlay = NSView()
    private let leftoverProgressIndicator = NSProgressIndicator()
    private let leftoverLoadingOverlay = NSView()

    private var apps: [InstalledApp] = []
    private var filteredApps: [InstalledApp] = []
    private var selectedApp: InstalledApp?
    private var relatedItems: [AppRelatedItem] = []
    private var selectedRelatedIndexes: Set<Int> = []
    private var isLoadingApps = false
    private var isLoadingLeftovers = false

    override func loadView() {
        let root = NSView()

        appTableView.delegate = self
        appTableView.dataSource = self
        appTableView.allowsMultipleSelection = false
        appTableView.usesAlternatingRowBackgroundColors = true
        appTableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle

        let appColumns: [(String, String, CGFloat)] = [
            ("icon", L("uninstall.column.icon"), 40),
            ("name", L("uninstall.column.name"), 220),
            ("version", L("uninstall.column.version"), 90),
            ("bundleID", L("uninstall.column.bundleID"), 260),
        ]
        for (identifier, title, width) in appColumns {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(identifier))
            column.title = title
            column.width = width
            column.resizingMask = (identifier == "bundleID") ? .autoresizingMask : .userResizingMask
            appTableView.addTableColumn(column)
        }

        let appScroll = NSScrollView()
        appScroll.documentView = appTableView
        appScroll.hasVerticalScroller = true
        appScroll.hasHorizontalScroller = true

        // App loading overlay with semi-transparent background
        appLoadingOverlay.wantsLayer = true
        appLoadingOverlay.layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.7).cgColor
        appLoadingOverlay.isHidden = true
        appLoadingOverlay.translatesAutoresizingMaskIntoConstraints = false

        // Progress indicator inside overlay
        appProgressIndicator.style = .spinning
        appProgressIndicator.controlSize = .regular
        appProgressIndicator.translatesAutoresizingMaskIntoConstraints = false
        appLoadingOverlay.addSubview(appProgressIndicator)

        leftoverTableView.delegate = self
        leftoverTableView.dataSource = self
        leftoverTableView.usesAlternatingRowBackgroundColors = true
        let leftoverColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("leftover"))
        leftoverColumn.title = L("uninstall.leftover.title")
        leftoverColumn.width = 460
        leftoverColumn.resizingMask = .autoresizingMask
        leftoverTableView.addTableColumn(leftoverColumn)

        let leftoverScroll = NSScrollView()
        leftoverScroll.documentView = leftoverTableView
        leftoverScroll.hasVerticalScroller = true

        // Leftover loading overlay with semi-transparent background
        leftoverLoadingOverlay.wantsLayer = true
        leftoverLoadingOverlay.layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.7).cgColor
        leftoverLoadingOverlay.isHidden = true
        leftoverLoadingOverlay.translatesAutoresizingMaskIntoConstraints = false

        // Progress indicator inside overlay
        leftoverProgressIndicator.style = .spinning
        leftoverProgressIndicator.controlSize = .regular
        leftoverProgressIndicator.translatesAutoresizingMaskIntoConstraints = false
        leftoverLoadingOverlay.addSubview(leftoverProgressIndicator)

        // Select All checkbox for leftovers
        selectAllCheckbox.target = self
        selectAllCheckbox.action = #selector(selectAllLeftoversToggled)
        selectAllCheckbox.translatesAutoresizingMaskIntoConstraints = false
        selectAllCheckbox.isHidden = true

        let detailPanel = NSView()
        detailPanel.translatesAutoresizingMaskIntoConstraints = false

        detailLabel.maximumNumberOfLines = 0
        detailLabel.lineBreakMode = .byWordWrapping
        detailLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingMiddle
        statusLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        uninstallButton.target = self
        uninstallButton.action = #selector(uninstallClicked)
        uninstallButton.bezelStyle = .rounded
        uninstallButton.isHidden = true
        setUninstallButtonTitle()

        for subview in [detailLabel, selectAllCheckbox, leftoverScroll, leftoverLoadingOverlay, statusLabel, uninstallButton] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            detailPanel.addSubview(subview)
        }

        NSLayoutConstraint.activate([
            detailLabel.topAnchor.constraint(equalTo: detailPanel.topAnchor, constant: 12),
            detailLabel.leadingAnchor.constraint(equalTo: detailPanel.leadingAnchor, constant: 12),
            detailLabel.trailingAnchor.constraint(equalTo: detailPanel.trailingAnchor, constant: -12),

            selectAllCheckbox.topAnchor.constraint(equalTo: detailLabel.bottomAnchor, constant: 8),
            selectAllCheckbox.leadingAnchor.constraint(equalTo: detailPanel.leadingAnchor, constant: 12),

            uninstallButton.centerYAnchor.constraint(equalTo: selectAllCheckbox.centerYAnchor),
            uninstallButton.leadingAnchor.constraint(equalTo: selectAllCheckbox.trailingAnchor, constant: 12),
            uninstallButton.widthAnchor.constraint(equalToConstant: 96),

            leftoverScroll.topAnchor.constraint(equalTo: selectAllCheckbox.bottomAnchor, constant: 8),
            leftoverScroll.leadingAnchor.constraint(equalTo: detailPanel.leadingAnchor, constant: 12),
            leftoverScroll.trailingAnchor.constraint(equalTo: detailPanel.trailingAnchor, constant: -12),
            leftoverScroll.bottomAnchor.constraint(equalTo: statusLabel.topAnchor, constant: -12),

            leftoverLoadingOverlay.topAnchor.constraint(equalTo: leftoverScroll.topAnchor),
            leftoverLoadingOverlay.leadingAnchor.constraint(equalTo: leftoverScroll.leadingAnchor),
            leftoverLoadingOverlay.trailingAnchor.constraint(equalTo: leftoverScroll.trailingAnchor),
            leftoverLoadingOverlay.bottomAnchor.constraint(equalTo: leftoverScroll.bottomAnchor),

            leftoverProgressIndicator.centerXAnchor.constraint(equalTo: leftoverLoadingOverlay.centerXAnchor),
            leftoverProgressIndicator.centerYAnchor.constraint(equalTo: leftoverLoadingOverlay.centerYAnchor),

            statusLabel.leadingAnchor.constraint(equalTo: detailPanel.leadingAnchor, constant: 12),
            statusLabel.trailingAnchor.constraint(equalTo: detailPanel.trailingAnchor, constant: -12),
            statusLabel.bottomAnchor.constraint(equalTo: detailPanel.bottomAnchor, constant: -12),
        ])

        searchField.delegate = self
        searchField.placeholderString = L("uninstall.search.placeholder")

        // Refresh button with SF Symbol
        refreshButton.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: L("clean.button.refresh"))
        refreshButton.bezelStyle = .smallSquare
        refreshButton.isBordered = false
        refreshButton.target = self
        refreshButton.action = #selector(refreshAppsAsync)
        refreshButton.toolTip = L("clean.button.refresh.tooltip")

        for subview in [searchField, refreshButton, appScroll, appLoadingOverlay, detailPanel] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(subview)
        }

        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
            searchField.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            searchField.trailingAnchor.constraint(equalTo: refreshButton.leadingAnchor, constant: -8),
            searchField.heightAnchor.constraint(equalToConstant: 30),

            refreshButton.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),
            refreshButton.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            refreshButton.widthAnchor.constraint(equalToConstant: 28),
            refreshButton.heightAnchor.constraint(equalToConstant: 24),

            appScroll.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 12),
            appScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            appScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            appScroll.bottomAnchor.constraint(equalTo: detailPanel.topAnchor, constant: -12),

            appLoadingOverlay.topAnchor.constraint(equalTo: appScroll.topAnchor),
            appLoadingOverlay.leadingAnchor.constraint(equalTo: appScroll.leadingAnchor),
            appLoadingOverlay.trailingAnchor.constraint(equalTo: appScroll.trailingAnchor),
            appLoadingOverlay.bottomAnchor.constraint(equalTo: appScroll.bottomAnchor),

            appProgressIndicator.centerXAnchor.constraint(equalTo: appLoadingOverlay.centerXAnchor),
            appProgressIndicator.centerYAnchor.constraint(equalTo: appLoadingOverlay.centerYAnchor),

            detailPanel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            detailPanel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            detailPanel.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12),
            detailPanel.heightAnchor.constraint(equalToConstant: 260),
        ])

        view = root
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        refreshAppsAsync()

        // Listen for language changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(languageDidChange),
            name: .languageChanged,
            object: nil
        )
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        // Set up keyboard shortcuts
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }

            // Cmd+R to refresh
            if event.modifierFlags.contains(.command) && event.keyCode == 15 { // R key
                if self.view.window?.firstResponder != nil {
                    self.refreshAppsAsync()
                    return nil
                }
            }

            // Esc to stop loading
            if event.keyCode == 53 { // Esc key
                if self.isLoadingApps || self.isLoadingLeftovers {
                    self.stopLoading()
                    return nil
                }
            }

            return event
        }
    }

    private func stopLoading() {
        if isLoadingApps {
            isLoadingApps = false
            appProgressIndicator.stopAnimation(nil)
            appLoadingOverlay.isHidden = true
        }
        if isLoadingLeftovers {
            isLoadingLeftovers = false
            leftoverProgressIndicator.stopAnimation(nil)
            leftoverLoadingOverlay.isHidden = true
        }
    }

    @objc private func languageDidChange() {
        reloadData()
    }

    func reloadData() {
        // Update search placeholder
        searchField.placeholderString = L("uninstall.search.placeholder")
        // Update refresh button tooltip
        refreshButton.toolTip = L("clean.button.refresh.tooltip")
        // Update column titles
        if let iconColumn = appTableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("icon")) {
            iconColumn.title = L("uninstall.column.icon")
        }
        if let nameColumn = appTableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("name")) {
            nameColumn.title = L("uninstall.column.name")
        }
        if let versionColumn = appTableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("version")) {
            versionColumn.title = L("uninstall.column.version")
        }
        if let bundleIDColumn = appTableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("bundleID")) {
            bundleIDColumn.title = L("uninstall.column.bundleID")
        }
        if let leftoverColumn = leftoverTableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("leftover")) {
            leftoverColumn.title = L("uninstall.leftover.title")
        }
        // Update button title
        setUninstallButtonTitle()
        selectAllCheckbox.title = L("uninstall.selectAll")
        // Ensure button visibility is correct
        updateUninstallButtonVisibility()
        // Refresh detail label if no app selected
        if selectedApp == nil && !isLoadingLeftovers {
            detailLabel.stringValue = L("uninstall.select.prompt")
        }
        // Reload tables
        appTableView.reloadData()
        leftoverTableView.reloadData()
    }

    // MARK: - Async Data Loading

    @objc func refreshAppsAsync() {
        isLoadingApps = true
        appLoadingOverlay.isHidden = false
        appProgressIndicator.startAnimation(nil)
        appTableView.isHidden = false
        apps = []
        filteredApps = []
        appTableView.reloadData()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let scannedApps = AppScanner().scan()
            DispatchQueue.main.async {
                self?.isLoadingApps = false
                self?.appProgressIndicator.stopAnimation(nil)
                self?.appLoadingOverlay.isHidden = true
                self?.apps = scannedApps
                self?.filterApps()
            }
        }
    }

    private func selectAppAsync(_ app: InstalledApp?) {
        selectedApp = app
        guard let app else {
            clearSelection()
            return
        }

        // Show loading state
        isLoadingLeftovers = true
        leftoverLoadingOverlay.isHidden = false
        leftoverProgressIndicator.startAnimation(nil)
        leftoverTableView.isHidden = false
        selectAllCheckbox.isHidden = true
        uninstallButton.isHidden = true
        detailLabel.stringValue = "\(app.name) — v\(app.version)\n\(app.path)"
        statusLabel.stringValue = L("uninstall.scanning.leftovers")
        relatedItems = []
        selectedRelatedIndexes.removeAll()
        leftoverTableView.reloadData()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let scannedItems = AppRelatedScanner().scan(bundleID: app.bundleID, appName: app.name, appPath: app.path)
            DispatchQueue.main.async {
                guard let self = self, self.selectedApp?.bundleID == app.bundleID else { return }
                self.isLoadingLeftovers = false
                self.leftoverProgressIndicator.stopAnimation(nil)
                self.leftoverLoadingOverlay.isHidden = true
                self.relatedItems = scannedItems
                let totalSize = AppRelatedScanner.totalSize(of: scannedItems)
                let sizeStr = Self.formatBytes(totalSize)
                self.detailLabel.stringValue = "\(app.name) — v\(app.version)\n\(app.path) — \(sizeStr)"
                self.statusLabel.stringValue = scannedItems.isEmpty
                    ? L("uninstall.leftover.none")
                    : L("uninstall.leftover.count", scannedItems.count)
                self.selectAllCheckbox.isHidden = scannedItems.isEmpty
                self.updateSelectAllCheckboxState()
                self.updateUninstallButtonVisibility()
                self.leftoverTableView.reloadData()
            }
        }
    }

    // MARK: - Data

    private func filterApps() {
        let query = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty {
            filteredApps = apps
        } else {
            let lowerQuery = query.lowercased()
            filteredApps = apps.filter {
                $0.name.lowercased().contains(lowerQuery) || $0.bundleID.lowercased().contains(lowerQuery)
            }
        }
        appTableView.reloadData()
        if selectedApp == nil {
            clearSelection()
        }
    }

    private func clearSelection() {
        selectedApp = nil
        relatedItems = []
        selectedRelatedIndexes.removeAll()
        detailLabel.stringValue = L("uninstall.select.prompt")
        statusLabel.stringValue = ""
        selectAllCheckbox.isHidden = true
        uninstallButton.isHidden = true
        leftoverTableView.reloadData()
        updateSelectAllCheckboxState()
    }

    // MARK: - Actions

    @objc private func uninstallClicked() {
        guard let app = selectedApp else {
            let alert = NSAlert()
            alert.messageText = L("uninstall.alert.noApp.title")
            alert.informativeText = L("uninstall.alert.noApp.message")
            alert.alertStyle = .informational
            alert.addButton(withTitle: L("uninstall.alert.ok"))
            alert.runModal()
            return
        }

        let itemsToClean = relatedItems.enumerated()
            .filter { selectedRelatedIndexes.contains($0.offset) }
            .map(\.element)

        // Check if the app bundle itself is selected for deletion
        let appBundleSelected = itemsToClean.contains { $0.path == app.path }

        // If nothing is selected, show a message
        if itemsToClean.isEmpty {
            let alert = NSAlert()
            alert.messageText = L("uninstall.alert.noSelection.title")
            alert.informativeText = L("uninstall.alert.noSelection.message")
            alert.alertStyle = .informational
            alert.addButton(withTitle: L("uninstall.alert.ok"))
            alert.runModal()
            return
        }

        let alert = NSAlert()
        if appBundleSelected {
            alert.messageText = L("uninstall.alert.confirm.title", app.name)
        } else {
            alert.messageText = L("uninstall.alert.cleanLeftovers.title", app.name)
        }
        let itemCount = itemsToClean.count
        let informative = L("uninstall.alert.confirm.moveItems", itemCount)
        alert.informativeText = informative
        alert.alertStyle = .warning
        alert.addButton(withTitle: L("uninstall.alert.confirm.uninstall"))
        alert.addButton(withTitle: L("uninstall.alert.confirm.cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let appCopy = app
        let itemsCopy = itemsToClean

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let cleanResult = AppRelatedCleaner().clean(itemsCopy)

            DispatchQueue.main.async {
                guard let self = self else { return }

                // Check for permission errors
                let permissionFailures = cleanResult.failures.filter { failure in
                    failure.reason.lowercased().contains("permission") ||
                    failure.reason.lowercased().contains("access")
                }

                // If there are permission errors, offer admin delete
                if !permissionFailures.isEmpty {
                    let failedItems = itemsCopy.filter { item in
                        cleanResult.failures.contains { $0.path == item.path }
                    }

                    let alert = NSAlert()
                    alert.messageText = L("uninstall.alert.permission.title")
                    alert.informativeText = L("uninstall.alert.permission.message", permissionFailures.count)
                    alert.alertStyle = .warning
                    alert.addButton(withTitle: L("uninstall.alert.permission.retry"))
                    alert.addButton(withTitle: L("uninstall.alert.permission.skip"))

                    if alert.runModal() == .alertFirstButtonReturn {
                        // Retry with admin privileges
                        DispatchQueue.global(qos: .userInitiated).async {
                            let adminResult = AppRelatedCleaner().cleanWithAdminPrivileges(failedItems)

                            DispatchQueue.main.async {
                                // Show failure details if any items still failed
                                if !adminResult.failures.isEmpty {
                                    let failureDetails = adminResult.failures.prefix(5).map { "\($0.path)\n\($0.reason)" }.joined(separator: "\n\n")
                                    let more = adminResult.failures.count > 5 ? "\n\n..." : ""
                                    
                                    let alert = NSAlert()
                                    alert.messageText = L("uninstall.alert.failed.title")
                                    alert.informativeText = failureDetails + more
                                    alert.alertStyle = .warning
                                    alert.addButton(withTitle: L("uninstall.alert.ok"))
                                    alert.runModal()
                                }
                                
                                let totalFreed = cleanResult.freedBytes + adminResult.freedBytes
                                var message = L("uninstall.result.movedItems", totalFreed > 0 ? Self.formatBytes(totalFreed) : "0 B")
                                if appBundleSelected {
                                    message = L("uninstall.result.moved", appCopy.name)
                                    message += "\n" + L("uninstall.result.freed", Self.formatBytes(totalFreed))
                                }
                                if !adminResult.failures.isEmpty {
                                    message += "\n" + L("uninstall.result.partial", adminResult.failures.count)
                                }
                                self.statusLabel.stringValue = message
                                self.selectedApp = nil
                                self.refreshAppsAsync()
                                NotificationCenter.default.post(name: .filesDeleted, object: nil)
                            }
                        }
                        return
                    }
                }

                // Normal completion
                var message = L("uninstall.result.movedItems", cleanResult.freedBytes > 0 ? Self.formatBytes(cleanResult.freedBytes) : "0 B")
                if appBundleSelected {
                    message = L("uninstall.result.moved", appCopy.name)
                    message += "\n" + L("uninstall.result.freed", Self.formatBytes(cleanResult.freedBytes))
                }
                if !cleanResult.failures.isEmpty {
                    message += "\n" + L("uninstall.result.partial", cleanResult.failures.count)
                }
                self.statusLabel.stringValue = message
                self.selectedApp = nil
                self.refreshAppsAsync()
                // Notify that files were deleted
                NotificationCenter.default.post(name: .filesDeleted, object: nil)
            }
        }
    }

    @objc private func leftoverCheckboxToggled(_ sender: NSButton) {
        if sender.state == .on {
            selectedRelatedIndexes.insert(sender.tag)
        } else {
            selectedRelatedIndexes.remove(sender.tag)
        }
        updateSelectAllCheckboxState()
        updateUninstallButtonVisibility()
    }

    @objc private func selectAllLeftoversToggled(_ sender: NSButton) {
        if sender.state == .on {
            for i in 0..<relatedItems.count {
                selectedRelatedIndexes.insert(i)
            }
        } else {
            selectedRelatedIndexes.removeAll()
        }
        leftoverTableView.reloadData()
        updateUninstallButtonVisibility()
    }

    private func updateSelectAllCheckboxState() {
        if relatedItems.isEmpty {
            selectAllCheckbox.state = .off
            selectAllCheckbox.isEnabled = false
        } else if selectedRelatedIndexes.count == relatedItems.count {
            selectAllCheckbox.state = .on
            selectAllCheckbox.isEnabled = true
        } else if selectedRelatedIndexes.isEmpty {
            selectAllCheckbox.state = .off
            selectAllCheckbox.isEnabled = true
        } else {
            selectAllCheckbox.state = .mixed
            selectAllCheckbox.isEnabled = true
        }
    }

    private func setUninstallButtonTitle() {
        let title = L("uninstall.button.uninstall")
        let attrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor.systemRed
        ]
        uninstallButton.attributedTitle = NSAttributedString(string: title, attributes: attrs)
    }

    private func updateUninstallButtonVisibility() {
        // Show uninstall button only when at least one related file is selected
        uninstallButton.isHidden = selectedRelatedIndexes.isEmpty
    }

    private static func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

// MARK: - Table data source and delegate

extension UninstallViewController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        if tableView === appTableView {
            return filteredApps.count
        }
        return relatedItems.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        if tableView === appTableView {
            return appCellView(for: tableColumn, row: row)
        }
        return leftoverCellView(row: row)
    }

    private func appCellView(for tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let tableColumn else { return nil }
        let app = filteredApps[row]
        let isRunning = isAppRunning(app)
        let identifier = tableColumn.identifier

        if identifier.rawValue == "icon" {
            let cell = NSTableCellView()
            let imageView = NSImageView()
            imageView.translatesAutoresizingMaskIntoConstraints = false
            imageView.imageScaling = .scaleProportionallyUpOrDown
            imageView.image = NSWorkspace.shared.icon(forFile: app.path)
            if isRunning {
                imageView.contentTintColor = .disabledControlTextColor
            }
            cell.addSubview(imageView)
            NSLayoutConstraint.activate([
                imageView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                imageView.widthAnchor.constraint(equalToConstant: 24),
                imageView.heightAnchor.constraint(equalToConstant: 24),
            ])
            return cell
        }

        let cell = NSTableCellView()
        let textField = NSTextField(labelWithString: "")
        textField.translatesAutoresizingMaskIntoConstraints = false
        textField.lineBreakMode = .byTruncatingTail
        textField.textColor = isRunning ? .disabledControlTextColor : .controlTextColor
        cell.addSubview(textField)
        cell.textField = textField
        NSLayoutConstraint.activate([
            textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])

        switch identifier.rawValue {
        case "name": textField.stringValue = app.name
        case "version": textField.stringValue = app.version
        case "bundleID": textField.stringValue = app.bundleID
        default: textField.stringValue = ""
        }
        return cell
    }

    private func leftoverCellView(row: Int) -> NSView? {
        guard row < relatedItems.count else { return nil }
        let item = relatedItems[row]
        let checkbox = NSButton(checkboxWithTitle: "", target: self, action: #selector(leftoverCheckboxToggled))
        checkbox.title = "[\(item.category.rawValue)] \(item.path) — \(Self.formatBytes(item.size))"
        checkbox.tag = row
        checkbox.state = selectedRelatedIndexes.contains(row) ? .on : .off
        return checkbox
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let tableView = notification.object as? NSTableView, tableView === appTableView else { return }
        let row = appTableView.selectedRow
        guard row >= 0, row < filteredApps.count else {
            selectAppAsync(nil)
            return
        }
        let app = filteredApps[row]
        
        // Check if app is running
        if isAppRunning(app) {
            // Deselect and show message
            appTableView.deselectAll(nil)
            let alert = NSAlert()
            alert.messageText = L("uninstall.alert.running.title")
            alert.informativeText = L("uninstall.alert.running.message", app.name)
            alert.alertStyle = .warning
            alert.addButton(withTitle: L("uninstall.alert.ok"))
            alert.runModal()
            return
        }
        
        selectAppAsync(app)
    }
    
    private func isAppRunning(_ app: InstalledApp) -> Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).first != nil
    }
}

// MARK: - Search field

extension UninstallViewController: NSSearchFieldDelegate {
    func controlTextDidChange(_ obj: Notification) {
        filterApps()
    }
}
