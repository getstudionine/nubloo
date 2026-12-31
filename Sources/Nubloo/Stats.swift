import AppKit
import EventKit
import IOKit.ps
import SwiftUI

/// Processor, memory, disk, network and battery. Read only while a widget that shows them is on the desktop.
@MainActor
final class Stats: ObservableObject {
    struct Battery: Equatable { var level: Double, charging: Bool, plugged: Bool, minutes: Int? }
    @Published var cpu = 0.0
    @Published var history = [Double](repeating: 0, count: 48)
    @Published var memory = 0.0
    @Published var disk = 0.0
    @Published var down = 0.0
    @Published var up = 0.0
    @Published var downs = [Double](repeating: 0, count: 40)
    @Published var ups = [Double](repeating: 0, count: 40)
    @Published var freeDisk = 0.0
    @Published var allDisk = 0.0
    @Published var battery: Battery?
    private(set) var sampled = false
    private var timer: Timer?, ticks: (busy: UInt64, all: UInt64)?, bytes: (down: UInt32, up: UInt32, at: Date)?, turn = 0

    var running = false {
        didSet {
            guard running != oldValue else { return }
            timer?.invalidate(); timer = nil; ticks = nil; bytes = nil; turn = 0
            if running {
                read()
                timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.read() } }
                timer?.tolerance = 0.4
            }
        }
    }

    private func read() {
        readCPU(); readNetwork()
        if turn % 5 == 0 { readMemory(); battery = Self.readBattery() }
        if turn % 60 == 0 { readDisk() }
        turn += 1
    }

    private func readCPU() {
        var info = host_cpu_load_info(), n = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let ok = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &n) } }
        guard ok == KERN_SUCCESS else { return }
        let t = info.cpu_ticks, busy = UInt64(t.0) + UInt64(t.1) + UInt64(t.3), all = busy + UInt64(t.2)
        if let old = ticks, all > old.all, busy >= old.busy {
            cpu = Double(busy - old.busy) / Double(all - old.all)
            history = Array(history.dropFirst()) + [cpu]
        }
        ticks = (busy, all)
    }

    private func readMemory() {
        var info = vm_statistics64(), n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let ok = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &n) } }
        guard ok == KERN_SUCCESS else { return }
        // As Activity Monitor counts it: what apps hold, what the system has locked, and what is compressed.
        let app = UInt64(info.internal_page_count) - min(UInt64(info.purgeable_count), UInt64(info.internal_page_count))
        let used = (app + UInt64(info.wire_count) + UInt64(info.compressor_page_count)) * UInt64(vm_kernel_page_size)
        memory = min(1, Double(used) / Double(ProcessInfo.processInfo.physicalMemory))
    }

    private func readDisk() {
        guard let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]),
              let free = v.volumeAvailableCapacityForImportantUsage, let all = v.volumeTotalCapacity, all > 0 else { return }
        disk = 1 - Double(free) / Double(all); freeDisk = Double(free); allDisk = Double(all)
    }

    private func readNetwork() {
        var list: UnsafeMutablePointer<ifaddrs>?; guard getifaddrs(&list) == 0 else { return }
        defer { freeifaddrs(list) }
        var d: UInt32 = 0, u: UInt32 = 0, p = list
        while let i = p {
            if i.pointee.ifa_addr?.pointee.sa_family == UInt8(AF_LINK), String(cString: i.pointee.ifa_name).hasPrefix("en"), let raw = i.pointee.ifa_data {
                let s = raw.assumingMemoryBound(to: if_data.self).pointee; d &+= s.ifi_ibytes; u &+= s.ifi_obytes
            }
            p = i.pointee.ifa_next
        }
        let now = Date()
        // The counters go round at 4 GB; taking the difference this way stays right when they do.
        if let old = bytes { let t = max(0.5, now.timeIntervalSince(old.at)); down = Double(d &- old.down) / t; up = Double(u &- old.up) / t; downs = Array(downs.dropFirst()) + [down]; ups = Array(ups.dropFirst()) + [up] }
        bytes = (d, u, now)
    }

    static func readBattery() -> Battery? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for s in list {
            guard let d = IOPSGetPowerSourceDescription(blob, s)?.takeUnretainedValue() as? [String: Any], d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let now = d[kIOPSCurrentCapacityKey] as? Double, let full = d[kIOPSMaxCapacityKey] as? Double, full > 0 else { continue }
            let charging = d[kIOPSIsChargingKey] as? Bool ?? false
            let m = d[charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int ?? -1
            return Battery(level: now / full, charging: charging, plugged: d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue, minutes: m > 0 ? m : nil)
        }
        return nil
    }

    func sample() {
        sampled = true; freeDisk = 418e9; allDisk = 995e9
        cpu = 0.34; memory = 0.57; disk = 0.58; down = 4_800_000; up = 620_000
        history = (0..<48).map { let x = Double($0); return 0.30 + 0.16 * sin(x * 0.33) + 0.11 * sin(x * 0.9 + 1) + 0.05 * sin(x * 2.3) }
        downs = (0..<40).map { let x = Double($0); return 4.8e6 * pow(abs(sin(x * 0.21) * cos(x * 0.57 + 1)), 1.3) + 2e5 }; downs[39] = down
        ups = (0..<40).map { let x = Double($0); return 9e5 * pow(abs(sin(x * 0.34 + 2)), 2) + 4e4 }; ups[39] = up
        battery = Battery(level: 0.82, charging: false, plugged: false, minutes: 384)
    }
}

/// The next events of the user's calendars. They are read here and go nowhere.
@MainActor
final class Agenda: ObservableObject {
    struct Event: Identifiable, Equatable { var id: String, title: String, start: Date, allDay: Bool, colour: Color }
    @Published var events: [Event] = []
    /// What is left of today, for the planner.
    @Published var today: [Event] = []
    struct Item: Identifiable, Equatable { var id: String, title: String, due: Date?, colour: Color }
    @Published var tasks: [Item] = []
    @Published var allowedTasks = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    @Published var allowed = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    private var store: EKEventStore?, watcher: Any?, timer: Timer?

    var running = false {
        didSet {
            guard running != oldValue else { return }
            timer?.invalidate(); timer = nil
            if running {
                if store == nil {
                    store = EKEventStore()
                    watcher = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.read() } }
                }
                read(); timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.read() } }
            }
        }
    }

    /// Asks once; macOS remembers the answer. After a no, its settings are the only way.
    func ask() {
        if EKEventStore.authorizationStatus(for: .event) == .notDetermined {
            let s = store ?? EKEventStore(); store = s
            s.requestFullAccessToEvents { [weak self] _, _ in DispatchQueue.main.async { self?.read() } }
        } else if !allowed { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!) }
    }

    func askReminders() {
        if EKEventStore.authorizationStatus(for: .reminder) == .notDetermined {
            let s = store ?? EKEventStore(); store = s
            s.requestFullAccessToReminders { [weak self] _, _ in DispatchQueue.main.async { self?.read() } }
        } else if !allowedTasks { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")!) }
    }
    /// Ticks one off in Reminders.
    func finish(_ t: Item) {
        guard let store, let r = store.calendarItem(withIdentifier: t.id) as? EKReminder else { return }
        r.isCompleted = true
        do { try store.save(r, commit: true); tasks.removeAll { $0.id == t.id } } catch { NSSound.beep() }
    }
    private func readTasks() {
        allowedTasks = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        guard allowedTasks, let store else { return }
        store.fetchReminders(matching: store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)) { found in
            let all = (found ?? []).map { Item(id: $0.calendarItemIdentifier, title: $0.title ?? "Untitled", due: $0.dueDateComponents.flatMap { Calendar.current.date(from: $0) }, colour: Color(nsColor: $0.calendar.color)) }
                .sorted { ($0.due ?? .distantFuture, $0.title) < ($1.due ?? .distantFuture, $1.title) }
            DispatchQueue.main.async { [weak self] in if self?.tasks != all { self?.tasks = all } }
        }
    }

    private func read() {
        readTasks()
        allowed = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        guard allowed, let store else { return }
        let now = Date(), p = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(7 * 86400), calendars: nil)
        let next = store.events(matching: p).filter { $0.endDate > now }.sorted { ($0.startDate, $0.title ?? "") < ($1.startDate, $1.title ?? "") }.prefix(3)
            .map { Event(id: ($0.eventIdentifier ?? "") + "\($0.startDate!)", title: $0.title ?? "Untitled", start: $0.startDate, allDay: $0.isAllDay, colour: Color(nsColor: $0.calendar.color)) }
        if events != Array(next) { events = Array(next) }
        let end = Calendar.current.startOfDay(for: now).addingTimeInterval(86400)
        let rest = store.events(matching: store.predicateForEvents(withStart: now, end: end, calendars: nil)).filter { $0.endDate > now }.sorted { $0.startDate < $1.startDate }.prefix(4)
            .map { Event(id: ($0.eventIdentifier ?? "") + "\($0.startDate!)", title: $0.title ?? "Untitled", start: $0.startDate, allDay: $0.isAllDay, colour: Color(nsColor: $0.calendar.color)) }
        if today != Array(rest) { today = Array(rest) }
    }

    func sample(_ day: Date) {
        allowed = true; let c = Calendar.current, start = c.startOfDay(for: day).addingTimeInterval(86400)
        events = [("Coffee with Mara", 9.5, Color.orange), ("Design review", 11, .cyan), ("Train to Porto", 17.25, .pink)].enumerated().map {
            Event(id: "\($0)", title: $1.0, start: start.addingTimeInterval($1.1 * 3600), allDay: false, colour: $1.2)
        }
        today = events; allowedTasks = true
        tasks = [("Water the plants", 0.0), ("Book the ferry", 1), ("Send Mara the photos", 1), ("New bike light", 3)].map { Item(id: $0.0, title: $0.0, due: c.startOfDay(for: day).addingTimeInterval($0.1 * 86400), colour: .orange) }
    }
}
