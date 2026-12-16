// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit
import Sparkle
import PurgeMacCore

/// Settings window with tabs for General, Large Files, and About.
final class SettingsWindow: NSWindow {

    private var tabView: NSTabView!
    private var generalTab: NSView!
    private var largeFilesTab: NSView!
    private var aboutTab: NSView!
    private var languagePopup: NSPopUpButton!
    private var scanDirsTableView: NSTableView!
    private var excludedDirsTableView: NSTableView!
    private var scanDirs: [String] = []
    private var excludedDirs: [String] = []

    // Layout constants
    private let labelWidth: CGFloat = 120
    private let controlWidth: CGFloat = 200
    private let rowSpacing: CGFloat = 16

    init() {
        // Register defaults
        UserDefaults.standard.register(defaults: [
            "settings.largeFileThresholdMB": 100,
            "settings.oldFileMonths": 12,
            "settings.oldFileMinSizeMB": 10,
            "settings.largeFileScanDirs": ["~/Downloads", "~/Documents", "~/Desktop"],
            "settings.largeFileExcludedDirs": []
        ])

        let screenFrame = NSScreen.main?.visibleFrame ?? .zero
        let width: CGFloat = 550
        let height: CGFloat = 500
        let x = screenFrame.midX - width / 2
        let y = screenFrame.midY - height / 2
        let frame = NSRect(x: x, y: y, width: width, height: height)

        super.init(
            contentRect: frame,
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )

        self.title = L("settings.title")
        self.isReleasedWhenClosed = false
        self.minSize = NSSize(width: 450, height: 350)

        setupUI()
        setupKeyHandlers()
    }

    private func setupUI() {
        tabView = NSTabView(frame: contentView!.bounds.insetBy(dx: 10, dy: 10))
        tabView.autoresizingMask = [.width, .height]

        recreateTabs()

        contentView?.addSubview(tabView)

        // Listen for language changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(languageDidChange),
            name: .languageChanged,
            object: nil
        )
    }

    private func recreateTabs() {
        // Remove existing tabs
        while let tab = tabView.tabViewItems.first {
            tabView.removeTabViewItem(tab)
        }

        generalTab = createGeneralTab()
        let generalItem = NSTabViewItem(identifier: "general")
        generalItem.label = L("settings.tab.general")
        generalItem.view = generalTab
        tabView.addTabViewItem(generalItem)

        largeFilesTab = createLargeFilesTab()
        let largeFilesItem = NSTabViewItem(identifier: "largeFiles")
        largeFilesItem.label = L("settings.tab.largeFiles")
        largeFilesItem.view = largeFilesTab
        tabView.addTabViewItem(largeFilesItem)

        aboutTab = createAboutTab()
        let aboutItem = NSTabViewItem(identifier: "about")
        aboutItem.label = L("settings.tab.about")
        aboutItem.view = aboutTab
        tabView.addTabViewItem(aboutItem)

        // Update window title
        self.title = L("settings.title")
    }

    @objc private func languageDidChange() {
        recreateTabs()
    }

    // MARK: - Layout Helpers

    private func wrapInTopAlignedContainer(_ stack: NSStackView) -> NSView {
        let container = NSView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor)
        ])
        return container
    }

    private func makeRow(label: String, control: NSView) -> NSStackView {
        let labelField = NSTextField(labelWithString: label)
        labelField.alignment = .right
        labelField.translatesAutoresizingMaskIntoConstraints = false
        labelField.widthAnchor.constraint(equalToConstant: labelWidth).isActive = true

        control.translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView(views: [labelField, control])
        row.orientation = .horizontal
        row.spacing = 12
        row.alignment = .centerY
        return row
    }

    private func makeVerticalStack() -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = rowSpacing
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        return stack
    }

    // MARK: - General Tab

    private func createGeneralTab() -> NSView {
        let stack = makeVerticalStack()

        // Row: Theme
        let themePopup = NSPopUpButton()
        let themes: [(key: String, value: Int)] = [
            ("settings.theme.system", 0),
            ("settings.theme.light", 1),
            ("settings.theme.dark", 2)
        ]
        for theme in themes {
            themePopup.addItem(withTitle: L(theme.key))
            themePopup.lastItem?.representedObject = theme.value
        }
        let savedTheme = UserDefaults.standard.integer(forKey: "settings.theme")
        themePopup.selectItem(at: savedTheme)
        themePopup.target = self
        themePopup.action = #selector(themeChanged(_:))
        themePopup.widthAnchor.constraint(equalToConstant: controlWidth).isActive = true
        stack.addArrangedSubview(makeRow(label: L("settings.theme"), control: themePopup))

        // Row: Language
        languagePopup = NSPopUpButton()
        for language in AppLanguage.allCases {
            languagePopup.addItem(withTitle: language.displayName)
            languagePopup.lastItem?.representedObject = language
        }
        let current = LocalizationManager.shared.currentLanguage
        if let index = AppLanguage.allCases.firstIndex(of: current) {
            languagePopup.selectItem(at: index)
        }
        languagePopup.target = self
        languagePopup.action = #selector(languageChanged(_:))
        languagePopup.widthAnchor.constraint(equalToConstant: controlWidth).isActive = true
        stack.addArrangedSubview(makeRow(label: L("settings.language"), control: languagePopup))

        // Row: Quit on close
        let quitOnCloseCheckbox = NSButton(checkboxWithTitle: L("settings.quitOnClose.checkbox"), target: self, action: #selector(quitOnCloseChanged(_:)))
        quitOnCloseCheckbox.state = UserDefaults.standard.bool(forKey: "settings.quitOnClose") ? .on : .off
        stack.addArrangedSubview(makeRow(label: L("settings.quitOnClose"), control: quitOnCloseCheckbox))

        // Row: Update check frequency
        let updateCheckPopup = NSPopUpButton()
        let frequencies: [(key: String, interval: TimeInterval)] = [
            ("settings.updateCheck.atStartup", 0),
            ("settings.updateCheck.daily", 86400),
            ("settings.updateCheck.weekly", 604800),
            ("settings.updateCheck.monthly", 2592000),
            ("settings.updateCheck.never", -1)
        ]
        for freq in frequencies {
            updateCheckPopup.addItem(withTitle: L(freq.key))
            updateCheckPopup.lastItem?.representedObject = freq.interval
        }
        // Select current value
        let savedInterval = UserDefaults.standard.double(forKey: "settings.updateCheckInterval")
        let selectedIndex: Int
        if savedInterval < 0 {
            selectedIndex = 4  // Never
        } else if savedInterval == 0 {
            selectedIndex = 0  // At startup
        } else if savedInterval <= 86400 {
            selectedIndex = 1  // Daily
        } else if savedInterval <= 604800 {
            selectedIndex = 2  // Weekly
        } else {
            selectedIndex = 3  // Monthly
        }
        updateCheckPopup.selectItem(at: selectedIndex)
        updateCheckPopup.target = self
        updateCheckPopup.action = #selector(updateCheckFrequencyChanged(_:))
        updateCheckPopup.widthAnchor.constraint(equalToConstant: controlWidth).isActive = true

        let checkNowButton = NSButton(title: L("settings.updateCheck.now"), target: self, action: #selector(checkForUpdatesNow))
        let updateCheckRow = NSStackView(views: [updateCheckPopup, checkNowButton])
        updateCheckRow.orientation = .horizontal
        updateCheckRow.spacing = 8
        stack.addArrangedSubview(makeRow(label: L("settings.updateCheck"), control: updateCheckRow))

        // Row: Uninstall
        let uninstallButton = NSButton(title: L("menu.uninstall"), target: self, action: #selector(uninstallSelf))
        let attrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor.systemRed
        ]
        uninstallButton.attributedTitle = NSAttributedString(string: L("menu.uninstall"), attributes: attrs)
        stack.addArrangedSubview(makeRow(label: "", control: uninstallButton))

        // Section: Log
        let logLabel = NSTextField(labelWithString: L("settings.log"))
        logLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        stack.addArrangedSubview(logLabel)

        // Row: Enable Log
        let logEnabledCheckbox = NSButton(checkboxWithTitle: L("settings.log.enable"), target: self, action: #selector(logEnabledChanged(_:)))
        logEnabledCheckbox.state = LogSettings.shared.logEnabled ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: logEnabledCheckbox))

        // Row: Log Path
        let logPathField = NSTextField()
        logPathField.stringValue = LogSettings.shared.logPath
        logPathField.isEditable = false
        logPathField.isBezeled = true
        logPathField.bezelStyle = .roundedBezel
        logPathField.widthAnchor.constraint(equalToConstant: 350).isActive = true
        stack.addArrangedSubview(makeRow(label: L("settings.log.path"), control: logPathField))

        // Row: Clear Log
        let clearLogButton = NSButton(title: L("settings.log.clear"), target: self, action: #selector(clearLogClicked))
        clearLogButton.bezelStyle = .rounded
        stack.addArrangedSubview(makeRow(label: "", control: clearLogButton))

        return wrapInTopAlignedContainer(stack)
    }

    // MARK: - Large Files Tab

    private func createLargeFilesTab() -> NSView {
        let stack = makeVerticalStack()

        // Large file threshold
        let largeFileThresholdField = NSTextField()
        largeFileThresholdField.placeholderString = "100"
        largeFileThresholdField.stringValue = String(UserDefaults.standard.integer(forKey: "settings.largeFileThresholdMB"))
        largeFileThresholdField.target = self
        largeFileThresholdField.action = #selector(largeFileThresholdChanged(_:))
        largeFileThresholdField.widthAnchor.constraint(equalToConstant: 80).isActive = true

        let mbLabel = NSTextField(labelWithString: "MB")
        let thresholdRow = NSStackView(views: [largeFileThresholdField, mbLabel])
        thresholdRow.orientation = .horizontal
        thresholdRow.spacing = 4
        stack.addArrangedSubview(makeRow(label: L("settings.largeFiles.threshold"), control: thresholdRow))

        // Old file months with minimum size
        let oldFileMonthsField = NSTextField()
        oldFileMonthsField.placeholderString = "12"
        oldFileMonthsField.stringValue = String(UserDefaults.standard.integer(forKey: "settings.oldFileMonths"))
        oldFileMonthsField.target = self
        oldFileMonthsField.action = #selector(oldFileMonthsChanged(_:))
        oldFileMonthsField.widthAnchor.constraint(equalToConstant: 60).isActive = true

        let monthsLabel = NSTextField(labelWithString: L("settings.largeFiles.months"))
        
        // Old file minimum size on same line
        let oldFileMinSizeField = NSTextField()
        oldFileMinSizeField.placeholderString = "10"
        oldFileMinSizeField.stringValue = String(UserDefaults.standard.integer(forKey: "settings.oldFileMinSizeMB"))
        oldFileMinSizeField.target = self
        oldFileMinSizeField.action = #selector(oldFileMinSizeChanged(_:))
        oldFileMinSizeField.widthAnchor.constraint(equalToConstant: 60).isActive = true

        let minMbLabel = NSTextField(labelWithString: L("settings.largeFiles.oldMinSize"))
        
        let monthsRow = NSStackView(views: [oldFileMonthsField, monthsLabel, oldFileMinSizeField, minMbLabel])
        monthsRow.orientation = .horizontal
        monthsRow.spacing = 4
        stack.addArrangedSubview(makeRow(label: L("settings.largeFiles.oldFiles"), control: monthsRow))

        // Scan directories section
        let scanDirsLabel = NSTextField(labelWithString: L("settings.largeFiles.scanDirs"))
        scanDirsLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        stack.addArrangedSubview(scanDirsLabel)

        // Load scan dirs
        scanDirs = UserDefaults.standard.stringArray(forKey: "settings.largeFileScanDirs") ?? ["~/Downloads", "~/Documents", "~/Desktop"]

        // Scan directories table
        scanDirsTableView = NSTableView()
        scanDirsTableView.delegate = self
        scanDirsTableView.dataSource = self
        scanDirsTableView.usesAlternatingRowBackgroundColors = true
        scanDirsTableView.headerView = nil
        let scanDirColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("path"))
        scanDirColumn.title = ""
        scanDirColumn.width = 500
        scanDirColumn.resizingMask = .autoresizingMask
        scanDirsTableView.addTableColumn(scanDirColumn)

        let scanScroll = NSScrollView()
        scanScroll.documentView = scanDirsTableView
        scanScroll.hasVerticalScroller = true
        scanScroll.translatesAutoresizingMaskIntoConstraints = false
        scanScroll.heightAnchor.constraint(equalToConstant: 100).isActive = true
        scanScroll.widthAnchor.constraint(equalToConstant: 500).isActive = true

        // Add/Remove buttons for scan dirs
        let addScanDirButton = NSButton(title: L("settings.button.add"), target: self, action: #selector(addScanDirClicked))
        addScanDirButton.bezelStyle = .rounded
        let removeScanDirButton = NSButton(title: L("settings.button.remove"), target: self, action: #selector(removeScanDirClicked))
        removeScanDirButton.bezelStyle = .rounded
        let scanButtonsRow = NSStackView(views: [addScanDirButton, removeScanDirButton])
        scanButtonsRow.orientation = .horizontal
        scanButtonsRow.spacing = 8

        let scanDirsContainer = NSStackView(views: [scanScroll, scanButtonsRow])
        scanDirsContainer.orientation = .vertical
        scanDirsContainer.spacing = 8
        scanDirsContainer.alignment = .leading
        stack.addArrangedSubview(scanDirsContainer)

        // Excluded directories section
        let excludedLabel = NSTextField(labelWithString: L("settings.largeFiles.excludedDirs"))
        excludedLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        stack.addArrangedSubview(excludedLabel)

        // Load excluded dirs
        excludedDirs = UserDefaults.standard.stringArray(forKey: "settings.largeFileExcludedDirs") ?? []

        // Excluded directories table
        excludedDirsTableView = NSTableView()
        excludedDirsTableView.delegate = self
        excludedDirsTableView.dataSource = self
        excludedDirsTableView.usesAlternatingRowBackgroundColors = true
        excludedDirsTableView.headerView = nil
        let excludedDirColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("path"))
        excludedDirColumn.title = ""
        excludedDirColumn.width = 500
        excludedDirColumn.resizingMask = .autoresizingMask
        excludedDirsTableView.addTableColumn(excludedDirColumn)

        let excludedScroll = NSScrollView()
        excludedScroll.documentView = excludedDirsTableView
        excludedScroll.hasVerticalScroller = true
        excludedScroll.translatesAutoresizingMaskIntoConstraints = false
        excludedScroll.heightAnchor.constraint(equalToConstant: 100).isActive = true
        excludedScroll.widthAnchor.constraint(equalToConstant: 500).isActive = true

        // Add/Remove buttons for excluded dirs
        let addExcludedDirButton = NSButton(title: L("settings.button.add"), target: self, action: #selector(addExcludedDirClicked))
        addExcludedDirButton.bezelStyle = .rounded
        let removeExcludedDirButton = NSButton(title: L("settings.button.remove"), target: self, action: #selector(removeExcludedDirClicked))
        removeExcludedDirButton.bezelStyle = .rounded
        let excludedButtonsRow = NSStackView(views: [addExcludedDirButton, removeExcludedDirButton])
        excludedButtonsRow.orientation = .horizontal
        excludedButtonsRow.spacing = 8

        let excludedDirsContainer = NSStackView(views: [excludedScroll, excludedButtonsRow])
        excludedDirsContainer.orientation = .vertical
        excludedDirsContainer.spacing = 8
        excludedDirsContainer.alignment = .leading
        stack.addArrangedSubview(excludedDirsContainer)

        return wrapInTopAlignedContainer(stack)
    }

    // MARK: - About Tab

    private func createAboutTab() -> NSView {
        let container = NSView()

        let appIcon = NSImageView()
        if let icnsPath = Bundle.main.path(forResource: "PurgeMac", ofType: "icns"),
           let image = NSImage(contentsOfFile: icnsPath) {
            appIcon.image = image
        } else if let image = NSImage(named: "NSApplicationIcon") {
            appIcon.image = image
        } else {
            appIcon.image = NSImage(systemSymbolName: "trash", accessibilityDescription: nil)
            appIcon.contentTintColor = .controlAccentColor
        }
        appIcon.translatesAutoresizingMaskIntoConstraints = false
        appIcon.widthAnchor.constraint(equalToConstant: 80).isActive = true
        appIcon.heightAnchor.constraint(equalToConstant: 80).isActive = true
        container.addSubview(appIcon)

        let nameLabel = NSTextField(labelWithString: "PurgeMac")
        nameLabel.font = .systemFont(ofSize: 22, weight: .semibold)
        nameLabel.alignment = .center
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(nameLabel)

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let versionLabel = NSTextField(labelWithString: "\(L("settings.about.version")) \(version)")
        versionLabel.alignment = .center
        versionLabel.textColor = .secondaryLabelColor
        versionLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(versionLabel)

        let copyrightLabel = NSTextField(labelWithString: L("settings.about.copyright"))
        copyrightLabel.alignment = .center
        copyrightLabel.textColor = .secondaryLabelColor
        copyrightLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(copyrightLabel)

        let githubButton = NSButton(title: "github.com/J-Liu/PurgeMac", target: self, action: #selector(openGitHub))
        githubButton.bezelStyle = .rounded
        githubButton.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(githubButton)

        let checkUpdatesButton = NSButton(title: L("menu.checkForUpdates"), target: self, action: #selector(checkForUpdatesNow))
        checkUpdatesButton.bezelStyle = .rounded
        checkUpdatesButton.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(checkUpdatesButton)

        let licenseButton = NSButton(title: L("settings.about.license"), target: self, action: #selector(showLicense))
        licenseButton.bezelStyle = .rounded
        licenseButton.translatesAutoresizingMaskIntoConstraints = false

        let noticeButton = NSButton(title: L("settings.about.notice"), target: self, action: #selector(showNotice))
        noticeButton.bezelStyle = .rounded
        noticeButton.translatesAutoresizingMaskIntoConstraints = false

        let buttonRow = NSStackView(views: [licenseButton, noticeButton])
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 16
        buttonRow.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(buttonRow)

        NSLayoutConstraint.activate([
            appIcon.topAnchor.constraint(equalTo: container.topAnchor, constant: 40),
            appIcon.centerXAnchor.constraint(equalTo: container.centerXAnchor),

            nameLabel.topAnchor.constraint(equalTo: appIcon.bottomAnchor, constant: 16),
            nameLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),

            versionLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 8),
            versionLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),

            copyrightLabel.topAnchor.constraint(equalTo: versionLabel.bottomAnchor, constant: 8),
            copyrightLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),

            githubButton.topAnchor.constraint(equalTo: copyrightLabel.bottomAnchor, constant: 24),
            githubButton.centerXAnchor.constraint(equalTo: container.centerXAnchor),

            checkUpdatesButton.topAnchor.constraint(equalTo: githubButton.bottomAnchor, constant: 12),
            checkUpdatesButton.centerXAnchor.constraint(equalTo: container.centerXAnchor),

            buttonRow.topAnchor.constraint(equalTo: checkUpdatesButton.bottomAnchor, constant: 12),
            buttonRow.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            buttonRow.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor, constant: -20)
        ])

        return container
    }

    // MARK: - Key Handlers

    private func setupKeyHandlers() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, self.isVisible else { return event }
            if event.keyCode == 53 { // Esc
                self.close()
                return nil
            }
            if event.modifierFlags.contains(.command) && event.keyCode == 13 { // Cmd+W
                self.close()
                return nil
            }
            return event
        }
    }

    // MARK: - Actions

    @objc private func languageChanged(_ sender: NSPopUpButton) {
        guard let selected = sender.selectedItem?.representedObject as? AppLanguage else { return }
        LocalizationManager.shared.currentLanguage = selected
    }

    @objc private func quitOnCloseChanged(_ sender: NSButton) {
        let quitOnClose = sender.state == .on
        UserDefaults.standard.set(quitOnClose, forKey: "settings.quitOnClose")
    }

    @objc private func updateCheckFrequencyChanged(_ sender: NSPopUpButton) {
        guard let interval = sender.selectedItem?.representedObject as? TimeInterval else { return }
        UserDefaults.standard.set(interval, forKey: "settings.updateCheckInterval")
        // The new interval will take effect on next app launch
    }

    @objc private func largeFileThresholdChanged(_ sender: NSTextField) {
        let value = Int(sender.stringValue) ?? 100
        UserDefaults.standard.set(max(1, value), forKey: "settings.largeFileThresholdMB")
        NotificationCenter.default.post(name: .largeFilesSettingsChanged, object: nil)
    }

    @objc private func oldFileMonthsChanged(_ sender: NSTextField) {
        let value = Int(sender.stringValue) ?? 12
        UserDefaults.standard.set(max(1, value), forKey: "settings.oldFileMonths")
        NotificationCenter.default.post(name: .largeFilesSettingsChanged, object: nil)
    }

    @objc private func oldFileMinSizeChanged(_ sender: NSTextField) {
        let value = Int(sender.stringValue) ?? 10
        UserDefaults.standard.set(max(1, value), forKey: "settings.oldFileMinSizeMB")
        NotificationCenter.default.post(name: .largeFilesSettingsChanged, object: nil)
    }

    @objc private func addScanDirClicked() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = L("settings.selectDirectory")

        if panel.runModal() == .OK {
            for url in panel.urls {
                // Convert to ~ notation for user home directory
                let path = (url.path as NSString).abbreviatingWithTildeInPath
                if !scanDirs.contains(path) {
                    scanDirs.append(path)
                }
            }
            saveScanDirs()
            scanDirsTableView.reloadData()
        }
    }

    @objc private func removeScanDirClicked() {
        let selected = scanDirsTableView.selectedRowIndexes
        var newDirs: [String] = []
        for (index, dir) in scanDirs.enumerated() {
            if !selected.contains(index) {
                newDirs.append(dir)
            }
        }
        scanDirs = newDirs
        saveScanDirs()
        scanDirsTableView.reloadData()
    }

    private func saveScanDirs() {
        UserDefaults.standard.set(scanDirs, forKey: "settings.largeFileScanDirs")
        NotificationCenter.default.post(name: .largeFilesSettingsChanged, object: nil)
    }

    @objc private func addExcludedDirClicked() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = L("settings.selectDirectory")

        if panel.runModal() == .OK {
            for url in panel.urls {
                // Convert to ~ notation for user home directory
                let path = (url.path as NSString).abbreviatingWithTildeInPath
                if !excludedDirs.contains(path) {
                    excludedDirs.append(path)
                }
            }
            saveExcludedDirs()
            excludedDirsTableView.reloadData()
        }
    }

    @objc private func removeExcludedDirClicked() {
        let selected = excludedDirsTableView.selectedRowIndexes
        var newDirs: [String] = []
        for (index, dir) in excludedDirs.enumerated() {
            if !selected.contains(index) {
                newDirs.append(dir)
            }
        }
        excludedDirs = newDirs
        saveExcludedDirs()
        excludedDirsTableView.reloadData()
    }

    private func saveExcludedDirs() {
        UserDefaults.standard.set(excludedDirs, forKey: "settings.largeFileExcludedDirs")
        NotificationCenter.default.post(name: .largeFilesSettingsChanged, object: nil)
    }

    @objc private func checkForUpdatesNow() {
        if let appDelegate = NSApp.delegate as? AppDelegate {
            appDelegate.updaterController.checkForUpdates(nil)
        }
    }

    @objc private func uninstallSelf() {
        if let appDelegate = NSApp.delegate as? AppDelegate {
            appDelegate.uninstallSelf()
        }
    }

    @objc private func logEnabledChanged(_ sender: NSButton) {
        LogSettings.shared.logEnabled = sender.state == .on
    }

    @objc private func clearLogClicked() {
        LogSettings.clearLog()
    }

    @objc private func themeChanged(_ sender: NSPopUpButton) {
        guard let value = sender.selectedItem?.representedObject as? Int else { return }
        UserDefaults.standard.set(value, forKey: "settings.theme")
        applyTheme(value)
    }

    private func applyTheme(_ value: Int) {
        switch value {
        case 1:
            NSApp.appearance = NSAppearance(named: .aqua)
        case 2:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        default:
            NSApp.appearance = nil
        }
    }

    @objc private func openGitHub() {
        if let url = URL(string: "https://github.com/J-Liu/PurgeMac") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func showLicense() {
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 480, height: 350))
        textView.isEditable = false
        textView.isSelectable = true
        textView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)

        let licenseText = """
        GNU AFFERO GENERAL PUBLIC LICENSE
        Version 3, 19 November 2007

        Copyright (C) 2007 Free Software Foundation, Inc.
        Copyright (C) 2026 Jia Liu

        This program is free software: you can redistribute it and/or modify
        it under the terms of the GNU Affero General Public License as published
        by the Free Software Foundation, either version 3 of the License, or
        (at your option) any later version.

        This program is distributed in the hope that it will be useful,
        but WITHOUT ANY WARRANTY; without even the implied warranty of
        MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
        GNU Affero General Public License for more details.

        Full license text:
        https://github.com/J-Liu/PurgeMac/blob/main/LICENSE
        """

        let attributedString = NSMutableAttributedString(string: licenseText, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        ])

        let urlRange = (licenseText as NSString).range(of: "https://github.com/J-Liu/PurgeMac/blob/main/LICENSE")
        attributedString.addAttribute(.link, value: "https://github.com/J-Liu/PurgeMac/blob/main/LICENSE", range: urlRange)
        attributedString.addAttribute(.foregroundColor, value: NSColor.linkColor, range: urlRange)

        textView.textStorage?.setAttributedString(attributedString)
        textView.textContainerInset = NSSize(width: 8, height: 8)

        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 500, height: 370))
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder

        let alert = NSAlert()
        alert.messageText = L("settings.about.license")
        alert.accessoryView = scrollView
        alert.addButton(withTitle: L("OK"))
        alert.beginSheetModal(for: self)
    }

    @objc private func showNotice() {
        let notice = """
        PurgeMac - A native macOS system cleanup utility
        Copyright 2026 Jia Liu

        This product includes software developed by Jia Liu.

        The original PurgeMac project and its contributors must be credited
        in any redistribution or derivative work. This attribution notice must
        be retained in all copies or substantial portions of the software.
        """

        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 480, height: 200))
        textView.isEditable = false
        textView.isSelectable = true
        textView.font = .systemFont(ofSize: 13, weight: .regular)
        textView.string = notice
        textView.textContainerInset = NSSize(width: 8, height: 8)

        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 500, height: 220))
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder

        let alert = NSAlert()
        alert.messageText = L("settings.about.notice")
        alert.accessoryView = scrollView
        alert.addButton(withTitle: L("OK"))
        alert.beginSheetModal(for: self)
    }

    func selectTab(withIdentifier identifier: String) {
        tabView.selectTabViewItem(withIdentifier: identifier)
    }
}

// MARK: - Table View Data Source and Delegate

extension SettingsWindow: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        if tableView === scanDirsTableView {
            return scanDirs.count
        }
        return excludedDirs.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = NSTableCellView()
        let path: String
        if tableView === scanDirsTableView {
            guard row < scanDirs.count else { return nil }
            path = scanDirs[row]
        } else {
            guard row < excludedDirs.count else { return nil }
            path = excludedDirs[row]
        }

        let imageView = NSImageView()
        imageView.translatesAutoresizingMaskIntoConstraints = false
        // Use folder icon
        imageView.image = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: nil)
        imageView.contentTintColor = .systemBlue
        imageView.imageScaling = .scaleProportionallyUpOrDown
        cell.addSubview(imageView)

        let textField = NSTextField(labelWithString: path)
        textField.translatesAutoresizingMaskIntoConstraints = false
        textField.lineBreakMode = .byTruncatingMiddle
        cell.addSubview(textField)
        cell.textField = textField

        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 16),
            imageView.heightAnchor.constraint(equalToConstant: 16),

            textField.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 6),
            textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])

        return cell
    }
}