//
//  ContentView.swift
//  ScreenSaver
//
//  Created by firsttiti on 2026/7/4.
//

import AudioToolbox
import SwiftUI
import UserNotifications

struct ContentView: View {
    @AppStorage("timeBankSeconds") private var timeBankSeconds = 0
    @AppStorage("timerHistoryData") private var timerHistoryData = Data()

    @State private var selectedMode = TimerMode.add
    @State private var activityName = ""
    @State private var draftActivityName = ""
    @State private var isActivitySheetPresented = false
    @State private var isHistoryPresented = false
    @State private var isRunning = false
    @State private var sessionStartDate = Date()
    @State private var sessionStartBankSeconds = 0
    @State private var currentDate = Date()
    @State private var alertMessage: String?

    private var history: [TimerRecord] {
        getHistory()
    }

    private var elapsedSeconds: Int {
        guard isRunning else { return 0 }
        return max(0, Int(currentDate.timeIntervalSince(sessionStartDate)))
    }

    private var displayedBankSeconds: Int {
        guard isRunning else { return timeBankSeconds }

        switch selectedMode {
        case .add:
            return timeBankSeconds + elapsedSeconds
        case .subtract:
            return max(0, sessionStartBankSeconds - elapsedSeconds)
        }
    }

    private var displayTimerSeconds: Int {
        guard isRunning else { return 0 }

        switch selectedMode {
        case .add:
            return elapsedSeconds
        case .subtract:
            return max(0, sessionStartBankSeconds - elapsedSeconds)
        }
    }

    private var canStart: Bool {
        !isRunning && !activityName.trimmed.isEmpty && (selectedMode == .add || timeBankSeconds > 0)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Button {
                    isHistoryPresented = true
                } label: {
                    VStack(spacing: 8) {
                        Text("銀行")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        Text(formatDuration(displayedBankSeconds))
                            .font(.system(size: 52, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(displayedBankSeconds == 0 ? .red : .primary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("銀行，\(formatDuration(displayedBankSeconds))")

                VStack(spacing: 16) {
                    Picker("計時類型", selection: $selectedMode) {
                        ForEach(TimerMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(isRunning)

                    Button {
                        draftActivityName = activityName
                        isActivitySheetPresented = true
                    } label: {
                        HStack {
                            Label(activityName.trimmed.isEmpty ? "選擇活動名稱" : activityName, systemImage: "pencil")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(isRunning)

                    VStack(spacing: 8) {
                        Text(isRunning ? selectedMode.timerTitle : "準備開始")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        Text(formatDuration(displayTimerSeconds))
                            .font(.system(size: 46, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                }

                HStack(spacing: 12) {
                    Button {
                        startSession()
                    } label: {
                        Label("Start", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!canStart)

                    Button {
                        finishSession(bankHitZero: false)
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(!isRunning)
                }

                if let alertMessage {
                    Text(alertMessage)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }

                Spacer()
            }
            .padding()
            .navigationTitle("時間銀行")
            .task {
                await runTicker()
            }
            .sheet(isPresented: $isActivitySheetPresented) {
                ActivityNameSheet(activityName: $draftActivityName, mode: selectedMode) {
                    activityName = draftActivityName.trimmed
                    isActivitySheetPresented = false
                }
            }
            .sheet(isPresented: $isHistoryPresented) {
                HistoryView(records: history, totalSeconds: timeBankSeconds) {
                    clearHistory()
                }
            }
        }
    }

    private func startSession() {
        let cleanName = activityName.trimmed
        guard !cleanName.isEmpty else {
            alertMessage = "請先輸入活動名稱。"
            return
        }

        if selectedMode == .subtract && timeBankSeconds <= 0 {
            alertMessage = "銀行沒有時間可以扣除。"
            return
        }

        alertMessage = nil
        sessionStartDate = Date()
        currentDate = sessionStartDate
        sessionStartBankSeconds = timeBankSeconds
        isRunning = true
    }

    private func finishSession(bankHitZero: Bool) {
        guard isRunning else { return }

        let duration = max(1, Int(Date().timeIntervalSince(sessionStartDate)))
        let appliedSeconds: Int

        switch selectedMode {
        case .add:
            appliedSeconds = duration
            timeBankSeconds += appliedSeconds
        case .subtract:
            appliedSeconds = min(duration, sessionStartBankSeconds)
            timeBankSeconds = max(0, sessionStartBankSeconds - appliedSeconds)
        }

        appendRecord(durationSeconds: appliedSeconds, bankAfterSeconds: timeBankSeconds)
        isRunning = false
        currentDate = Date()

        if bankHitZero {
            alertMessage = "銀行時間已歸零。"
            triggerEmptyBankAlert()
        }
    }

    private func checkForEmptyBank() {
        guard isRunning, selectedMode == .subtract else { return }

        if sessionStartBankSeconds - elapsedSeconds <= 0 {
            finishSession(bankHitZero: true)
        }
    }

    private func appendRecord(durationSeconds: Int, bankAfterSeconds: Int) {
        var records = getHistory()
        let record = TimerRecord(
            date: Date(),
            activityName: activityName.trimmed,
            mode: selectedMode,
            durationSeconds: durationSeconds,
            bankAfterSeconds: bankAfterSeconds
        )
        records.insert(record, at: 0)
        saveHistory(records)
    }

    private func getHistory() -> [TimerRecord] {
        guard !timerHistoryData.isEmpty else { return [] }
        return (try? JSONDecoder().decode([TimerRecord].self, from: timerHistoryData)) ?? []
    }

    private func saveHistory(_ records: [TimerRecord]) {
        timerHistoryData = (try? JSONEncoder().encode(records)) ?? Data()
    }

    private func clearHistory() {
        saveHistory([])
    }

    private func runTicker() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            currentDate = Date()
            checkForEmptyBank()
        }
    }

    private func triggerEmptyBankAlert() {
        AudioServicesPlayAlertSound(SystemSoundID(1005))

        let content = UNMutableNotificationContent()
        content.title = "時間銀行已歸零"
        content.body = "\(activityName.trimmed) 已把銀行時間扣完。"
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        )

        Task {
            do {
                _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                try await UNUserNotificationCenter.current().add(request)
            } catch {
                alertMessage = "通知送出失敗。"
            }
        }
    }

    private func formatDuration(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let remainingSeconds = seconds % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, remainingSeconds)
    }
}

private enum TimerMode: String, CaseIterable, Codable, Identifiable {
    case add
    case subtract

    var id: String { rawValue }

    var title: String {
        switch self {
        case .add: "加時"
        case .subtract: "減時"
        }
    }

    var timerTitle: String {
        switch self {
        case .add: "已累積"
        case .subtract: "剩餘可扣"
        }
    }

    var historySymbol: String {
        switch self {
        case .add: "+"
        case .subtract: "-"
        }
    }
}

private struct TimerRecord: Identifiable, Codable {
    let id: UUID
    let date: Date
    let activityName: String
    let mode: TimerMode
    let durationSeconds: Int
    let bankAfterSeconds: Int

    init(
        id: UUID = UUID(),
        date: Date,
        activityName: String,
        mode: TimerMode,
        durationSeconds: Int,
        bankAfterSeconds: Int
    ) {
        self.id = id
        self.date = date
        self.activityName = activityName
        self.mode = mode
        self.durationSeconds = durationSeconds
        self.bankAfterSeconds = bankAfterSeconds
    }
}

private struct ActivityNameSheet: View {
    @Binding var activityName: String
    let mode: TimerMode
    let save: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var presetActivities: [String] {
        switch mode {
        case .add:
            ["看中文書", "看英文書"]
        case .subtract:
            ["看 YouTube", "玩遊戲"]
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("\(mode.title)快速選擇") {
                    ForEach(presetActivities, id: \.self) { presetActivity in
                        Button {
                            activityName = presetActivity
                        } label: {
                            HStack {
                                Text(presetActivity)
                                Spacer()
                                if activityName.trimmed == presetActivity {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }

                Section("活動名稱") {
                    TextField("例如：看 YouTube、看書", text: $activityName)
                        .textInputAutocapitalization(.never)
                        .submitLabel(.done)
                        .onSubmit(saveIfPossible)
                }
            }
            .navigationTitle("設定活動")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("選擇") {
                        saveIfPossible()
                    }
                    .disabled(activityName.trimmed.isEmpty)
                }
            }
        }
    }

    private func saveIfPossible() {
        guard !activityName.trimmed.isEmpty else { return }
        save()
    }
}

private struct HistoryView: View {
    let records: [TimerRecord]
    let totalSeconds: Int
    let clearHistory: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text("目前銀行")
                        Spacer()
                        Text(formatDuration(totalSeconds))
                            .font(.headline.monospacedDigit())
                    }
                }

                Section("過往紀錄") {
                    if records.isEmpty {
                        ContentUnavailableView("尚無紀錄", systemImage: "clock.arrow.circlepath")
                    } else {
                        ForEach(records) { record in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(record.activityName)
                                        .font(.headline)
                                    Spacer()
                                    Text("\(record.mode.historySymbol)\(formatDuration(record.durationSeconds))")
                                        .font(.subheadline.monospacedDigit())
                                        .foregroundStyle(record.mode == .add ? .green : .red)
                                }

                                HStack {
                                    Text(record.date.formatted(date: .numeric, time: .shortened))
                                    Spacer()
                                    Text("銀行 \(formatDuration(record.bankAfterSeconds))")
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle("銀行紀錄")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .destructiveAction) {
                    if !records.isEmpty {
                        Button("清除") {
                            clearHistory()
                        }
                    }
                }
            }
        }
    }

    private func formatDuration(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let remainingSeconds = seconds % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, remainingSeconds)
    }
}

private extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

#Preview {
    ContentView()
}
