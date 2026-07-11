//
//  TimeBankStore.swift
//  ScreenSaver
//

import Combine
import Foundation

@MainActor
final class TimeBankStore: ObservableObject {
    @Published private(set) var timeBankSeconds: Int = 0
    @Published private(set) var historyData: Data = Data()

    private let kv = NSUbiquitousKeyValueStore.default
    private let bankKey = "timeBankSeconds"
    private let historyKey = "timerHistoryData"

    init() {
        if kv.object(forKey: bankKey) != nil {
            // iCloud has data — use it
            timeBankSeconds = Int(kv.longLong(forKey: bankKey))
            historyData = kv.data(forKey: historyKey) ?? Data()
        } else {
            // First time with iCloud — migrate existing UserDefaults data
            timeBankSeconds = UserDefaults.standard.integer(forKey: bankKey)
            historyData = UserDefaults.standard.data(forKey: historyKey) ?? Data()
            kv.set(Int64(timeBankSeconds), forKey: bankKey)
            if !historyData.isEmpty { kv.set(historyData, forKey: historyKey) }
        }
        kv.synchronize()

        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: kv,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.timeBankSeconds = Int(self.kv.longLong(forKey: self.bankKey))
                self.historyData = self.kv.data(forKey: self.historyKey) ?? Data()
            }
        }
    }

    func setBank(_ value: Int) {
        timeBankSeconds = value
        kv.set(Int64(value), forKey: bankKey)
    }

    func setHistory(_ data: Data) {
        historyData = data
        kv.set(data, forKey: historyKey)
    }
}
