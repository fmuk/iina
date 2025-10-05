//
//  PrefAdvancedViewController.swift
//  iina
//
//  Created by lhc on 14/12/2016.
//  Copyright © 2016 lhc. All rights reserved.
//

import Cocoa

@objcMembers
class PrefAdvancedViewController: PreferenceViewController, PreferenceWindowEmbeddable {

  override var nibName: NSNib.Name {
    return NSNib.Name("PrefAdvancedViewController")
  }

  var viewIdentifier: String = "PrefAdvancedViewController"

  var preferenceTabTitle: String {
    view.layoutSubtreeIfNeeded()
    return NSLocalizedString("preference.advanced", comment: "Advanced")
  }

  var preferenceTabImage: NSImage {
    return makeSymbol("flask", fallbackImage: "pref_advanced")
  }

  var preferenceContentIsScrollable: Bool {
    return false
  }

  var hasResizableWidth: Bool = false

  var options: [[String]] = []

  override var sectionViews: [NSView] {
    return [headerView, loggingSettingsView, mpvSettingsView, audibleSectionView]
  }

  @IBOutlet var headerView: NSView!
  @IBOutlet var loggingSettingsView: NSView!
  @IBOutlet var mpvSettingsView: NSView!
  @IBOutlet var audibleSectionView: NSView!

  @IBOutlet weak var enableAdvancedSettingsLabel: NSTextField!
  @IBOutlet weak var optionsTableView: NSTableView!
  @IBOutlet weak var useAnotherConfigDirBtn: NSButton!
  @IBOutlet weak var chooseConfigDirBtn: NSButton!
  @IBOutlet weak var removeButton: NSButton!

  // MARK: - Audible AAX Support

  @IBOutlet weak var audibleUsernameTextField: NSTextField!
  @IBOutlet weak var audibleActivationBytesTextField: NSTextField!
  @IBOutlet weak var audibleTestButton: NSButton!
  @IBOutlet weak var audibleStatusLabel: NSTextField!
  @IBOutlet weak var audibleHelpButton: NSButton!

  private var audibleActivationBytes: String {
    get {
      do {
        let (_, bytes) = try KeychainAccess.read(username: nil, forService: .audibleAccount)
        return bytes
      } catch {
        return ""
      }
    }
    set {
      let username = audibleUsernameTextField?.stringValue.isEmpty ?? true ? "default" : audibleUsernameTextField.stringValue
      do {
        if newValue.isEmpty {
          // Store empty string to effectively clear (KeychainAccess doesn't have delete method)
          try KeychainAccess.write(username: username, password: "", forService: .audibleAccount)
        } else {
          try KeychainAccess.write(username: username, password: newValue, forService: .audibleAccount)
        }
      } catch {
        Logger.log("Failed to save Audible activation bytes: \(error)", level: .error)
      }
    }
  }

  override func viewDidLoad() {
    super.viewDidLoad()

    guard let op = Preference.value(for: .userOptions) as? [[String]] else {
      Utility.showAlert("extra_option.cannot_read", sheetWindow: view.window)
      return
    }
    options = op

    optionsTableView.dataSource = self
    optionsTableView.delegate = self
    optionsTableView.sizeLastColumnToFit()
    removeButton.isEnabled = false

    enableAdvancedSettingsLabel.stringValue = NSLocalizedString("preference.enable_adv_settings", comment: "Enable advanced settings")

    // Load Audible settings
    loadAudibleSettings()
  }

  func saveToUserDefaults() {
    Preference.set(options, for: .userOptions)
    UserDefaults.standard.synchronize()
  }

  // MARK: - IBAction

  @IBAction func openLogDir(_ sender: AnyObject) {
    NSWorkspace.shared.open(Logger.logDirectory)
  }
  
  @IBAction func showLogWindow(_ sender: AnyObject) {
    AppDelegate.shared.logWindow.showWindow(self)
  }

  @IBAction func addOptionBtnAction(_ sender: AnyObject) {
    options.append(["name", "value"])
    optionsTableView.reloadData()
    optionsTableView.selectRowIndexes(IndexSet(integer: options.count - 1), byExtendingSelection: false)
    saveToUserDefaults()
  }

  @IBAction func removeOptionBtnAction(_ sender: AnyObject) {
    if optionsTableView.selectedRow >= 0 {
      options.remove(at: optionsTableView.selectedRow)
      optionsTableView.reloadData()
      saveToUserDefaults()
    }
  }

  @IBAction func chooseDirBtnAction(_ sender: AnyObject) {
    Utility.quickOpenPanel(title: "Choose config directory", chooseDir: true, sheetWindow: view.window) { url in
      Preference.set(url.path, for: .userDefinedConfDir)
      UserDefaults.standard.synchronize()
    }
  }

  @IBAction func helpBtnAction(_ sender: AnyObject) {
    NSWorkspace.shared.open(URL(string: AppData.wikiLink)!.appendingPathComponent("MPV-Options-and-Properties"))
  }

  // MARK: - Audible AAX Support Helper Methods

  private func loadAudibleSettings() {
    guard let usernameField = audibleUsernameTextField,
          let bytesField = audibleActivationBytesTextField else { return }

    // Load username from UserDefaults
    usernameField.stringValue = Preference.string(for: .audibleUsername) ?? ""

    // Load activation bytes from Keychain
    bytesField.stringValue = audibleActivationBytes

    // Update status label
    updateAudibleStatus()
  }

  private func updateAudibleStatus() {
    guard let statusLabel = audibleStatusLabel,
          let bytesField = audibleActivationBytesTextField else { return }

    let bytes = bytesField.stringValue
    if bytes.isEmpty {
      statusLabel.stringValue = "Not configured"
      statusLabel.textColor = .secondaryLabelColor
    } else if isValidActivationBytes(bytes) {
      statusLabel.stringValue = "✓ Valid format"
      statusLabel.textColor = .systemGreen
    } else {
      statusLabel.stringValue = "✗ Invalid format (expected 8 hex characters)"
      statusLabel.textColor = .systemRed
    }
  }

  private func isValidActivationBytes(_ bytes: String) -> Bool {
    let hexPattern = "^[0-9A-Fa-f]{8}$"
    return bytes.range(of: hexPattern, options: .regularExpression) != nil
  }

  private func showAlert(title: String, message: String, style: NSAlert.Style = .warning) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message
    alert.alertStyle = style
    alert.addButton(withTitle: "OK")
    alert.runModal()
  }

  // MARK: - Audible AAX Support Actions

  @IBAction func audibleUsernameChanged(_ sender: NSTextField) {
    Preference.set(sender.stringValue, for: .audibleUsername)
  }

  @IBAction func audibleActivationBytesChanged(_ sender: NSTextField) {
    let sanitized = sender.stringValue.trimmingCharacters(in: .whitespaces)
    sender.stringValue = sanitized

    if !sanitized.isEmpty && !isValidActivationBytes(sanitized) {
      // Show immediate feedback for invalid input
      updateAudibleStatus()
      return
    }

    // Save to keychain
    audibleActivationBytes = sanitized
    updateAudibleStatus()
  }

  @IBAction func audibleTestButtonClicked(_ sender: NSButton) {
    let bytes = audibleActivationBytesTextField.stringValue

    guard !bytes.isEmpty else {
      showAlert(title: "No Activation Bytes", message: "Please enter activation bytes first.")
      return
    }

    guard isValidActivationBytes(bytes) else {
      showAlert(title: "Invalid Format", message: "Activation bytes must be exactly 8 hexadecimal characters (0-9, A-F).")
      return
    }

    // Open file dialog to test with AAX file
    testWithAAXFile()
  }

  @IBAction func audibleHelpButtonClicked(_ sender: NSButton) {
    let alert = NSAlert()
    alert.messageText = "About Audible Activation Bytes"
    alert.informativeText = """
    Activation bytes are required to play protected Audible AAX audiobook files.

    What they are:
    • An 8-character hexadecimal code (e.g., 1a2b3c4d)
    • Unique to your Audible account
    • Used to decrypt AAX files for playback

    How to obtain them:
    • You must extract them from your Audible account
    • Search online for "audible activation bytes extraction"
    • Tools like 'audible-cli' or 'AAXtoMP3' can help

    Note: Only use activation bytes from your own Audible account.
    """
    alert.alertStyle = .informational
    alert.addButton(withTitle: "OK")
    alert.runModal()
  }

  private func testWithAAXFile() {
    let panel = NSOpenPanel()
    panel.title = "Select AAX File to Test"
    panel.canChooseFiles = true
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = false
    panel.allowedFileTypes = ["aax"]

    panel.begin { [weak self] response in
      guard response == .OK, let url = panel.url else { return }
      self?.performAAXTest(with: url)
    }
  }

  private func performAAXTest(with url: URL) {
    let bytes = audibleActivationBytesTextField.stringValue

    let alert = NSAlert()
    alert.messageText = "Test AAX File"
    alert.informativeText = """
    Test will attempt to play the selected AAX file:
    \(url.lastPathComponent)

    Using activation bytes: \(bytes)

    The file will open in IINA. If playback starts successfully, your activation bytes are correct.
    """
    alert.addButton(withTitle: "Open File")
    alert.addButton(withTitle: "Cancel")

    if alert.runModal() == .alertFirstButtonReturn {
      // Open the file in IINA
      NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, error in
        if let error = error {
          Logger.log("Failed to open AAX test file: \(error)", level: .error)
        }
      }
    }
  }
}

extension PrefAdvancedViewController: NSTableViewDelegate, NSTableViewDataSource, NSControlTextEditingDelegate {

  func controlTextDidEndEditing(_ obj: Notification) {
    saveToUserDefaults()
  }

  func numberOfRows(in tableView: NSTableView) -> Int {
    return options.count
  }

  func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? {
    guard options.count > row else { return nil }
    if tableColumn?.identifier == .key {
      return options[row][0]
    } else if tableColumn?.identifier == .value {
      return options[row][1]
    }
    return nil
  }

  func tableView(_ tableView: NSTableView, setObjectValue object: Any?, for tableColumn: NSTableColumn?, row: Int) {
    guard let value = object as? String,
      let identifier = tableColumn?.identifier else { return }
    guard !value.isEmpty else {
      Utility.showAlert("extra_option.empty", sheetWindow: view.window)
      return
    }
    guard options.count > row else { return }
    if identifier == .key {
      options[row][0] = value
    } else if identifier == .value {
      options[row][1] = value
    }
    saveToUserDefaults()
  }

  func tableViewSelectionDidChange(_ notification: Notification) {
    if optionsTableView.selectedRowIndexes.count == 0 {
      optionsTableView.reloadData()
    }
    removeButton.isEnabled = optionsTableView.selectedRow != -1
  }

}
