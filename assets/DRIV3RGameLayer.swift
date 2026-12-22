// Modified BCD Material (GPL-3.0 section 5): this block was appended to BCDAddGameLive.swift by the build workflow.
// It holds DRIV3R's own game layer: the fixed touch controls, the settings written onto the game's library entry,
// the start screen, the round menu button and the pause and settings screen that replace BCD's own.
// Includes work from BCD by thebcd69 (https://github.com/thebcd69/bcd-games), GPL-3.0 with BCD's section 7 terms.

// MARK: - Graphics quality

/// Four presets. High is tuned on an iPhone 14 Pro Max; Extreme is for chips after the A16; Medium and Low are for older phones.
/// The sizes and frame rates are first guesses (UNMEASURED): only High is meant to be right on the owner's phone.
enum DRIV3RQuality: String, CaseIterable, Identifiable, Hashable {
    case low, medium, high, extreme
    var id: String { rawValue }

    var title: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        case .extreme: return "Extreme"
        }
    }

    /// Pixels the game draws.
    private var pixels: Double {
        switch self {
        case .low: return 230_400        // 640 x 360
        case .medium: return 518_400     // 960 x 540
        case .high: return 921_600       // 1280 x 720
        case .extreme: return 2_073_600  // 1920 x 1080
        }
    }

    /// LibraryEntry.fpsMode: 1 = 60, 3 = 30, 4 = 40.
    var fpsMode: Int {
        switch self {
        case .low: return 3
        case .medium: return 4
        case .high, .extreme: return 1
        }
    }

    /// "WxH" in this screen's own shape.
    var resolution: String {
        // BCD's own sizing (width a multiple of 8). High is exactly BCD's default, the size build 1022 ran on the owner's phone.
        let d = self == .high ? ResolutionChoices.lines(ResolutionChoices.screen, 720)   // 720 lines, this screen's shape
            : ResolutionChoices.shape(ResolutionChoices.screen, pixels: Int(pixels))
        return "\(d.w)x\(d.h)"
    }

    /// What the picker offers: up to the tier that suits this phone, never above it (a 14 Pro Max is not offered Extreme).
    static var offered: [DRIV3RQuality] {
        let limit = allCases.firstIndex(of: forThisPhone) ?? 2
        return Array(allCases.prefix(limit + 1))
    }

    private static let key = "driv3r.quality"

    /// The player's choice, else the one that suits this phone.
    static var current: DRIV3RQuality {
        get {
            if let raw = UserDefaults.standard.string(forKey: key), let q = DRIV3RQuality(rawValue: raw) { return q }
            return forThisPhone
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    /// From the model identifier: iPhone14,x (A15) medium; iPhone13,x and older low; iPhone15,x (A16, the 14 Pro Max and the
    /// iPhone 15) high; iPhone16 and later extreme; any iPad and anything unknown high.
    static var forThisPhone: DRIV3RQuality {
        var info = utsname()
        uname(&info)
        let id = withUnsafePointer(to: &info.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(_SYS_NAMELEN)) { String(cString: $0) }
        }
        guard id.hasPrefix("iPhone"), let major = Int(id.dropFirst("iPhone".count).prefix { $0.isNumber }) else { return .high }
        if major >= 16 { return .extreme }   // newer than the 14 Pro Max
        if major == 15 { return .high }
        if major == 14 { return .medium }
        return .low
    }
}

// MARK: - The controls

/// Three layouts that follow the game: menus, on foot, driving. Every button is a PC key (the pad buttons did nothing
/// in DRIV3R). Keys are the game's own bindings, read from its Options > Controller Setup screens (build 1025, handoff v221/v222). Nothing sits in the corners, top centre or bottom edge used by the game's HUD.
enum DRIV3RMode { case menu, foot, car, map }

enum DRIV3RControls {
    /// Not real keys: caught by DRIV3RModes.intercept and never sent to the game.
    static let gearCode: Int32 = 1003, pauseCode: Int32 = 1004, enterCode: Int32 = 1005, resumeCode: Int32 = 1006, keyboardCode: Int32 = 1007, returnCode: Int32 = 1008, mouseCode: Int32 = 1009

    private static func key(_ vk: Int32, _ x: Double, _ y: Double, _ scale: Double, _ icon: String) -> TouchControl {
        var c = TouchControl()
        c.nx = x
        c.ny = y
        c.scale = scale
        c.action = .key(vk)
        c.face = TouchControl.Face(text: "d3:" + icon)   // drawn by DRIV3RFace
        return c
    }

    /// world: the game's last reported state (1 = on foot, 2 = in a vehicle). Top buttons sit left of the health bars,
    /// clear of the native HUD.
    static func list(_ mode: DRIV3RMode = .menu, world: Int = 0) -> [TouchControl] {
        // Map screen: the only control closes it, so the game's own pause menu cannot be used.
        if mode == .map { return [key(resumeCode, 0.07, 0.10, 0.75, "back")] }
        var all = [key(gearCode, 0.14, 0.10, 0.75, "gear")]
        // Cutscene: only OK and skip (Space).
        if mode == .menu && DRIV3RModes.cutscene {
            return all + [key(0x0D, 0.90, 0.50, 1.1, "ok"), key(0x20, 0.775, 0.830, 0.95, "jump")]
        }
        if mode != .menu { all.append(key(pauseCode, 0.07, 0.10, 0.75, "map")) }
        // v295: menu buttons opened by hand from the pause screen: one button brings the game controls back.
        if mode == .menu, let icon = DRIV3RModes.returnIcon { all.append(key(returnCode, 0.07, 0.10, 0.75, icon)) }
        switch mode {
        case .menu:
            all += [
                key(keyboardCode, 0.21, 0.10, 0.75, "keyboard"),   // for names the game asks you to type
                key(mouseCode, 0.28, 0.10, 0.75, "mouse"),         // touch as a mouse: on or off
                key(0x26, 0.19, 0.50, 0.95, "up"),
                key(0x28, 0.19, 0.80, 0.95, "down"),
                key(0x25, 0.12, 0.65, 0.95, "left"),
                key(0x27, 0.26, 0.65, 0.95, "right"),
                key(0x0D, 0.90, 0.50, 1.1, "ok"),
                key(0x1B, 0.81, 0.50, 0.95, "back"),
            ]
            // Space skips the game's cutscenes; it sits where jump does.
            if DRIV3RModes.returnIcon != nil { all.append(key(0x20, 0.775, 0.830, 0.95, "jump")) }
        case .foot:
            var stick = TouchControl()
            stick.nx = 0.115
            stick.ny = 0.79
            stick.scale = 1.8
            stick.action = .joystickWASD
            stick.zone = TouchControl.DynamicZone(w: 0.30, h: 0.55, ox: 0, oy: 0, follow: true, hideIdle: nil)
            all += [
                stick,
                key(0xA2, 0.215, 0.860, 0.85, "crouch"),   // Left Ctrl: crouch / roll
                key(0x20, 0.775, 0.830, 0.95, "jump"),             // Space: jump
                key(0x65, 0.895, 0.560, 1.25, "shoot"),           // NumPad 5: shoot
                key(0x52, 0.905, 0.320, 0.85, "reload"),      // R: reload
                key(0x51, 0.905, 0.130, 0.85, "cycle"),   // Q: next weapon
                key(0x09, 0.815, 0.300, 0.85, "draw"),     // Tab: draw weapon
                key(enterCode, 0.815, 0.480, 0.85, "car"),             // E: enter
                key(0x60, 0.095, 0.560, 0.75, "action"),                // NumPad 0: action
                key(0x43, 0.095, 0.380, 0.75, "camera"),           // C: view
            ]
        case .car:
            all += [
                key(0x41, 0.090, 0.820, 1.2, "left"),            // A: steer left (game: Analogue Steer Left)
                key(0x44, 0.200, 0.820, 1.2, "right"),           // D: steer right (game: Analogue Steer Right)
                key(0x48, 0.095, 0.600, 0.8, "horn"),   // H: horn
                key(0x57, 0.895, 0.575, 1.25, "gas"),      // W: accelerate (game: Accelerate)
                key(0x53, 0.775, 0.830, 1.1, "brake"),             // S: brake / reverse (game: Reverse)
                key(0x20, 0.815, 0.430, 0.9, "handbrake"),           // Space: handbrake
                key(enterCode, 0.905, 0.310, 0.85, "car"),             // E: exit
                key(0x43, 0.905, 0.130, 0.75, "camera"),           // C: view
            ]
        case .map: break
        }
        return all
    }
}

/// Switches layouts while the game runs. Menus: the arrow and OK buttons; the mouse button turns touch-as-mouse on and off. On foot and driving: dragging the
/// right half turns the camera (BCD's own aim mode) and other stray touches do nothing.
@MainActor enum DRIV3RModes {
    static var current = DRIV3RMode.menu
    static var beforeMap = DRIV3RMode.foot
    static var windowsPath = ""
    static var mouseOn = false   // menus only; off until the mouse button is pressed
    nonisolated(unsafe) static var returnIcon: String?   // set while a game screen is up during play: the foot/wheel button's icon
    nonisolated(unsafe) static var cutscene = false   // a game screen is up before the player has control
    nonisolated(unsafe) static var openMenu: (() -> Void)?

    /// What to send for a button's event (nil: nothing). Layouts change when the finger lifts, after the key is released:
    /// Pause opens the menu layout; the car button only sends E and never changes the layout (that must come from the game's own state).
    nonisolated static func map(_ event: BCDTouchEvent) -> BCDTouchEvent? {
        guard case .key(let code, let down) = event,
              code >= DRIV3RControls.gearCode, code <= DRIV3RControls.mouseCode else { return event }
        if down && code == DRIV3RControls.pauseCode {
            // v258: the game opens its own pause screen the moment Esc goes down. The new map goes up now, not after the finger lifts.
            DispatchQueue.main.async { MainActor.assumeIsolated { DRIV3RMapViewer.cover() } }
        }
        if !down {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                MainActor.assumeIsolated {
                    switch code {
                    case DRIV3RControls.gearCode: openMenu?()
                    case DRIV3RControls.keyboardCode: LibraryKeyboard.show()   // its key bar has Done
                    case DRIV3RControls.mouseCode: mouseOn.toggle(); apply()
                    case DRIV3RControls.pauseCode: beforeMap = current == .car ? .car : .foot; set(.map)
                    case DRIV3RControls.resumeCode: set(beforeMap)
                    case DRIV3RControls.returnCode: set(beforeMap)   // sends no key
                    default: break   // the car button only sends E
                    }
                }
            }
        }
        if code == DRIV3RControls.pauseCode || code == DRIV3RControls.resumeCode { return .key(0x1B, down: down) }
        if code == DRIV3RControls.enterCode { return .key(0x45, down: down) }
        return nil
    }

    static func set(_ mode: DRIV3RMode) {
        let wasMap = current == .map
        current = mode
        if mode != .menu { returnIcon = nil; cutscene = false; mouseOn = false }
        if mode != .menu { LibraryKeyboard.hide() }
        DRIV3RCameraKeys.release()
        TouchControlsModel.shared.controls = DRIV3RControls.list(mode, world: DRIV3RAuto.last)
        if mode == .map {
            DRIV3RPicture.openMap()
            DRIV3RMapViewer.cover()
            // The drawn map has its own Back button. If it could not be drawn, keep ours so there is a way out (v294).
            if DRIV3RMapViewer.isUp { TouchControlsModel.shared.controls = [] }
        } else if wasMap {
            DRIV3RMapViewer.hideLate()   // the game's own pause screen is still closing: keep the map up until it is gone (v258)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {   // still open a second later: show its buttons (v296)
                MainActor.assumeIsolated { if DRIV3RAuto.last >= 0x10 { DRIV3RAuto.last = -1 } }
            }
        } else {
            DRIV3RMapViewer.hide()
        }
        apply()
    }

    /// The camera drag and the stray-touch rule for the current layout.
    static func apply() {
        BCDInputLive.shared.write(setting: "aim-zone", value: current == .menu ? "" : (current == .map ? "all" : "right"), windowsPath: windowsPath)
        BCDInputLive.shared.write(setting: "aim-sens", value: "\(DRIV3RLook.scale * 2)", windowsPath: windowsPath)
        TouchMouseGate.override = current == .menu && mouseOn ? .on : .off   // only in menus, only while the mouse button is on
        DRIV3RPicture.refresh()
    }
}

// MARK: - Picture shape

/// The game draws its menus and map in a 4:3 box in the middle of its picture. This places the picture on the screen:
/// menus: the 4:3 box is stretched sideways to the screen's width (nothing is cut off, it looks wider);
/// map: enlarged evenly (not stretched), kept to the right of the game's pause box (it can never be dragged into view); a drag moves the view over the rest;
/// driving and on foot: untouched. BCD uses the same rectangle to work out taps, so a tap still lands under the finger.
@MainActor enum DRIV3RPicture {
    /// Where the pause box ends, as a share of the 4:3 box's width (measured on the owner's screenshot: 0.37).
    private static let boxRight = 0.38
    private static var u = 0.0, v = 0.0     // map: the point of the picture at the middle of the screen, as shares of it
    private static var last = CGRect.zero   // the picture's untouched place

    private static func layout(_ base: CGRect) -> (left: Double, width: Double, zoom: Double) {
        let width = min(1, Double(base.height) * 4 / 3 / max(Double(base.width), 1))   // the 4:3 box's share
        return ((1 - width) / 2, width, 1.30 / (width * (1 - boxRight)))               // 1.30: room to move sideways, still right of the box
    }

    /// The map opens on the area just right of the box, at the height of the player's marker.
    static func openMap() {
        u = 1      // the right-hand edge: the pause box is out of view
        v = 0.4
    }

    private static func clamp() {
        let l = layout(last)
        let half = 0.5 / l.zoom
        let low = l.left + l.width * boxRight + half     // the view never goes left of the pause box
        u = min(max(u, low), max(low, l.left + l.width - half))
        v = min(max(v, half), max(half, 1 - half))
    }

    static func rect(_ base: CGRect) -> CGRect {
        last = base
        switch DRIV3RModes.current {
        case .menu:
            if DRIV3RModes.returnIcon != nil || DRIV3RModes.cutscene { return base }   // over a game screen or cutscene: not stretched (v296)
            let w = base.width / CGFloat(layout(base).width)
            return CGRect(x: base.midX - w / 2, y: base.minY, width: w, height: base.height)
        case .map:
            clamp()
            let zoom = CGFloat(layout(base).zoom)
            let w = base.width * zoom, h = base.height * zoom
            return CGRect(x: base.midX - CGFloat(u) * w, y: base.midY - CGFloat(v) * h, width: w, height: h)
        case .foot, .car:
            return base
        }
    }

    /// A finger on the screen as it would be with the picture untouched.
    static func unzoom(_ point: CGPoint, base: CGRect) -> CGPoint {
        let big = rect(base)
        guard big.width > 0, big.height > 0 else { return point }
        return CGPoint(x: base.minX + (point.x - big.minX) / big.width * base.width,
                       y: base.minY + (point.y - big.minY) / big.height * base.height)
    }

    /// Map: the picture follows the finger.
    static func pan(_ dx: Double, _ dy: Double) {
        let zoom = layout(last).zoom
        u -= dx / max(Double(last.width) * zoom, 1)
        v -= dy / max(Double(last.height) * zoom, 1)
        clamp()
        refresh()
    }

    static func refresh() { MetalBackedView.refreshDisplayMode(reason: "driv3r") }
}

// MARK: - Camera drag

/// The game binds camera look to NumPad 4/6/8/2 only (on or off, one speed), so a drag is turned into those keys.
/// On foot: dragging past a small dead zone HOLDS the look key (left/right and up/down) until the finger comes back near where it
/// started or lifts, so looking does not stop while the finger is held. Tanner is not turned: A/D stay the walk stick's.
/// In the car the game only has fixed looks: swipe left, right or down and hold for that view, lift to look ahead again.
@MainActor enum DRIV3RCameraKeys {
    private static var held: [Int: Int32] = [:]      // axis -> key
    private static var travelX = 0.0, travelY = 0.0  // finger travel since it went down, in points
    private static var carLooking = false

    static func take(_ dx: Int32, _ dy: Int32) -> Bool {
        guard DRIV3RModes.current != .menu else { return false }   // on the map a drag moves the picture
        // BCD hands over 4 counts per point at camera speed 100% (apply() sets aim-sens to twice the speed).
        let perPoint = 4 * DRIV3RLook.scale
        let x = Double(dx) / perPoint, y = Double(dy) / perPoint
        if DRIV3RModes.current == .map { DRIV3RPicture.pan(x, y); return true }
        if DRIV3RModes.current == .car { car(x, y); return true }
        foot(x, y)
        return true
    }

    private static func car(_ x: Double, _ y: Double) {
        guard !carLooking else { return }                // one view per swipe, until the finger lifts
        travelX += x
        travelY += y
        let w = travelX, h = travelY
        guard max(abs(w), h) >= 30, max(abs(w), h) >= -h else { return }   // a mostly-upward swipe does nothing
        carLooking = true
        if abs(w) >= h { press(0, w < 0 ? 0x64 : 0x66) } // look left / right
        else { press(1, 0x62) }                          // swipe down: look back
    }

    /// On foot: finger left = look left (Num4), right = Num6, up = Num2, down = Num8 (up/down swapped in v302: owner found them inverted).
    private static func foot(_ x: Double, _ y: Double) {
        travelX = min(max(travelX + x, -40), 40)          // capped, so coming back is quick
        travelY = min(max(travelY + y, -40), 40)
        look(0, travelX, travelY, negative: 0x64, positive: 0x66)
        look(1, travelY, travelX, negative: 0x62, positive: 0x68)
    }

    /// Holds one look key while the finger is away from where it started. Starts at 14 pt, lets go inside 8 pt (so it does not flutter).
    /// A mostly-sideways drag does not tip the camera up or down, and the other way round.
    private static func look(_ axis: Int, _ d: Double, _ other: Double, negative: Int32, positive: Int32) {
        let vk = d < 0 ? negative : positive
        if let now = held[axis] {
            if now == vk && abs(d) >= 8 { return }        // still away from the start: keep looking
            up(axis)
        }
        if abs(d) >= 14 && abs(d) * 2 >= abs(other) { press(axis, vk) }
    }

    /// The camera finger left the screen (hooked into BCD's aim mode).
    static func lift() {
        if carLooking { release(); return }
        up(0); up(1)
        travelX = 0
        travelY = 0
    }

    private static func press(_ axis: Int, _ vk: Int32) {
        held[axis] = vk
        winios_post_key(vk, 1)
    }

    private static func up(_ axis: Int) {
        if let vk = held.removeValue(forKey: axis) { winios_post_key(vk, 0) }
    }

    static func release() {
        up(0); up(1)
        travelX = 0
        travelY = 0
        carLooking = false
    }
}

// MARK: - In-car detection

/// The layout follows the game. A small 32-bit plugin (driv3r_state.asi, built by the workflow, embedded as DRIV3RStatePlugin) runs inside
/// the game and writes one byte to C:\\driv3r_state.bin: 0 = not in a game world, 1 = on foot, 2 = in a vehicle,
/// 3 = neither on foot nor in a vehicle yet. This reads it four times
/// a second and switches the layout when the value CHANGES (after Pause, the menu layout has one button that brings the game controls back).
/// UNPROVEN: that the plugin loads under Wine on the phone, and that the byte it reads is the right one.
@MainActor enum DRIV3RAuto {
    nonisolated(unsafe) static var last = -1
    private static var storyScene = false   // a cutscene has played since the last front-end menu
    private static var hadControl = false   // on foot or in a car since the last front-end menu
    private static var timer: Timer?
    private static var file: URL { LibraryModel.drive.appendingPathComponent("driv3r_state.bin") }

    /// Puts the plugin into the game's scripts folder (next to the ASI loader) and clears the old value.
    static func install(windowsPath: String) {
        last = -1
        try? FileManager.default.removeItem(at: file)
        let p = windowsPath.replacingOccurrences(of: "\\", with: "/")
        guard p.count > 3, p.lowercased().hasPrefix("c:/"), let data = Data(base64Encoded: DRIV3RStatePlugin.base64) else { return }
        let folder = LibraryModel.drive.appendingPathComponent(String(p.dropFirst(3))).deletingLastPathComponent()
        let scripts = folder.appendingPathComponent("scripts", isDirectory: true)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        skipIntros(folder)
        tickPrompt(folder)
        seedSaves(folder)
        applyPreset(folder)
        try? FileManager.default.createDirectory(at: scripts, withIntermediateDirectories: true)
        try? data.write(to: scripts.appendingPathComponent("driv3r_state.asi"), options: .atomic)
    }

    /// Skips the startup logo films: FMV/ATARI.XMV and NVIDIA.XMV are renamed (not deleted), whatever their letter case.
    private static func skipIntros(_ game: URL) {
        let fm = FileManager.default
        for dir in (try? fm.contentsOfDirectory(atPath: game.path)) ?? [] where dir.lowercased() == "fmv" {
            let fmv = game.appendingPathComponent(dir, isDirectory: true)
            for name in (try? fm.contentsOfDirectory(atPath: fmv.path)) ?? [] where ["atari.xmv", "nvidia.xmv"].contains(name.lowercased()) {
                let film = fmv.appendingPathComponent(name), kept = fmv.appendingPathComponent(name + ".skipped")
                try? fm.removeItem(at: kept)
                try? fm.moveItem(at: film, to: kept)
            }
        }
    }

    /// The menus say to press ENTER; on the phone that is the tick button. Rewrites those words in the English text
    /// files (Territory/<region>/Locale/English). Longest phrases first. Changes nothing where they are not found.
    private static func tickPrompt(_ game: URL) {
        let fm = FileManager.default
        var words: [(String, String)] = [("Press 'ENTER' to begin", "Tap the tick to begin")]
        for key in ["ENTER", "Enter"] {
            words.append(("Press '\(key)'", "Tap the tick"))
            words.append(("press '\(key)'", "tap the tick"))
            words.append(("PRESS '\(key)'", "TAP THE TICK"))
            words.append(("Press \(key)", "Tap the tick"))
            words.append(("press \(key)", "tap the tick"))
            words.append(("PRESS \(key)", "TAP THE TICK"))
        }
        words.append(("'ENTER'", "the tick"))
        words.append(("'Enter'", "the tick"))
        for dir in (try? fm.contentsOfDirectory(atPath: game.path)) ?? [] where dir.lowercased() == "territory" {
            let root = game.appendingPathComponent(dir, isDirectory: true)
            guard let files = fm.enumerator(atPath: root.path) else { continue }
            while let path = files.nextObject() as? String {
                let low = path.lowercased()
                guard low.hasSuffix(".txt"), low.contains("locale/english/") else { continue }
                let file = root.appendingPathComponent(path)
                guard var data = try? Data(contentsOf: file) else { continue }
                var changed = false
                // Plain one-byte text and UTF-16, whichever the file uses.
                for (old, new) in words {
                    for encoding in [String.Encoding.isoLatin1, .utf16LittleEndian] {
                        guard let a = old.data(using: encoding), let b = new.data(using: encoding) else { continue }
                        while let found = data.range(of: a) {
                            data.replaceSubrange(found, with: b)
                            changed = true
                        }
                    }
                }
                if changed {
                    // The untouched file is kept beside it, once.
                    let kept = file.appendingPathExtension("original")
                    if !fm.fileExists(atPath: kept.path) { try? fm.copyItem(at: file, to: kept) }
                    try? data.write(to: file, options: .atomic)
                }
            }
        }
    }

    /// Once after a new install (flag set by the front end): the Saves folder that came with the game files is kept under
    /// another name, and the clean starting profile goes in. Runs once.
    private static func seedSaves(_ game: URL) {
        let fm = FileManager.default, flag = "driv3r.freshSaves"
        guard UserDefaults.standard.bool(forKey: flag), let data = Data(base64Encoded: DRIV3RStartProfile.base64), data.count == 3216 else { return }
        let saves = game.appendingPathComponent("Saves", isDirectory: true)
        do {
            if fm.fileExists(atPath: saves.path) {
                try fm.moveItem(at: saves, to: game.appendingPathComponent("Saves.before-\(Int(Date().timeIntervalSince1970))", isDirectory: true))
            }
            let profile = saves.appendingPathComponent("D3P_Default", isDirectory: true)
            try fm.createDirectory(at: profile, withIntermediateDirectories: true)
            try data.write(to: profile.appendingPathComponent("ProfileData"), options: .atomic)
            UserDefaults.standard.set(false, forKey: flag)
        } catch {}
    }

    /// Before every start: writes the chosen preset's graphics options and picture size into each profile.
    /// Offsets checked against the game's own settings screen. Auto-Aiming is set too. Nothing else in the file (progress, controls, sound) is changed.
    private static func applyPreset(_ game: URL) {
        let fm = FileManager.default, quality = DRIV3RQuality.current
        let options: [UInt8]   // joint physics, draw distance, shadows, sync, particles, filter, advanced shaders, anti-alias
        switch quality {
        case .low: options = [0, 0, 0, 1, 0, 1, 0, 0]
        case .medium: options = [1, 1, 0, 1, 1, 2, 1, 0]
        case .high: options = [1, 2, 1, 1, 1, 2, 1, 0]
        case .extreme: options = [1, 2, 1, 1, 1, 2, 1, 1]
        }
        let offsets = [0x1FC, 0xC80, 0xC84, 0xC85, 0xC86, 0xC88, 0xC8C, 0xC8D]
        let size = quality.resolution.split(separator: "x").compactMap { UInt32($0) }
        let saves = game.appendingPathComponent("Saves", isDirectory: true)
        for name in (try? fm.contentsOfDirectory(atPath: saves.path)) ?? [] {
            let file = saves.appendingPathComponent(name, isDirectory: true).appendingPathComponent("ProfileData")
            guard let old = try? Data(contentsOf: file), old.count == 3216 else { continue }
            var data = Data(old)
            for (offset, value) in zip(offsets, options) { data[offset] = value }
            data[0x170] = 1   // Auto-Aiming on, in every preset (owner's choice, for touch play)
            // Picture size: text at 0xC30 (64 bytes, UTF-16), width at 0xC70, height at 0xC74.
            if size.count == 2, var text = "\(size[0])x\(size[1]) 60Hz 32bit".data(using: .utf16LittleEndian), text.count <= 62 {
                text.append(Data(count: 64 - text.count))
                data.replaceSubrange(0xC30..<0xC70, with: text)
                for (i, value) in size.enumerated() {
                    var v = value.littleEndian
                    data.replaceSubrange((0xC70 + 4 * i)..<(0xC74 + 4 * i), with: Data(bytes: &v, count: 4))
                }
            }
            bindKeys(&data)
            if data != old { try? data.write(to: file, options: .atomic) }
        }
    }

    /// The game's keys the touch controls were built around, written into the profile (handoff v291). Each binding record
    /// is 13 little-endian words: word 2 is the page (0 misc, 2 vehicle, 3 character), word 3 the action, word 5 the key
    /// (DirectInput code); a two-way action (left/right) keeps its second key in word 9. The joystick and mouse
    /// entries are left alone. A record is only written when its page and action are the expected ones.
    private static func bindKeys(_ data: inout Data) {
        // offset, page, action, key, second key (nil: one-way action)
        let keys: [(Int, UInt8, UInt8, UInt8, UInt8?)] = [
            (0x22C, 0, 0x20, 0x52, nil),    // action button: NumPad 0
            (0x7DC, 2, 0x26, 0x12, nil),    // get out of vehicle: E
            (0x878, 2, 0x16, 0x4B, 0x4D),   // vehicle look left / right: NumPad 4 / 6
            (0x8AC, 2, 0x17, 0x50, nil),    // vehicle look back: NumPad 2
            (0xA4C, 3, 0x2B, 0x12, nil),    // get in vehicle: E
            (0xA80, 3, 0x2C, 0x4B, 0x4D),   // on foot look left / right: NumPad 4 / 6
            (0xAB4, 3, 0x2D, 0x48, 0x50),   // on foot look up / down: NumPad 8 / 2
            (0xAE8, 3, 0x30, 0x0F, nil),    // draw / holster: Tab
            (0xB1C, 3, 0x31, 0x4C, nil),    // shoot: NumPad 5
        ]
        for (at, page, action, first, second) in keys {
            guard data.count >= at + 52, data[at + 8] == page, data[at + 12] == action else { continue }
            data.replaceSubrange((at + 20)..<(at + 24), with: [first, 0, 0, 0])
            if let second { data.replaceSubrange((at + 36)..<(at + 40), with: [second, 0, 0, 0]) }
        }
    }

    static func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in MainActor.assumeIsolated { tick() } }
    }

    private static func tick() {
        guard let d = try? Data(contentsOf: file), let b = d.first else { return }
        guard Int(b) != last else { return }
        last = Int(b)
        var v = Int(b) & 0x0F
        let screen = Int(b) & 0x10 != 0   // the game has an in-game menu or cutscene open (v296)
        // 3 = neither on foot nor in a vehicle: a story has just started. Tanner is standing.
        let noControl = v == 3
        // A story opens with a cutscene and Tanner standing; free roam opens seated in a car with none.
        if v == 0 { storyScene = false; hadControl = false }
        if v == 1 || v == 2 { hadControl = true }
        if noControl && screen { storyScene = true }
        if noControl { v = storyScene ? 1 : 2 }
        DRIV3RModes.cutscene = false
        DRIV3RModes.returnIcon = nil   // the game changed state: the layout follows it again
        if DRIV3RModes.current == .map {
            DRIV3RModes.beforeMap = v == 2 ? .car : (v == 1 ? .foot : .menu)   // where the close button goes back to
            return
        }
        // Cutscenes get the short layout; menus, the mission-end screen included, keep the arrows.
        let igcs = Int(b) & 0x20 != 0     // that screen is a cutscene (v311)
        let menuUp = Int(b) & 0x40 != 0   // an in-game menu is open (v313): it needs the arrows
        if screen && !menuUp && (igcs || (noControl && !hadControl)) {
            DRIV3RModes.beforeMap = v == 2 ? .car : .foot
            DRIV3RModes.cutscene = true
            DRIV3RModes.set(.menu)
            return
        }
        if screen && v != 0 {   // includes a later screen with neither flag set
            DRIV3RModes.beforeMap = v == 2 ? .car : .foot
            DRIV3RModes.returnIcon = v == 2 ? "wheel" : "foot"
            DRIV3RModes.set(.menu)
            return
        }
        switch v {
        case 1: DRIV3RModes.set(.foot)
        case 2: DRIV3RModes.set(.car)
        default: DRIV3RModes.set(.menu)
        }
    }
}

// MARK: - The starting profile (the owner's new profile, ProfileData md5 a4550cfa236d4aeb20dc76f01128f32a)

enum DRIV3RStartProfile {
    static let base64 = "AAAAAJqZGT8AAIA/AQCD3wAAAAAAAAAAAQAAAACsg98AAAAAAAAAAAIAAABkAAAAZAAAADwAAAAArIPfAAAAAAAAAAAAAIPfoayD36Gsg9+hrIPfoayD36Gsg9+hrIPfoayD36Gsg9+hrIPfoayD36Gsg9+hrIPfoayD36Gsg9+hrIPfAACD36Gsg9+hrIPfoayD36Gsg9+hrIPfoayD36Gsg9+hrIPfoayD36Gsg9+hrIPfoayD36Gsg9+hrIPfoayD31AAcgBpAG0AYQByAHkAIABTAG8AdQBuAGQAIABEAHIAaQB2AGUAcgAAAIPfoayD36Gsg9+hrIPfoayD36Gsg9+hrIPfoayD36Gsg9+hrIPfoayD36Gsg9+hrIPfoayD36Gsg9+hrIPfoayD36Gsg9+hrIPfoayD36Gsg9+hrIPfAAAAAESsAAChrIPfAAAAAAAAAAACAAAAAACAPgAAAAAAAAAAAQCD3wEBAQEArIPfMgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAIPf5wMAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGsg98AAAAAIQAAAAAAAAA5AAAAAAAAAABAAAAAAAAAOQAAAAAAAAAAQAAAAAAAAAAAAAD/////AAAAACAAAAAAAAAAHAAAAAAAAAAIEAAAAAAAAFIAAAAAAAAACBAAAAAAAABBAAAA/////wAAAAAUAAAAAAAAAC4AAAAAAAAAAEAAAAAAAAAuAAAAAAAAAABAAAAAAAAAJwAAAP////8AAAAACgAAAAAAAABHAAAAAQAAAAMAAAAAAAAARwAAAAEAAAADAAAAAAAAAAIAAAD/////AAAAAAsAAAAAAAAATwAAAAEAAAADAAAAAQAAAE8AAAABAAAAAwAAAAEAAAADAAAA/////wAAAAAMAAAAAAAAAEsAAAABAAAAAAAAAAAAAABLAAAAAQAAAAAAAAAAAAAABAAAAP////8AAAAADQAAAAAAAABNAAAAAQAAAAAAAAABAAAATQAAAAEAAAAAAAAAAQAAAAUAAAD/////AAAAAA4AAAAAAAAASAAAAAEAAAABAAAAAQAAAEgAAAABAAAAAQAAAAEAAAAGAAAA/////wAAAAAPAAAAAAAAAFAAAAABAAAAAQAAAAAAAABQAAAAAQAAAAEAAAAAAAAABwAAAP////8AAAAAEAAAAAAAAABJAAAAAQAAAAIAAAAAAAAASQAAAAEAAAACAAAAAAAAAAgAAAD/////AAAAABEAAAAAAAAAUQAAAAEAAAACAAAAAQAAAFEAAAABAAAAAgAAAAEAAAAJAAAA/////wAAAAAJAAAAAAAAAFIAAAAAAAAABhAAAAAAAABSAAAAAAAAAAYQAAAAAAAACgAAAP////8AAAAAEgAAAAAAAABMAAAAAAAAAAcQAAAAAAAATAAAAAAAAAAHEAAAAAAAAAsAAAD/////AQAAABkAAAABAAAAHwAAAAEAAAABAAAAAAAAABEAAAABAAAAAQAAAAEAAAAMAAAADQAAAAEAAAAaAAAAAQAAAB4AAAABAAAAAAAAAAAAAAAgAAAAAQAAAAAAAAABAAAADgAAAA8AAAABAAAAGwAAAAEAAADJAAAAAQAAAAUAAAAAAAAA0QAAAAEAAAAFAAAAAQAAABAAAAARAAAAAQAAABwAAAABAAAASwAAAAEAAAACAAAAAAAAAE0AAAABAAAAAgAAAAEAAAASAAAAEwAAAAEAAAAdAAAAAQAAAEgAAAABAAAABAAAAAAAAABQAAAAAQAAAAQAAAABAAAAFAAAABUAAAABAAAAGAAAAAAAAAAqAAAAAAAAAABAAAAAAAAAHQAAAAAAAAAAQAAAAAAAABYAAAD/////AgAAAB4AAAABAAAAHgAAAAEAAAAAAAAAAAAAACAAAAABAAAAAAAAAAEAAAAZAAAAGgAAAAIAAAA8AAAAAAAAAABAAAAAAAAAAhAAAAAAAAAsAAAAAAAAAAIQAAAAAAAAGwAAAP////8CAAAAPQAAAAAAAAAAQAAAAAAAAAMQAAAAAAAALQAAAAAAAAADEAAAAAAAABwAAAD/////AgAAAB8AAAABAAAAAEAAAAEAAAABAAAAAAAAAABAAAABAAAAAQAAAAEAAAAdAAAAHgAAAAIAAAA+AAAAAAAAAABAAAAAAAAAABAAAAAAAAAhAAAAAAAAAAAQAAAAAAAAHwAAAP////8CAAAAPwAAAAAAAAAAQAAAAAAAAAEQAAAAAAAALwAAAAAAAAABEAAAAAAAACAAAAD/////AgAAACIAAAAAAAAAEQAAAAAAAAAEEAAAAAAAACgAAAAAAAAABBAAAAAAAAAhAAAA/////wIAAAAjAAAAAAAAACoAAAAAAAAABhAAAAAAAAArAAAAAAAAAAYQAAAAAAAAIgAAAP////8CAAAAJAAAAAAAAAA5AAAAAAAAAAcQAAAAAAAAOQAAAAAAAAAHEAAAAAAAACMAAAD/////AgAAACUAAAAAAAAAHwAAAAAAAAAFEAAAAAAAADUAAAAAAAAABRAAAAAAAAAkAAAA/////wIAAAAmAAAAAAAAACEAAAAAAAAACRAAAAAAAAASAAAAAAAAAAkQAAAAAAAAJQAAAP////8CAAAAJwAAAAAAAAAjAAAAAAAAAAoQAAAAAAAAIwAAAAAAAAAKEAAAAAAAACYAAAD/////AgAAABUAAAAAAAAALwAAAAAAAAAAIAAAAAAAABQAAAAAAAAAAEAAAAAAAAAoAAAA/////wIAAAAWAAAAAQAAABAAAAAAAAAAAEAAAAAAAAASAAAAAQAAAAIAAAABAAAAKQAAACoAAAACAAAAFwAAAAEAAAAtAAAAAAAAAAEgAAAAAAAAAEAAAAAAAAAAQAAAAQAAACwAAAArAAAAAgAAADcAAAAAAAAAyAAAAAEAAAABAAAAAQAAAMgAAAABAAAAAQAAAAEAAAAtAAAA/////wIAAAA4AAAAAAAAANAAAAABAAAAAQAAAAAAAADQAAAAAQAAAAEAAAAAAAAALgAAAP////8CAAAAOQAAAAAAAADLAAAAAQAAAAAAAAAAAAAAywAAAAEAAAAAAAAAAAAAAC8AAAD/////AgAAADoAAAAAAAAAzQAAAAEAAAAAAAAAAQAAAM0AAAABAAAAAAAAAAEAAAAwAAAA/////wIAAAA7AAAAAAAAABwAAAAAAAAABBAAAAEAAAAcAAAAAAAAAAQQAAABAAAAMQAAAP////8DAAAAKQAAAAEAAAAfAAAAAQAAAAEAAAAAAAAAEQAAAAEAAAABAAAAAQAAADMAAAAyAAAAAwAAACoAAAABAAAAHgAAAAEAAAAAAAAAAAAAACAAAAABAAAAAAAAAAEAAAA0AAAANQAAAAMAAAArAAAAAAAAACEAAAAAAAAACRAAAAAAAAASAAAAAAAAAAkQAAAAAAAANgAAAP////8DAAAALAAAAAEAAAAAQAAAAQAAAAIAAAAAAAAAAEAAAAAAAAAAQAAAAQAAADcAAAA4AAAAAwAAAC0AAAABAAAAAEAAAAEAAAAFAAAAAAAAAABAAAABAAAABQAAAAEAAAA5AAAAOgAAAAMAAAAwAAAAAAAAAABAAAAAAAAAASAAAAAAAAAPAAAAAAAAAAoQAAAAAAAAOwAAAP////8DAAAAMQAAAAAAAAAAQAAAAAAAAAAgAAAAAAAATAAAAAAAAAALEAAAAAAAADwAAAD/////AwAAADIAAAAAAAAAEAAAAAAAAAAMEAAAAAAAABAAAAAAAAAADBAAAAAAAAA9AAAA/////wMAAAAzAAAAAAAAABMAAAAAAAAADRAAAAAAAAATAAAAAAAAAA0QAAAAAAAAPgAAAP////8DAAAANAAAAAAAAAA5AAAAAAAAAA4QAAAAAAAAOQAAAAAAAAAOEAAAAAAAAD8AAAD/////AwAAADYAAAAAAAAAHQAAAAAAAAAPEAAAAAAAAB0AAAAAAAAADxAAAABJeQBAAAAA/////wAAgD8ZAAAAMQA1ADYAMAB4ADcAMgAwACAANgAwAEgAegAgADMAMgBiAGkAdAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABgGAADQAgAAPAAAABYAAAACAAAAAQEBCgIAAAABAW0A"
}

// MARK: - What is written onto the game's entry

enum DRIV3RDefaults {
    /// Sets everything the player never has to visit BCD's settings for. Runs before every start, so the entry that
    /// build 1022 saved gets it too.
    static func apply(_ entry: inout LibraryEntry) {
        let quality = DRIV3RQuality.current
        entry.touchControls = true
        entry.controls = DRIV3RControls.list(.menu)
        entry.controlLayout = nil
        entry.controlOpacity = 0.25
        entry.controlSize = 1.0
        entry.orientationLock = "landscape"
        entry.controllerMode = "dinput"
        entry.resolution = quality.resolution
        entry.fpsMode = quality.fpsMode
        entry.config = "# DRIV3R defaults, written before every start\n"
            + "env.MADEIRA_TOUCH_MOUSE = 1\n"
            + "env.MADEIRA_DIRECT_CURSOR = 0\n"   // no pointer drawn over the game
            + "env.WINEDLLOVERRIDES = dinput8=n,b\n"   // the game's own dinput8.dll (the ASI loader) runs scripts\\*.asi, incl. the in-car plugin
        // Touch the screen where you mean: no pointer to push around, no hold-for-mouse.
        InputSettings.shared.directTouch = true
        InputSettings.shared.relative = false
        InputSettings.shared.touchMode = false
        writeFeel(for: entry)
        setenv("MADEIRA_DIRECT_CURSOR", "0", 1)
        let path = entry.windowsPath
        if Thread.isMainThread { MainActor.assumeIsolated { DRIV3RAuto.install(windowsPath: path) } }
        else { DispatchQueue.main.sync { MainActor.assumeIsolated { DRIV3RAuto.install(windowsPath: path) } } }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                DRIV3RAuto.start()
                DRIV3RModes.windowsPath = path
                DRIV3RModes.current = .menu
                DRIV3RModes.apply()
            }
        }
    }

    /// BCD keeps a game's touch feel in Application Support/bcd-session-feel.json, keyed by its Windows path.
    private static func writeFeel(for entry: LibraryEntry) {
        guard let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(BCDSessionFeelFile.name) else { return }
        var all = BCDSessionFeelFile.decode(try? Data(contentsOf: url))
        let key = BCDSessionFeelFile.key(forWindowsPath: entry.windowsPath)
        var feel = all[key] ?? BCDSessionFeel()
        feel.floatingSticks = true      // the thumb lands anywhere in a stick's zone
        feel.touchMouse = "1"           // a touch that misses the buttons is a touch on the game (menus)
        feel.controlColor = "white"     // plain white controls
        feel.hideAfter = nil
        all[key] = feel
        guard let data = BCDSessionFeelFile.encode(all) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}

// MARK: - Camera speed and menu taps

/// How far the right stick is pushed for a given thumb movement. Half to start.
enum DRIV3RLook {
    private static let key = "driv3r.look"
    static var scale: Double {
        get {
            let v = UserDefaults.standard.double(forKey: key)
            return v > 0 ? min(max(v, 0.25), 1) : 0.5
        }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// A stick's zone covers much of the screen, the game's menus included, so a short tap that never moved is passed to the game
/// as a touch at that spot. The spot is worked out exactly as BCD's own direct touch does it: the touch's place in the game
/// view, mapped by the game view's own `mapPoint` (picture size, black bars and all). No pointer is shown or kept.
@MainActor enum DRIV3RTap {
    static func send(_ touch: UITouch) {
        guard DRIV3RModes.current == .map else { return }   // a tap never clicks in the menus or in play (v291: it fired the gun)
        guard let game = MetalBackedView.keyboardTarget else { return }
        let (x, y) = game.mapPoint(touch.location(in: game))
        winios_post_touch_move(x, y)                  // the game sees the spot first, so a menu entry lights up under the finger
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { winios_post_touch_down(x, y) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { winios_post_touch_up(x, y) }
    }
}

// MARK: - Start screen

/// Replaces BCDStartingScreen: the logo on black and one plain line. A failure stays visible, in plain words.
struct DRIV3RStartingScreen: View {
    @ObservedObject var feed: BCDStartingFeed
    let insets: EdgeInsets
    let act: (BCDStartingAction) -> Void

    var body: some View {
        let info = feed.info
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 18) {
                if let logo = DRIV3RLogo.image {
                    Image(uiImage: logo).resizable().scaledToFit().frame(maxWidth: 360, maxHeight: 150)
                } else {
                    Text("DRIV3R").font(.system(size: 44, weight: .black)).foregroundStyle(.yellow)
                }
                if let failure = info.failure {
                    Text(failure)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 520)
                    if info.canClose {
                        Button("Close") { act(.close) }
                            .buttonStyle(.borderedProminent).tint(.red)
                    }
                } else {
                    ProgressView().tint(.white)
                    Text("Starting").font(.system(size: 15, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                }
            }
            .padding(.horizontal, 24)
        }
    }
}

// MARK: - Menu button, pause and settings

/// Replaces BCDMenuButton. It keeps BCD's place for the button (the top right corner, which the player can drag).
struct DRIV3RMenuButton: View {
    let dragging: Bool
    let open: () -> Void

    /// Draws nothing: BCD's corner place covers the weapon display. The gear in our own layouts opens the menu.
    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .allowsHitTesting(false)
            .onAppear { DRIV3RModes.openMenu = open }
    }
}

/// Replaces BCDInGameMenu: pauses the game, and offers Resume, Graphics quality, Licences and Quit.
struct DRIV3RPauseMenu: View {
    let insets: EdgeInsets
    let close: () -> Void
    @State private var quality = DRIV3RQuality.current
    @State private var look = DRIV3RLook.scale
    @State private var showLicences = false
    @State private var confirmQuit = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    if let logo = DRIV3RLogo.image {
                        Image(uiImage: logo).resizable().scaledToFit().frame(maxHeight: 96)
                    }
                    if showLicences { licences } else { main }
                }
                .frame(maxWidth: 440)
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(.white)
        .onAppear { BCDPauseLive.pause() }
        .onDisappear {
            BCDPauseLive.resume()
            DRIV3RModes.apply()
        }
        .confirmationDialog("Quit the game?", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("Quit game", role: .destructive) {
                // v294: DRIV3R ignores the close request (it only resumed), so the app closes at once, like any game.
                BCDSessionRecorder.closingOnPurpose()
                exit(0)
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var main: some View {
        VStack(spacing: 14) {
            Button { close() } label: {
                Text("Resume").font(.system(size: 17, weight: .semibold)).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent).tint(Color(red: 237 / 255, green: 205 / 255, blue: 42 / 255))   // the logo's yellow

            VStack(alignment: .leading, spacing: 8) {
                Text("Graphics quality").font(.system(size: 15, weight: .semibold))
                Picker("Graphics quality", selection: $quality) {
                    ForEach(DRIV3RQuality.offered) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: quality) { _, new in DRIV3RQuality.current = new }
                Text("Applies the next time the game starts.")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text("Camera speed: \(Int((look * 100).rounded()))%").font(.system(size: 15, weight: .semibold))
                Slider(value: $look, in: 0.25...1, step: 0.05)
                    .tint(Color(red: 237 / 255, green: 205 / 255, blue: 42 / 255))
                    .onChange(of: look) { _, new in DRIV3RLook.scale = new }
            }

            Button { showLicences = true } label: {
                Text("Licences").frame(maxWidth: .infinity, minHeight: 40)
            }
            .buttonStyle(.bordered).tint(.white)

            Button(role: .destructive) { confirmQuit = true } label: {
                Text("Quit game").frame(maxWidth: .infinity, minHeight: 40)
            }
            .buttonStyle(.bordered)
        }
    }

    private var licences: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Licences").font(.system(size: 17, weight: .semibold))
            Text("Includes work from BCD by thebcd69 (https://github.com/thebcd69/bcd-games).")
                .font(.system(size: 13))
            Text("This app is free software under the GNU General Public License version 3, with the additional terms of BCD's section 7. Its source and build recipe are at https://github.com/b4ttycre4se/wipport.")
                .font(.system(size: 13)).foregroundStyle(.white.opacity(0.8))
            Button { showLicences = false } label: {
                Text("Back").frame(maxWidth: .infinity, minHeight: 40)
            }
            .buttonStyle(.bordered).tint(.white)
        }
    }
}

// MARK: - Button faces

/// Thin see-through circle with a white picture: about 40% at rest, 80% while pressed.
struct DRIV3RFace: View {
    let name: String
    let diameter: CGFloat
    let down: Bool

    var body: some View {
        ZStack {
            Circle().fill(Color.white.opacity(down ? 0.2 : 0))
            Circle().strokeBorder(Color.white, lineWidth: 2)
            if let image = DRIV3RGlyphs.image(name) {
                Image(uiImage: image).resizable().scaledToFit().frame(width: diameter * 0.6, height: diameter * 0.6)
            }
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.8), radius: 2)
        .opacity(down ? 0.9 : 0.6)
        .allowsHitTesting(false)
    }
}

/// The on-foot movement stick: a ring and a knob.
struct DRIV3RStickFace: View {
    let diameter: CGFloat
    let down: Bool
    var knob = CGSize.zero   // where the thumb has pushed it

    var body: some View {
        ZStack {
            Circle().strokeBorder(Color.white, lineWidth: 2)
            Circle().strokeBorder(Color.white, lineWidth: 1.5).frame(width: diameter * 0.45, height: diameter * 0.45).offset(knob)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.8), radius: 2)
        .opacity(down ? 0.9 : 0.6)
        .allowsHitTesting(false)
    }
}

enum DRIV3RGlyphs {
    static func image(_ name: String) -> UIImage? {
        guard let text = png[name], let data = Data(base64Encoded: text) else { return nil }
        return UIImage(data: data)
    }
    private static let png: [String: String] = [
        "left": "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAE10lEQVR42u2dv6sUVxTHP7M7KlbpHmInhheJRowgNmpAJfD+g9cE0YDaxEqs0gS1ERt/NJJgsAiWdnaviZUhsZFALBQhkBB/EIiGaNydsdhzeddxH29Wd849s3MObLG7w76553vP93vOvWfuy8qyxC2d9dwFDoAD4OYAOABuDoAD4OYAOABuDoAD4OYAOABuDoAD4OYAOAAds0zbJw7AsuVACRTAOgdAdxJmwADYAFwENmn5p8sAZEBfZnwJHALuAjuB38Q3hUbYddH6wFBeu4GzwAH57osIoOZnQce6IkLEF8AHwGngOLBGKOghsB14IdeVWjfUJbopgEXgJ+Arcf7/wgY/AP/JtaVHwHTpBmAbcA5YkPcD+R6Z9Z8ADwSwQuPm8g7QzVDo5iRwClgbOTeX7/vAEnBfS3xnGYBQTIVZvwh8A8xHgPQr1wNc0RTfWaWgOnQTO7iU938CHwHP5H3pEfBuxdRqdFO1oXx+XZyfC1AeARNmN4OadFO1Uq7ZAfyqzf9tT0NDqjgQh1+X17x8Vq7i/KEAeCuV89tKQXF2s1ao5qRQT3DqJOP6NvpddQDaREFVulkQkd1Wk25YQXzngX+1Kt+2UtA4urkpzh/WoJtx9IP8znPNyrdtERCv3VTppniPSZRcfNugAfmU6Gbc7O+nFl/LFNSPCqdp0E0d8U0nbIYoKBbZNYyWiU9PgW5Miq+lCMgqIntA6OFilFr2pnSvZsTXSgTEazcbgTPA4chZPaa7OGZGfFOL8Di6+RqYEydNi+ers78H/GjF+SkAiJeKA92cZbQvG4Q3p7kl4Qy4lrLyTUlB8YA16KZKPQBPgY+BJ6nFVzMC4lmvRTfj6CcHbgCPK9oz0wCEYiq0f1xQpJtx0fcdyjteqdLQuNtsTlLKW+L8UExp6U9YIf0F+JnljRtmOQIC1x+RYmpj9Hk/wTgzmf2FjLmwAsC0RTjM/P3C8/uURHa1yvd3yf3/tiK+TVJQxmiDe1eFAlJwb3D0PxaWHTQAKIT3LzPqMP5eKKcXcb/2+ApgK/C5UsZlQoT7wF+iAQeB2yy3hAwSRcFRixHQZCFWZ7mhpwhAktbDVBEQBh6aoV4Bl4BPhZYyRVoKaed6Rq3nWsCbWoqotguutAbUlBVyDw8kCl5YoSOtmVDyZsvIErAXOAE84s3ns5oaZwlsFvDNRIH2TaSkpfCbxyyJccoNGW1aMinGKcNQm5ZMirGlTXmN7UlzYmypLWUY1Q5/NFTEmRNja31BdWlp+J5/w4wYW29NbIKWTImx9ebclWhpKaKlSdNWU2Lctvb0OG2tbvZM0i9qRozb9IRMGTk5A65KEXdJirqw8FfWHLcJMW7jI0rxnvIjEei9Qkv5BLRkQoxn4SG9d6UlE2Lc9rMiyko2NAktmRDjWXtQO36oo3oMzbi0NbkYz9ppKYMobb0tKeuXksLGaasZMZ7F42ompaWkYtyF42rq0FIyMe7CgU11aOlVKjHu4pFloSNjjlGXhh9ZpmjFKkXch8BnmlGQdfhfGVaLuEPAeeAesAelJ2i6fG5oNVu6JiJ8B9gizu95BKTJltYBL52C0tCS6npQ7j5/i5ZUZ6Qf3m0gL3ZzABwANwfAAXBzABwANwfAAXBzABwANwfAAXBzABwAt4btNTrH2SuFU14FAAAAAElFTkSuQmCC",
        "right": "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAE/UlEQVR42u2dPagcVRTHf3d2k7wQJIghmCKQDzGCVkJIFVIogr2FTQhGiJXaiCAxWJhKrF4VSchHEWJnZxpNEYXwQj5EY4hC2oeJVfwg6NuZtdhzeJfR/XJn7r0zc06zO/N4O7vnf87/f86dc3fdcDjELJ5l5gIDwAAwMwAMADMDwAAwMwAMADMDwAAwMwAMADMDwAAwMwAMgBqu58ztcQDYBBTAEOib68MBoNfYDSwDTwMDyYTMAKjfCrnOPeBF4AfgiGRCAfS6TEuhIlAdfBLYBpwHvgIOALmA0esiAC7QVIQCsAR8D+wSHVgDTgEngEdeQBSWAdWaRvhj4KI4/29gA/A2cB14XRzfKVpyAeeCMgFij+jAkpzPvaroMvA+cEeOe/J3y4CKxNgB94Gv5XkhztfIfxW4CXwMbBXnZ22ulkJ/MKWVz0rH6uQc2Ah82BVacoFHE53Q0BPAT8AOOXYlvegMLYXOAO2CfwcueRpQBmkaLfXaQksuwnBuJo59HvhuBmrJvR7hZ+Aj4HM57nt9hGXAnJ3xj8A34vxJlNITBw+AZyVzLsnzQdObuCzydU/PoR1KS7mI83UR641NrpZcpP0BSjlbhFb+S4yZkZbuiEhfbiItxYoYpY0/JogxM9BSDrwAfNlUWnIRd8jMK8aTNEVf7xHwKfCJLHUkv7YUkzPnFeNJn0GbuK1Srt6U8rXwum0DoAIxXoSWSJGWXORNeouK8ay0dILRsvdaaiIdOwMWFeNZaWlZaO6lkki7rmdAlWI8CeTCo59z0j+serSUdzUDymJ8tcIs8Gmux/pExhvAbUY3gjawvvDnugqA/z4u1OgInUkaANtToSWXyE55/dDbgLvAU6XzdWjPJFrKQvUOqWTAUN7Lr8AXC/QEVdFSsBtALqHvilCH7AeuBQ6QgdesrQDvyiNyftD2DFDhdcAN6WTrzgLf+l4Td0C0YVm0otYpvtSWb5V7z0SoSnxa0nGZ28BRTzNaTUG+6D4pPcHOijrjRUX6KqOpvitVg5FaBmg0/An8VjoXOhB8CtwP7KsjEFJbJdSu9BXpjAviDA6US9QPgAdd0ACN9mORon/gacEK8LJowANqWklNSQPGjS6G4P/Co52HwvdBVk9ToqBMIvAwsLlUm4ekm/JC3aDON5DaUsSSRP8erzsO1XwdZzSzSqlLrr0BSSX6c0YLY3trFl+lm/4Eugm2PJ0KABppb9UovtHpJlUKCiG+SdBNqmWoAqDim1fofH9b7EPgHeCgOL/vNVvRojCVm/JVi2/StyFTygCNfhXfKpw/rplaZX2NP5n9BbFFuErx1QHdJKqbJlBQVeLbGLpJjYIWFd+h9z89Edak6SalDFhUfP3x9FVGk29nUygrm6IB/7fz9Tfw6S77k8L5znvdxlgsAOYVX5/n+0I3x/n3jfPG7Z6MtUlvHvFtDd2kkgGzLjtPoxtHC/YLx9ioPU18y2XlOLpphWWR6Gdc5+uXlavAm1JarnhlZWucH4OCxolvJ+gmNgWNE9/O0E1sCip3vmtdo5uYGTDtK8vKdNOZryzrB4z+HDgEPDOFbjr1036hMkCHbr9lNOL3HqPdMK1oplLPAHX+c8At4DXgl7ZXNylWQZuAv7pS3aTaCWslZD/hGqkRK8zlcZcizAwAA8DMADAAzAwAA8DMADAADABzgQFgAJgZAAaAmQFgAJiFt38AI9XgRGHDO7QAAAAASUVORK5CYII=",
        "gas": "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",
        "brake": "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",
        "handbrake": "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",
        "horn": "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",
        "camera": "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAENklEQVR42u2dO4gUWRSGv3qMRuLMCCaCoZGoKGKmgSgqoqGKgqiBGPmARUFBZTdaIzVXAwNTQUURzcRARRYWRGMfaKCjJrLd1WXQ59LVRc1M13RVddX2/0PR0w+q7znfveeeW3XutBfHMdLo5MsFAiAAkgAIgCQAAiAJgABIAiAAkgAIgCQAAiAJgABIAiAAkgAIgCQAAiAJgABIxSos4BxeQ0B2gNqVAXpDlCb65vyoQR0uMAidpo8AP2HENLDajKurIuA18DOj/WWE9E6ZAAIzaBVwDtgDLGtA738PPASuAO8SdhQSScz5uc+XNwS5nrPRjJnOS7wGCcdXYAfwoqCRkAS5ElgOvDQo8aCNyuP8tcAjc37LvsRvwBFbe6et/WvNHn8Ix7tevwg4DPwD7Eu8X3gaGgDXgCmgDUwY6SbIs/a2rf3XFjhv+QnHd4D9wCvgFjAJ/ChjEna9fwOw2b48zEjzmrDeCa39m4F15rxBQlE6zm8D/rBHgF/A4rxQ8wLYYs/jhi/qXPu3DADAM6e2zfmrgfPW85MdL1xINMibBU1lGOJZenfIHgeafCoKOTGwBLhtj3HKSVMD9vg2sAL4EzhoMd8t7IJhIkBeAO1ZXm8BD+Z4f9RrnVZOe1xmEwFLgdPACctw3LoiKKpxeXvVbK9PAt9qOAIm52l31krZZTaHgLO25nGO94tcdIYFGux6TN0ADLI48lP5/E7gb4v3bqQEZaz2Q8ZbboL9z55vtR6/LdGpvDL9NO4AWubkNcAp4EhqQi39+lY4xj0fmx/+sl4f0rtSWtmFxXEF4Bx8JgEjKivOF3kp4v84EqJUPl95jjzuGul9DN0THrEEQAAEQBIAAZAEQAAkAahcsQCMVu6eQUcARqMv9N/7jQWgGrl7wVeB3cAbuteEPHsvFoBqtBi4T7fe6RjwgV55SSUjQpNw75bkDWA9cNlCU0AF5fdKQ/srHb4AlwzETQMT2CQd1R1AUONjkJGQvAH/AThqoekO/VUTnVECiOd4fYZeFVlUg8O1Y2aedqeft+lVS/wLHAC2A0/or4guZH4IC/r8BLCL+pYmTuS0J06EJoDHdhylWyWXrhfyqgIwk2EkZuTdhiy85rInrWR5Sscm6tvAceAC/aWKcZkhyDXkHt1aGn+Wz9T1yLI7MnsYIK5HqYzpOt1aokvA92EypjwAfLp7q57b3+2Mc9X1SC/CfOCp2ZNnm1KUmB8+W8q6yTKmFr3a0lKzoJN0i3Bd1XFTfoLDbVEKrf0nhjhPMmN6m8iYns0x32THxDHcpPcJ2Etxm/TS+6WX23qiFADQ/G2qF4GPFL9XeEHnW+hOeW3Unj/9LRVA1tBrglw6WZt5yyvgZ6z0zzpGDECqycU4SQAEQBIAAZAEQAAkARAASQAEQBIAAZAEQAAkARAASQAEQBIAAZAEQAAk02/meFbum6EkwQAAAABJRU5ErkJggg==",
        "car": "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",
        "crouch": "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",
        "jump": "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",
        "shoot": "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAE+klEQVR42u2dTYgcRRiGn+qZFZTsgiK6NxH8uwgxqCjKevBgUDD4k5M3F//O3jx7DuamB9eTiJ6UoETN+ger0ejJBVkE9SJGhKgJetid6fbQXzGVcbLT3VWzs51+X2iyy2aqe76nvreqvqqddUVRIM1PmUIgAAIgCYAASAIgAJIACIAkAAIgCYAASAIgAJIACIAkAAIgCYAASAIgAFJ69SNe6xS+S6qYJYDMbqATXZdWDxjOAoADcvv6aoOgTBj1egf8bcHPglglAeAbvAs4Dtyq4E+0nV+Bl4F3qkBwFc+Getu5EfjWer+0ux4D3p1mR1mN3l8Aj1vwt4NxQNfFl4/Ns7MYA5as8Uz2s+sA7ICrqsyI6q4Dhgp8rVglX4gp+IljpZWwShECIAmAAEgCIAB16h1SoljVBXAFFSp8ErnFaqr6NWl+DrxkN9ixxUZvjxZog5YF/7MqCzJX4zflfWn1VeC5CYC0Sh5pA3gEOD/NjuoAcEFjR4A7gGuAFyyThpYNs9A28Arw7y6g3ZzHq9ye4SfgLctYN+05XIPPihhv9D7gBGWZOjWE3DJvC7itZVngqnSCJnvCReD7ztLtIeBN4GYj308M4LTdc2HCWOCAA2P3zC395zVrG1a9dz/iBl494AxwD3CScssyFQRvK58yKoUPJoxLbwArQQZeAA4Cf1btiW1eiPk3fQ54EFgLxoTYeXQP+Af4eAJ4H9grgTvNAq+1fxfaMmvKEqZcZj1vFXjNgldEAgD4Afh9Qk/27d8NLNszDCwjNu1Zsv2+eExZisiDdcHzNlUdRCzc/Ou+DuzS2TP3g1nGsbG1SAast6XUkvoBi6DdjQT+nwNvW+/esfZzC/4S8DpwKICfmRWu2ffD/Q6gP4M2/RtfDbw4a9g5cuBpa2fT2lq2qe+LlGeT/Bi0Y//vGPAHNU6nzXWuOoPPjHMWiO+BW4KpZKzOW1uLwVpjPPingQcMVCuOT6bOAN/rDgE3RQa/GBtblsYGfb8O8cE/Y8v/nTmthPfFGOAHwieoeDZySlsugDAIriLw/AXgQ+Cw+b+jRWXz1ACGlJXARxO0fwH4y7KqP+FyZnOrQfBjobfagrz9HIy0H+/r65SFvoeB+4Eb7OcD4EvgI5ui5mOZQlcBeD1jgR9EZsAJ4KxNKdcqgG+lUs2CvO8uAj8C19N8j6CwgfR2a2thrLjlgvvltHybNFUGZBakFQt+U/vxr/vFLij3Ai5bpR6Ej0Z6sX/dhgX+sj+1keIN+pXvIuW+ADTflPGW9R4dUZawjRUrE+QR3u/Lz9+1dVYzTwtKZT9bwG9tW1DNC0BK+/HBXme2G/yXFYBU9uPbKoD321TL2S8WFGs//vfOzlGWnTvh/7EAUtqPD/Ymo5qOMmAP7ccH+4MgGzQN3SP78ZkzBE51yf9jAHj7OZBo9uMoTz5sdcn/YwD4YB9hdCSkqf34SuYpW4T1lAHVB82nEpUyoDz9Bh07ZZ01DFjO6HRCisF8G/iqa/bTNHDefg5TbpTH2E94pPtnLv48IgGYYj9HE9zft3XSsqBHx9T0E7OuA+5ltFM1jACQA190bfrZFECPcq/3SdJ8aJPv8d900f+bAPABWgY+se9jyg8Z5b7vWTpSfv6fpejP2bYrA8KxIOV8PReA+uUDpc4cV8KSAAiAJAACIAmAAEgCIACSAAiAJAACIAlAu/QfR12K+EAREaIAAAAASUVORK5CYII=",
        "reload": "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",
        "cycle": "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",
        "draw": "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",
        "action": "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",
        "map": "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",
        "pause": "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAACjElEQVR42u2dsYrUUBRAz0t2FRVcC6stxFq/wd7awkqw8gNsxG8QbKxWECxs/AArWyuLsVP8BxF1t3N25lrsCxMGdzbJsC+zwzkQwoTceS/3vPeSMHAnRQQyHpUpUIACRAEKEAUoQBSgAFGAAkQBChAFKEAUsPXsjNBmnffRcYDMOp676hqjw3ekvJ+VTEYq/ItYBcyH9HNNCc6AVvIfAI+A6zmx6T/nzvPxT8BL4KinhNSaZU+B+61rXW6vmR0z4D3wdin+fImIElud94+jP58j4kZEVBGROrbXnHswoL2DHFuVyE2JJagZTZeB78AtYNq6F6ziOMc9Ad7kUXzccabdAb62zk9njcXWqnAX+LbGkrlxS1AAV4G9nIjdDglp4ubA7QHC93N81eNpb55j9rOAVGJdpqCE+cA+TgfEHQ9MYOowyy7se0AqGJdG6KcvYr4JiwIUIApQgChAAaIABYgCFCAKUIAoQAGiAAWIAhQgClCAKEABogAFKEAUoABRgAJEAQoQBShAFKAAUYACRAEKEAUoQBSgAFGAAmQbBETBuBihnxstIA1sLxhWWq1eQ1xdKik7BZM/Bf6yKIzaRcY89/H3gDYPWZQf61oBa8ZJPbvDbZoBTeG8I+BVHl01i5qhq7ZLwA/gXf4865jECpgAH1kUCOyy7eaYCYuqvec7MgtWzm1kvwAeAtdWjMymUxPgOfCFfiUkmyKvN4HXwL0zZntTuPUD8Az4WepekEb6M88rnNQD5RQJkY//WkroUPZa7aRTZAfwp3QixhBQ95jazdIwtHhq3/iaRe3QrRVAj5tiXND2Nu4paOwL3djK674JK0ABogAFiAIUIApQgChAAaIABYgCFCAF+AdlHrBO/OrZsgAAAABJRU5ErkJggg==",
        "gear": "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",
        "mouse": "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAACMElEQVR4nO3b0W7CQAxE0Zuq///L6QOKiipKNiQbj+25z61APrsYQQvOOeecc84555yb2Lqua/RzUOor4kGN8FsIABhhKwwAjADBAGCEcADojSABAH0RZACgJ4IUAPRDkAOAXgiSANAHQRYAeiBIA8ADoTKEPMBWVQQZgGVZlr2fqYggAwA9EaQA4IGwB1EJQQ5gqwuCLAD0QJAGgPoI8gBQGyEFANRFSAMANRFSAUA9hHQAUAshJQDUQUgLADUQUgNAfoT0AJAboQQA5EUoAwA5EUoBQD6EcgCQC6EkAORBKAsAYwjREKUBQP975vIAoI3QAgB0EdoAgOZfXLQC2FJCaAkAOgjfdzxIVGeHuK7rOrI7ztT2Bow2+yYYYKCZCAYYbBaCAQ40A0F+CZ9dhLOX6Nmkb8B24o6ePIUP2UaTBRgd4DPSq8GrQ0gCvBraq8GqD3ek218f/xva9lr96VCXZVne/a7qLpC6ARVO9NFkAPaGv/dJ5h0fG8xIBuBdVwxW9XbJA/wd/h5GtlsgDXB0mHunXPEWyAJkO8mfJgcw8rXhmWWsdgukALqc+udkAI4Ov8oylgC4eliZlnE4QJaTOqtQgLPDr7CMwwC6n/ytEIArh599Gd8OcOdAMizj8CV8R8q3oATAmWUbfQtKAOwVPeR3lQE48zLj/5BpnPwfZs0uekHLvjv4tJGXk+ihP9fqBigNfkvuCV3R8y1QHHr5lN92Ouecc84555xzvfsBZ6ZgXcB4Oy4AAAAASUVORK5CYII=",
        "keyboard": "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAABNklEQVR4nO3cy47CMBBFQTKa///lsB7AjyYJdxKq1oBQHxlbRnC7AQAAAAAAAABc0fLOk9Z1Xfd+I1exLEtppqUHG/y82RBTDzL4941C/IxewPC3Gc1vGIBjdZdHq151o/km1ZmVV4Dh91Xn0wzwqqThz3k1p9bKsAeECRAmQNjvHi/SO+v29o2rP2+GFRAmQJgAYQKECRAmQFjp6OUqYt7s/KyAMAHCBAgTIGyXu6CWs9zZHHnXM2IFhAkQJkCYAGEChAkQ5i7oIO6CTkKAMAHCBAgTIEyAsENvQx+d5dc2nzxuWwFhAoQJECZAmABhAoR99BjqNvWZFRDWDFD5qSV/Vb5LKa8AEfqq8xl+Jhv4dr29zx4QNgzg5LLNaH7+Mesgu/5j1iMh2nxiAAAAAAAAAMA/cQerEnhuZe+zXgAAAABJRU5ErkJggg==",
        "list": "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAE7ElEQVR42u2cT4gcRRTGf90zGxBJxJNe1Iv/ICAIQVAQ0Vz0lIsoRi8rLMGTCx71IuQkYk5CIhIvxlz0kIsGxKMmBFQwiH8v6kUvGo0e3J2Z8rDvsbXN9O70n+nuWr8PimF6unuq6qtX9d6rrzsLISD0h1xdIAJEgCACRIAgAkSAIAJEgCACRIAgAkSAIAJEgJAmAZkVoWMCRna/YCUDxiJjj9Hawo6Yd7Df6CY7dq1A9KzGvQbdd23UddxCJbwCzwPHgfvMGn4EPgLeAP5agIQRME1kGgtRu+N6d2oB3kk3AGeBp0rO+wJ4DvhmFxKcyNws6I8ELOBm4E9rT1bXEpoQ4J15FlgFNu1YHo2SCXAAuAo8DFwvjJ7YjF8BngFuNev5Z8CdfyNwJ/ArcB44WXtKCiHUKSP7fCxsYSOU41/7fNWuGUf3yUMIWQjhdEgbp60dedW+rGsBYxvdbwIv2BxYtp5MbXRcBY7Y9xDNnQ8Cn5kFjezcWQJTkHt8U2AFeAi4VHVNqLsIewcdXmDBzO33O4BDwO+Fax6P5tE8WtiS8CKt7jNrx6WqzkPTOGCjwpy3WTKyr++DiDy3dnQWiPl1VxbwAHyEfGteg5uuk3EhmpI2zXxTKT5tBmsHVafPvOEUdD6a72a7rAE58E4UIfv5OfADcMKOr1iDUikrVu8T1o68KgFN3FBfbNaBU9GCVHTHxsD7wNP227TEnT1q8cJtCQVivwDvAp/U6fw2UhExCa/ZiCjibeAl4O9CDECNVMWQ14Ba9W8rFxTMI3rS3MqxuZ0fAh/PSVuUkZlKHqiYD+olFVGWx0k5wZZkNjQ2wzgdHQcqQgcECB3GAYIIEAGCCBABwgAJkCylJwIkS+kxDojTDPNkKbU3rfc72pCleJphFXiWZrIUoih66JjRcy7ItxCnwFvAWsl5V4An2N6KVDa0JQI8AXeKrXT0RrQO+Eh2Wcpl4FG2tzDDnMofNQu6HfjKrGaoOGSW/jNwjgb7AU1lKUdMlrEZQpiVSDZcsvJiiSyFEMJa4rKUtUJ7OpOl+OifsLcs5XO2pBu+R+wj5i7gOzt3EnlSg3dgrP7e7nuosS3ZVJZyf2ExLpsfM+BudspSvKLH7PuE+TtqQ8YoGnzHgNerEjAEb+Ng4guwD8iDXQZift2X0YK7W+VmwPeROxovxBfZKVUJCZVZ5DZfXKAvWiPA/+TcnGPzCMjt3En0ny5XuQycseknj1IZKZTc6n3G2pFXjQn6dkOL6ujjwC2JpC8C8BvwHg3U0UMJxPz4yBbqwPB1QZlNqVN6ej5gGamIFDfwe3tCZhnJuBQzp81GcIuqiBE7RbdZNDqUCe2AgHnTkrCkSHhpJvl/g/aERYAIEESACBD2gRckeXqPcYAe0OjRAvzBuzYfUZIspeLIX0cP6fUmS1mnvcdUJUtZsLj84nAIYWKylOkeb0tZLUhaJEtpQZZyEniZxWQpnwKPsC3nkCyF5rKUB9h798r3ee9la6/gGpKltBaIHWDxTZSVkv+TLKXBdV/v4tnElZsBP9nCmiFZSmMC/E8+WMC/d/nJBTPXUeG4ZCkNfd82X9onWUpFL6Dt11ZKllKDhGW8uDU1T6hXWcoyXl2cEiRLSRmSpfQMyVJ6hrYkRYAIEESACBBEgAgQRIAIEESACBBEgAgQRIAIEDrAf3jCbDyRoa9rAAAAAElFTkSuQmCC",
        "foot": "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",
        "wheel": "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",
        "up": "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAEW0lEQVR42u2dv4tUVxTHP+/ukiLqhjSbtK74g0CWuCmChZDCH5Wdlgt2KbRcsBaLKGmWkKRPn38gSRO0kBBQQbAQdLFUK2VNtTPPYs5lL8Oqu/Puffc893tg2GWGYd/czznn+8733mGbtm1R1IugJRAAAVAIgAAoBEAAFAIgAAoBEACFAAiAQgAEQCEAAuA8GnsIQKXFb+3RCEC/MWcLfwG4br/PDTKLBrgn3FjizAH/AV8BR4Fn9tpYFVD+mkfAGrAMzAM/WRUEVUD5xW+Bw8B94KBl/DxwCfjDKmOkCigL4BawkGT99HONAJQR3i3goj227LlgVbAEXLPfByPIQ2lBUXgPWOs5PNXzW1v4EfA18DgBowrIlP0jy/AlW9gwBQjgE+BXe61RBeRLkjGwAtxN2s5OCzyy1y8Dvw9BkIcAIA5d/wCnk0XeKWLLeWHzwatkWlYL6tB6Vnex+Old0pfAjR1alSpghuRYNOFd3GXSREFuge+Ae54F2XN2RFvhpmX0bifdqA3zwPrUcwKwx9Zz2trPh1rP+95/ZYb37+sWlJptd+3uZ5ZeHsX3lQnycxyadcFpVUazbcUm3jAjyBb43NqYS4vCWwVMm20HMgxVI3v/98Adb7NBcJj9qbGWQ0BjS1u3SdmVKHsC8C6zLcdn3LJ2tmbZ7+Zze2lBHzLbukacDd4AJ4ENL4IcHGX/+8y2HICxtnYLR7tnHipgL2Zb14jzwDngbw+C7AHAXsy2rjE2sE8N+CaVzbrgpPWs9rD4abUdYXv3LOzXCoin2j4DHgFf9NSb092zZSa7Z9UEuSb9mI03mJhtfWVjunv2c+0JuVYFpGbZbeqYZfFvVj3OUgNAk9zl/MvsZlsuQd4AvgH+Z3sf4aNuQdFs+8EWf1TxOuJxlh9rXUffFZCabQ+AT6l7gqH67lmokHXRbDs0JYq17sRge/es92ToE0A0284yMdu87FJ13X0bRAuK9/wHrcyX8HWaOT3OctJ+0kcrCj1m2dimzyP4Oy6SHme5mdwhfRQVEEXtGPCQsmZbjtmg192zvibPwOTMprsdqXdc67oJc/FrLQ0gNdvO4Ph4yNSMsmJzSvHZoGQLmjbbFnusuq6zQTzOcgJ4SUGzLhTOptRsG8p3uNLjLL9Q2KwrVQEezLYcgjwHnAf+KiXIJQB4MdtyzAYNk/2CZVv87GZdKNR6PJhtuVrocQoeZ8ldAd7MtlyCvAl8CzzJLcihQNZ4MttyCfIC8FsJQc4JwKvZ5vpz5WpB3s22XIK8wcSse5NLkEPGLPFstuUS5Phl8GxVkKMChmS2dRXkeJzlFJl2z3IC+HMgfk+O4ewOE8e0OoA4HV6xsX0/xVUmDm+nCbkrgHibtkK+L1QMoRUBvLY21HQR40b/RaluzGe8S2j22dq1OSbiXADGymUfVoRCAARAIQACoBAAAVAIgAAoBEAAFAIgAAoBEACFAAiAQgAEQCEAAqAQAAFQAG8BuUFla+CF4AEAAAAASUVORK5CYII=",
        "down": "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAEa0lEQVR42u2dPWtVQRCGnz33Viraaa2giKD4BWKhWPgT7K0DIulU0B8gWGphJ1gmf8CPQrAQEaIgCAaN2sVYiJ+FeO+1yAwORyUx2T27ezIDtzlNdvfdd97Zd/achMlkgke+aHwJHAAHwMMBcAA8HAAHwMMBcAA8HAAHwMMBcAA8HAAHwMMBcAA8HAAHwMMBcAA8HAAHwCN+DCMCGTbY2k2AcSkAjH0v5wEgyE44DGw1z/q+8wE+A3NmDbIA0AAj4DhwfYNt3nMCgK7B2nZwhLuhjaSgO8BpGcygp4uuc3sInDJzpwQA9gDPZYB9FGUVXWX8XAwAYpShY0ll88A1AaCPojyWuV2TxR/GmGeIdD09yG+LDG6X7JimR4sfgDfAIeCbPIuSPmLRM0hlMLXeyqBgAC7IHIk1v5g7dCS0vAfMCl1HPVj8pPMKkd+QaWRn7ASeAZsqF+SJ/L4CR4DXMpdxzAWLTdUGWAAu9UCQdT5XgVcxqp7UDFBB1l3/WE7J4woFWfP+PHBA0k4U4U3JACtOP4HpmIKVIf0E4DzwI9U8Uu1Ke2K8UaEg6/hngLspxx8SvqaqZ4NtwAtge2LQYwvvJ2Av8CG28HbBAEvhj8BFUyHVIrxXgKUUwtsVAzQGsvA1mHW6+HPAMX77P5OaAajJrBvJuE6JfiXXrqajXVWDWafMvN3V4nfFACvIpZp1uiGWWDbbllrPq2aAFeRSzTrdDBeBxZRVTy4GaAzlgDYDnClEkNtdrtDlmaVrAEoz62yVc4xIXa4SU1C7zCvFrNMu101Z/M7HEzJ8sKkUs852uQ4C31PX/CUwAMox67QwuAB8yTWOXGVgbrNO//5dMnfvQsZvxrXNuh0dnQ3s9ZIDckDsrOwshQE2BahZ19XZwF4vedl11VMSAzTUrHsAnEh8NlDhXRDx/8pv+5mNxoB2SpgmYeepxbopOZVnP5GXAICadXOkNeuUWbMsXzEZUkCXLhTy4VY9G2wGnspJOaYgK8u+sWy2vckpvKUxwKacz1KXx14c3f1XJf83FGKJh8I+XZzCrLNdruMkul7SFwCsWfdUUtJ6zbrOu1w1pqD2bl2QdLHexcrS5aqZAVaQB8Aj1m7W2esl+4D3pQhvyQywgvxDzgZrzdf2esliScJbOgPsCXkE3ALO/qcgW7PvJAXfzCsZAGXndhHk1d6sy97lqj0FtX2bRf7vZl32LldfGGBT0WrNOnu9ZJ8IcFazrWYGtFPKNCubdfZ6yUcqeFetBgBWa9YpM+5L3V/FlfhQyX9RWsmss12u/Sx3uYoV3toYYFPOv8w62+WaJ9JL1M6AP+NvZp32lvUl6uxdrj4yoF2a6gvT4R/PqtlVNQJgzbpGWDErvyK6XH1OQVaQB8ATqfd3A+8o0GxbTU6tLaxZdxk4Cryl0k8jhIr/mafN9dV+HGRIvaFXTKDiL7PUDEDVC19rFdS7cAAcAAfAwwFwADwcAAfAwwFwADwcAAfAwwFwADwcAAfAo4P4BX7+pMGGBS6HAAAAAElFTkSuQmCC",
        "ok": "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAFIklEQVR42u2cvYskRRTAfz0fiYjcGhgKJ4iBmd4EBwaXyIlmmhmoyawiHPgHiJ6hgQpmt2egqRiKsJqYiHCLkYmmJn7BnRt47N1M9zPYV9xzmNmp6q7umd55D5qZnemerfn9uurV124hInhsLgaOwAW4AA8X4AI8XIAL8HABLsDDBbgADxfgAjxcgAvwcAEuwMMFnOsYOYLaUQBD83OlR9qH+JpwrRgC5YrXK0C8BrR755fAY8CLwOPAP8Ah8Ks5R1xAO01OCVwD3lUJIe4BB8B7wHGsBG+C4mMMzIDrwPv62nyh+SmA74AXTF7wXlCmzsoMmCr8mcIdmQPgPvA88Jq+P/QakAf+XOEfKNhCj8Uo9ab+Cbgc0zNyAXHwLwM/aJu+Cj7m/WPgCeD2ulzgTdB6+BPgawOxiLh2HjsmcAHr4R8Cj0byCmODI60Fw3U9IRewfDBl4e/p3byOlZja8WHsOMAFLB/h1oEfej0fA9/rNaX3gtLhX9ReTAp80fPeAm6cMVXhNeAMDqVC/1Ify0j44bz9VPgu4AGDSqEfApcU4DDi2rkm7A+AmzpaLlN++a43QYvwJwZqLPybevePFL6kFsDhN4c/qAN/lwWE750D/tAkYlxARLOrR6UQJ5xOrtWFX9WFv4sCCtNcHACvKNRxxLVB0he54O9aEl6EP63R7BwBV4ATfb1qWqjBjjU7TeFfBe7mgr8rAgrTXDSFf8f0nrLEKINAK7FWV6zlCKtZnyj8WWSbX7YNv0kOsO3pqjmVbYFvV7PmPFi7XQd/2Db8ugLsCs9TWsALwG/AN8BfJGzL6BD+WUuJy+D/DTytj+3dVCKSchR6XBCRT0XkRP4ff4rINT1npI9s4Bjp41TLNReRStZHqY+3RWSinzFss6ypFwz0+FYLWonIzBwhruv5Y4efT0AozBta0HtLvlgpIvf1+XQBSN/gd1LulBwQejw/As+yet+LXaDY12F7aI+7aPNjdzBg+vMDTbRXNfF2Ud6kcUCYO3kEeNL0gnIPeprCT93BEHo1dzcBv85ArIosXJNhfxP4KTsYbE19W+GPu4SfIkC0uTnWghLRLetCQpMdDKEJ3dcJtjBg6zZqJOEriQmu0nNzJ+ZQnokmT5tMN1GezrqhiMhHG5YQ4F+sAb/cFvh1BNgv/+aGJISbYE9EjkwZYn7/bJvg1xVgJUw7lmDh30qAL2Z8sslBYjYB9gs0kfB6Aoxl8GeR8MN5B0Z60XcBTUeepYj8GznyzAl/sC3wcwjoYvgf5p9ywB9uE/xcAtqUUJh889VCW957+DkFtCHBwj9IvPODpM+3GX5uAbkljGvCD+fdEpGHTBPGLghYJqGsIeGSfsZnDeDvLSTwrTza2hdUdy02zOP8rtPeL5O+U7n1ddxtWJSPibHZjfBOwm4E+6c+VeSEYWeL6H0SUJjZytTZUCHyD537DL9tAXZxps6mKBLgd7ODoaW2utXZbjNvv6/Pc0kINeQO8FIf4ddZEasrwS5+5FgjXraO2zv4XQnILWHVInrv4HcpIJeEje5g6GMSzrlWHHo1J5zu0e89/K5rwLqaMNv2HQx97AXFSrC9o2Vb3gdbsYPhnNSAVRJuKNiBeQ/Tu+lyl91OCLASwv9ZeBX42eSJOaf/g+258wh/U0n4rJshyHgGeBj4A/hloSbgAtqLZZDtdAYuoLtuKgu5ABfgce6SsAtwBC7ABXi4ABfg4QJcgIcLcAEeLsAFeLgAF+DhAlyAR/vxH3aguinFVGRkAAAAAElFTkSuQmCC",
        "back": "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAEbklEQVR42u2dsW4TQRCGf6/tlpBU6cMDUBC7ClTIPEGULkK8Cg0vkPdIByIVSJYgKSioItKTgoQQkcbnGwrPwup0iWPf3N2MmZFWl1i2MvN/np3bu7lNh4jg1p4Fl8ABOAA3B+AA3ByAA3BzAA7AzQE4ADcH4ADcHIADcHMADkDAOjysWSN+1wmgywEQj2Ak46Kf0e8Ox1IP5ZpuSUbhAWAdQA7gKgkwVyx+9G2Nf78siUl1BsRvzx6AMYBvAE4BHAIYcoA9heL32Lch+3rKvo85FqpFLyKSHIGPB1RuGRHt83v6wn+7yoi+7LOPZXZQiFFkSAbR5eMuOzzhYHIeEz7+JqJtfm9PgfjRh232LfU15xgmHNNuIdbKQ7IGxOL1CcBjTtli8cqTeXUE4JhTP2tx2skAbAN4l9Sr4lQz5RrwJZlGc001oMMOPQCwdccZTyxy6xzwNgvQUyx++uXa4hhzqVNU6aKSc1B0jzONNiEsIv7fcsmfET2DkwIQp5srACf87ZgqhbCM+HEKOuEYu1KnpNI1IAfwBMDnZFoKczKmyZqwjPh5cmo9YAhia5kgPP0EdvAVgOt7ONpkJlQR/5pjEhW/rpVwl1N2AODtgoHWlQlVxL8E8IKzujtnalWxEp4C6LPDIw6gzUyoKv6IY+lLi1/nxbgJB37cMgQJ8WM2TqxdDc1ahiApfm0LxbovD7cFwYT4TQBoA4IZ8ZsC0CQEU+I3CaAJCObEbxpAnRBMil/XQqzpIgmr4rcJQBICrIrfNgAJCE/5tQ8WxdcAoCqEC/59w6L4WgAsCyH27BR/NiN+G2dBkmdHadOXSfE1AagCwaz42gAsC8Gs+JpqwF014T1mbYLzppqy+nAF4LlW8TVmQFkm7AD4ngh7H/HBn9nRLL5mAP+NaQWQTkEfAWwmRXfutMrHTf5sm81fJgEU1wRrWLwTLbbErKH9DjxTAJZZkN0Vm5Y2SBMAll0Nk2UIwbj4Hcx/ckU1hGBU/FgTLnh0oKcDzxSAqpejn/Fou/nLJACJGzJfeYysQgiGxY8rXA0deKYASN9AzyxDCMbFL7t2ZApCWAHxTUMIKyK+WQhhhcQ3CSGsmPjmIIQVFN8UhLoA9KGjXVASQt8KgC5mj/MMoKNdUALCgGPqagcQMHuQ7SWAI+hpF6wK4Yhjmkpr5g9qr9CD2vHa/Gs+ZtDXq7lsJmSF2DraMiDeFHmI2S5TG8nrWsSvkglRpAsAjwD8hNAWZnXUgB70twsu2wbZk9ZMcreUAOAXgDPcvqGRpnbBRSDEeM44xgCh3VKka0AG4E3i4BT/bpzHefQGeno1ixBukjioEEPg2DLJGuCb9q3Qpn1FCHtENCaiH0R0TkSHRDRUtFnfbZv3DdnXc/Z9zLGIiy+9aV/ZWRHgG7c2thAruySRJ06HpKBptqKfnWSFD0sAUFgLWPu3rY343cRdH6v/L5eaTDe3luc7NwfgANwcgANwcwAOwM0BOAA3B+AA3ByAA3BzAA7ArUb7Azn4W9icjay1AAAAAElFTkSuQmCC",
    ]
}

// MARK: - Own map (v247)

/// The city map drawn by the app from the game's own OVERLAYS/<city>.map, so it is sharp at any zoom.
/// Turned half round from the stored data, which is the way the district names read upright.
/// No player marker yet. If the file cannot be read, the old enlarged pause map stays.
@MainActor enum DRIV3RMapViewer {
    private static let cities = ["miami", "nice", "istanbul"]
    private static weak var shown: UIView?
    private static var city: String {
        get { UserDefaults.standard.string(forKey: "driv3r.city") ?? "miami" }
        set { UserDefaults.standard.set(newValue, forKey: "driv3r.city") }
    }

    static func hide() { shown?.removeFromSuperview() }

    /// The map goes up at once and only once (v258). Leaves the touch controls alone: the pause button is still held down when this runs.
    static func cover() {
        if shown?.superview == nil { show(clearControls: false) }
        shown?.isUserInteractionEnabled = true   // v294: a map reopened while fading out must take touches again
    }

    static var isUp: Bool { shown?.superview != nil }

    /// Takes the map away a moment late (v258). The game needs a few frames to close its own pause screen after Esc;
    /// until then that screen would show for a split second. Touches pass through to the game layout in the meantime.
    static func hideLate() {
        shown?.isUserInteractionEnabled = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            MainActor.assumeIsolated { if DRIV3RModes.current != .map { hide() } }
        }
    }

    static func show(clearControls: Bool = true) {
        hide()
        guard let window = MetalBackedView.keyboardTarget?.window, let map = load(city) else { return }
        let view = DRIV3RMapView(map: map)
        view.frame = window.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        let bar = UIStackView()
        bar.spacing = 10
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.addArrangedSubview(button("Back", on: false) { close() })
        for name in cities {
            bar.addArrangedSubview(button(name.capitalized, on: name == city) { city = name; show() })
        }
        view.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            bar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 10),
        ])
        window.addSubview(view)
        shown = view
        if clearControls { TouchControlsModel.shared.controls = [] }
    }

    private static func close() {
        winios_post_key(0x1B, 1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { winios_post_key(0x1B, 0) }
        DRIV3RModes.set(DRIV3RModes.beforeMap)
    }

    private static func button(_ title: String, on: Bool, _ run: @escaping @MainActor () -> Void) -> UIButton {
        var style = UIButton.Configuration.filled()
        style.title = title
        style.baseBackgroundColor = on ? UIColor(red: 0.93, green: 0.80, blue: 0.16, alpha: 1) : UIColor(white: 0, alpha: 0.7)
        style.baseForegroundColor = on ? .black : .white
        return UIButton(configuration: style, primaryAction: UIAction { _ in run() })
    }

    private static func child(_ folder: URL, _ name: String) -> URL? {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return all.first { $0.lastPathComponent.lowercased() == name }
    }

    private static func load(_ name: String) -> DRIV3RCityMap? {
        let p = DRIV3RModes.windowsPath.replacingOccurrences(of: "\\", with: "/")
        guard p.count > 3, p.lowercased().hasPrefix("c:/") else { return nil }
        let game = LibraryModel.drive.appendingPathComponent(String(p.dropFirst(3))).deletingLastPathComponent()
        guard let folder = child(game, "overlays"), let file = child(folder, name + ".map"),
              let data = try? Data(contentsOf: file) else { return nil }
        return DRIV3RCityMap(bytes: [UInt8](data))
    }
}

struct DRIV3RCityMap {
    var shapes: [(color: UIColor, path: CGPath)] = []
    var labels: [(image: UIImage, rect: CGRect)] = []
    var sea = UIColor.black
    var bounds = CGRect.null

    init?(bytes d: [UInt8]) {
        let h = 0x2000
        func u(_ o: Int) -> Int {
            guard o >= 0, o + 4 <= d.count else { return 0 }
            return Int(d[o]) | Int(d[o + 1]) << 8 | Int(d[o + 2]) << 16 | Int(d[o + 3]) << 24
        }
        func f(_ o: Int) -> Double { Double(Float(bitPattern: UInt32(u(o)))) }
        guard u(h) == 6 else { return nil }
        let draws = u(h + 0x18), table = h + u(h + 0x1C)
        let count = u(h + 0x30), indices = h + u(h + 0x38)
        let vbytes = u(indices - 0x18), verts = h + u(indices - 0x14), stride = u(indices - 0x10)
        guard draws > 8, draws < 64, stride >= 32, count > 0, count < 200_000,
              indices + count * 2 <= d.count, verts + vbytes <= d.count else { return nil }

        // Textures: the first 16x16 one holds the colours, the 256x128 one holds the district names.
        var palette: [UInt8]?, sheet: CGImage?
        var i = 0
        while i + 128 < d.count {
            if d[i] == 0x44, d[i + 1] == 0x44, d[i + 2] == 0x53, d[i + 3] == 0x20 {
                let height = u(i + 12), width = u(i + 16), kind = d[i + 87]
                if palette == nil, width == 16, height == 16, kind == 0x31 { palette = Self.decode(d, i + 128, 16, 16, dxt3: false) }
                if sheet == nil, width == 256, height == 128, kind == 0x33, let px = Self.decode(d, i + 128, 256, 128, dxt3: true) {
                    sheet = Self.image(px, 256, 128)
                }
            }
            i += 1
        }
        guard let colours = palette else { return nil }
        func colour(_ x: Int, _ y: Int) -> UIColor {
            let o = (y * 16 + x) * 4
            return UIColor(red: CGFloat(colours[o]) / 255, green: CGFloat(colours[o + 1]) / 255, blue: CGFloat(colours[o + 2]) / 255, alpha: 1)
        }
        sea = colour(0, 0)

        typealias Vertex = (p: CGPoint, u: Double, v: Double)
        func triangles(_ k: Int) -> [[Vertex]] {
            let r = table + k * 0x38
            let base = u(r + 4), start = u(r + 16), prims = u(r + 20)
            guard u(r) == 5, prims > 0, start + prims + 2 <= count else { return [] }
            func index(_ n: Int) -> Int { Int(d[indices + n * 2]) | Int(d[indices + n * 2 + 1]) << 8 }
            var out: [[Vertex]] = []
            for n in start..<(start + prims) {
                let t = [index(n), index(n + 1), index(n + 2)]
                guard Set(t).count == 3, t.allSatisfy({ (base + $0 + 1) * stride <= vbytes }) else { continue }
                out.append(t.map { j -> Vertex in
                    let o = verts + (base + j) * stride
                    return (CGPoint(x: -f(o), y: f(o + 4)), f(o + 24), f(o + 28))
                })
            }
            return out
        }
        func wrap(_ x: Double) -> Int { min(max(Int((x - floor(x)) * 16), 0), 15) }

        // The map's own draws come first; the first fully textured draw ends them, the district names follow it.
        var first = 0
        while first < draws {
            let us = triangles(first).flatMap { $0.map { $0.u } }
            if let low = us.min(), let high = us.max(), low < 0.01, high > 0.99 { break }
            first += 1
        }
        guard first >= 5, first + 1 < draws else { return nil }

        for k in Array(2..<first) + [0, 1] {
            var paths: [Int: CGMutablePath] = [:]
            for t in triangles(k) {
                let key = wrap(t[0].v) * 16 + wrap(t[0].u)
                let path = paths[key] ?? CGMutablePath()
                paths[key] = path
                var p = t.map { $0.p }
                // All triangles wound the same way, so one fill has no seams and no holes.
                if (p[1].x - p[0].x) * (p[2].y - p[0].y) - (p[1].y - p[0].y) * (p[2].x - p[0].x) < 0 { p.swapAt(1, 2) }
                path.addLines(between: p)
                path.closeSubpath()
                if k < 2 { bounds = bounds.union(CGRect(x: p[0].x, y: p[0].y, width: 0, height: 0)) }
            }
            for (key, path) in paths { shapes.append((colour(key % 16, key / 16), path)) }
        }
        guard !bounds.isNull else { return nil }
        bounds = bounds.insetBy(dx: -0.8, dy: -0.8)

        let names = triangles(first + 1)
        var n = 0
        while n + 1 < names.count {
            let q = names[n] + names[n + 1]
            n += 1
            let xs = q.map { Double($0.p.x) }, ys = q.map { Double($0.p.y) }
            guard Set(q.map { "\($0.p.x),\($0.p.y)" }).count == 4 else { continue }
            n += 1
            let us = q.map { $0.u }, vs = q.map { $0.v + 1 }
            let crop = CGRect(x: us.min()! * 256, y: vs.min()! * 128,
                              width: (us.max()! - us.min()!) * 256, height: (vs.max()! - vs.min()!) * 128).integral
            guard let part = sheet?.cropping(to: crop) else { continue }
            labels.append((UIImage(cgImage: part), CGRect(x: xs.min()!, y: ys.min()!,
                                                          width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)))
        }
    }

    /// DXT1 / DXT3 to straight RGBA.
    private static func decode(_ d: [UInt8], _ start: Int, _ w: Int, _ h: Int, dxt3: Bool) -> [UInt8]? {
        let block = dxt3 ? 16 : 8
        guard start + w / 4 * h / 4 * block <= d.count else { return nil }
        var out = [UInt8](repeating: 255, count: w * h * 4)
        var o = start
        for by in Swift.stride(from: 0, to: h, by: 4) {
            for bx in Swift.stride(from: 0, to: w, by: 4) {
                let c = o + (dxt3 ? 8 : 0)
                let a = Int(d[c]) | Int(d[c + 1]) << 8, b = Int(d[c + 2]) | Int(d[c + 3]) << 8
                func rgb(_ v: Int) -> [Int] { [(v >> 11) * 255 / 31, ((v >> 5) & 63) * 255 / 63, (v & 31) * 255 / 31] }
                let x = rgb(a), y = rgb(b)
                let four = dxt3 || a > b
                let table: [[Int]] = [x, y,
                    (0..<3).map { four ? (2 * x[$0] + y[$0]) / 3 : (x[$0] + y[$0]) / 2 },
                    (0..<3).map { four ? (x[$0] + 2 * y[$0]) / 3 : 0 }]
                for n in 0..<16 {
                    let pick = Int(d[c + 4 + n / 4] >> UInt8((n % 4) * 2)) & 3
                    let p = ((by + n / 4) * w + bx + n % 4) * 4
                    for k in 0..<3 { out[p + k] = UInt8(table[pick][k]) }
                    if dxt3 { out[p + 3] = ((d[o + n / 2] >> UInt8((n % 2) * 4)) & 15) * 17 }
                }
                o += block
            }
        }
        return out
    }

    private static func image(_ px: [UInt8], _ w: Int, _ h: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// One finger drags, two fingers zoom. Redrawn from the shapes each time, so it never goes soft.
final class DRIV3RMapView: UIView {
    private let map: DRIV3RCityMap
    private var middle: CGPoint
    private var zoom: CGFloat = 1

    init(map: DRIV3RCityMap) {
        self.map = map
        middle = CGPoint(x: map.bounds.midX, y: map.bounds.midY)
        super.init(frame: .zero)
        backgroundColor = map.sea
        contentMode = .redraw
        isMultipleTouchEnabled = true
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(pan(_:))))
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:))))
    }

    required init?(coder: NSCoder) { nil }

    /// Points per map unit with the whole road network on screen.
    private var fit: CGFloat { min(bounds.width / map.bounds.width, bounds.height / map.bounds.height) }

    @objc private func pan(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: self), s = fit * zoom
        guard s > 0 else { return }
        g.setTranslation(.zero, in: self)
        move(CGPoint(x: middle.x - t.x / s, y: middle.y - t.y / s))
    }

    @objc private func pinch(_ g: UIPinchGestureRecognizer) {
        let p = g.location(in: self), old = fit * zoom
        zoom = min(max(zoom * g.scale, 1), 8)
        g.scale = 1
        let new = fit * zoom
        guard old > 0, new > 0 else { return }
        let dx = p.x - bounds.midX, dy = p.y - bounds.midY      // the spot under the fingers stays put
        move(CGPoint(x: middle.x + dx / old - dx / new, y: middle.y + dy / old - dy / new))
    }

    private func move(_ p: CGPoint) {
        middle = CGPoint(x: min(max(p.x, map.bounds.minX), map.bounds.maxX), y: min(max(p.y, map.bounds.minY), map.bounds.maxY))
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        let s = fit * zoom
        c.translateBy(x: bounds.midX, y: bounds.midY)
        c.scaleBy(x: s, y: s)
        c.translateBy(x: -middle.x, y: -middle.y)
        for shape in map.shapes {
            c.setFillColor(shape.color.cgColor)
            c.addPath(shape.path)
            c.fillPath()
        }
        for label in map.labels { label.image.draw(in: label.rect) }
    }
}

/// Typed keys: the game reads the keyboard once a frame, so a key pressed and released in the same instant is
/// often missed. Each key is held down for a moment, one at a time, in order, off the main thread.
enum DRIV3RKeys {
    static let queue = DispatchQueue(label: "driv3r.keys", qos: .userInitiated)
    static func tap(_ vk: Int32) {
        winios_post_key(vk, 1); usleep(55_000)
        winios_post_key(vk, 0); usleep(25_000)
    }
}
