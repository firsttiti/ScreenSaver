//
//  ContentView.swift
//  ScreenSaver
//
//  Created by firsttiti on 2026/7/4.
//

import AudioToolbox
import SwiftUI
import UserNotifications

// MARK: - Macaron Palette

extension Color {
    static let macaronMint     = Color(red: 0.49, green: 0.86, blue: 0.71)
    static let macaronLavender = Color(red: 0.77, green: 0.66, blue: 0.91)
    static let macaronRose     = Color(red: 1.00, green: 0.70, blue: 0.76)
    static let macaronPeach    = Color(red: 1.00, green: 0.84, blue: 0.68)
    static let macaronSky      = Color(red: 0.68, green: 0.87, blue: 1.00)
    static let bgStart         = Color(red: 0.96, green: 0.93, blue: 1.00)
    static let bgEnd           = Color(red: 0.90, green: 0.97, blue: 0.94)
}

// MARK: - ContentView

struct ContentView: View {
    @EnvironmentObject private var store: TimeBankStore

    // Mode & PIN
    @AppStorage("isChildMode") private var isChildMode = false
    @AppStorage("parentPIN")   private var parentPIN   = ""
    @State private var showPINSheet    = false
    @State private var pinSheetIsSetup = false

    // Timer state
    @State private var selectedMode             = TimerMode.add
    @State private var activityName             = ""
    @State private var draftActivityName        = ""
    @State private var isActivitySheetPresented = false
    @State private var isHistoryPresented       = false
    @State private var isRunning                = false
    @State private var sessionStartDate         = Date()
    @State private var sessionStartBankSeconds  = 0
    @State private var currentDate              = Date()
    @State private var alertMessage: String?

    private var history: [TimerRecord] { getHistory() }

    private var elapsedSeconds: Int {
        guard isRunning else { return 0 }
        return max(0, Int(currentDate.timeIntervalSince(sessionStartDate)))
    }

    private var displayedBankSeconds: Int {
        guard isRunning else { return store.timeBankSeconds }
        switch selectedMode {
        case .add:      return store.timeBankSeconds + elapsedSeconds
        case .subtract: return max(0, sessionStartBankSeconds - elapsedSeconds)
        }
    }

    private var displayTimerSeconds: Int {
        guard isRunning else { return 0 }
        switch selectedMode {
        case .add:      return elapsedSeconds
        case .subtract: return max(0, sessionStartBankSeconds - elapsedSeconds)
        }
    }

    private var canStart: Bool {
        !isRunning && !activityName.trimmed.isEmpty && (selectedMode == .add || store.timeBankSeconds > 0)
    }

    private var accentColors: [Color] {
        selectedMode == .add ? [.macaronMint, .macaronSky] : [.macaronRose, .macaronPeach]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(colors: [.bgStart, .bgEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        // Child mode banner
                        if isChildMode {
                            HStack(spacing: 10) {
                                Image(systemName: "person.fill")
                                Text("小孩模式")
                                    .fontWeight(.semibold)
                                Spacer()
                                Button {
                                    showPINSheet    = true
                                    pinSheetIsSetup = false
                                } label: {
                                    Label("切換家長模式", systemImage: "lock.open")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Color.macaronLavender)
                                }
                            }
                            .font(.subheadline)
                            .foregroundStyle(Color.macaronRose)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Color.macaronRose.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                        }

                        bankCard
                        controlsCard
                        actionButtons

                        if let msg = alertMessage {
                            Text(msg)
                                .font(.callout)
                                .foregroundStyle(.red)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                }
            }
            .navigationTitle("時間銀行 🐷")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { handleModeToggle() } label: {
                        Image(systemName: isChildMode ? "lock.fill" : "person.badge.key.fill")
                            .foregroundStyle(isChildMode ? Color.macaronRose : Color.macaronMint)
                    }
                }
            }
            .task { await runTicker() }
            .sheet(isPresented: $isActivitySheetPresented) {
                ActivityNameSheet(activityName: $draftActivityName, mode: selectedMode) {
                    activityName = draftActivityName.trimmed
                    isActivitySheetPresented = false
                }
            }
            .sheet(isPresented: $isHistoryPresented) {
                HistoryView(
                    records: history,
                    totalSeconds: store.timeBankSeconds,
                    isReadOnly: isChildMode,
                    onDelete: deleteRecord,
                    onSave: saveRecord,
                    clearHistory: clearHistory
                )
            }
            .sheet(isPresented: $showPINSheet) {
                PINSheet(
                    mode: pinSheetIsSetup ? .setup : .entry,
                    existingPIN: parentPIN
                ) { newPIN in
                    if pinSheetIsSetup {
                        parentPIN  = newPIN
                        isChildMode = true
                    } else {
                        isChildMode = false
                    }
                }
            }
        }
    }

    // MARK: - Bank Card

    private var bankCard: some View {
        Button { isHistoryPresented = true } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("時間存款", systemImage: "clock.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    if isChildMode {
                        Text("小孩模式")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.25), in: Capsule())
                    }
                    Image(systemName: "chevron.right.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.7))
                }

                Text(formatDuration(displayedBankSeconds))
                    .font(.system(size: 54, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.12), radius: 4, x: 0, y: 2)

                Text(isChildMode ? "點擊查看紀錄（唯讀）" : "點擊查看紀錄")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(
                    colors: displayedBankSeconds == 0 ? [.macaronRose, .macaronPeach] : [.macaronMint, .macaronSky],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 28)
            )
            .shadow(
                color: (displayedBankSeconds == 0 ? Color.macaronRose : Color.macaronMint).opacity(0.45),
                radius: 16, x: 0, y: 8
            )
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.4), value: displayedBankSeconds == 0)
    }

    // MARK: - Controls Card

    private var controlsCard: some View {
        VStack(spacing: 18) {
            HStack(spacing: 4) {
                ForEach(TimerMode.allCases) { mode in
                    Button {
                        withAnimation(.spring(duration: 0.3)) {
                            if !isRunning { selectedMode = mode }
                        }
                    } label: {
                        Text(mode.title)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                selectedMode == mode
                                    ? AnyShapeStyle(LinearGradient(
                                        colors: mode == .add ? [.macaronMint, .macaronSky] : [.macaronRose, .macaronPeach],
                                        startPoint: .leading, endPoint: .trailing))
                                    : AnyShapeStyle(Color.clear),
                                in: RoundedRectangle(cornerRadius: 12)
                            )
                            .foregroundStyle(selectedMode == mode ? .white : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .disabled(isRunning)
                }
            }
            .padding(4)
            .background(Color.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 16))

            Button {
                draftActivityName = activityName
                isActivitySheetPresented = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(LinearGradient(colors: accentColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .font(.subheadline)
                    Text(activityName.trimmed.isEmpty ? "選擇活動名稱" : activityName)
                        .foregroundStyle(activityName.trimmed.isEmpty ? Color.secondary : Color.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.macaronLavender.opacity(0.4), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(isRunning)

            VStack(spacing: 4) {
                Text(isRunning ? selectedMode.timerTitle : "準備開始")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .tracking(0.8)
                Text(formatDuration(displayTimerSeconds))
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(
                        isRunning
                            ? AnyShapeStyle(LinearGradient(colors: accentColors, startPoint: .leading, endPoint: .trailing))
                            : AnyShapeStyle(Color.secondary.opacity(0.4))
                    )
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .padding(20)
        .background(.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: .macaronLavender.opacity(0.25), radius: 12, x: 0, y: 4)
    }

    // MARK: - Action Buttons

    private var actionButtons: some View {
        HStack(spacing: 14) {
            Button {
                withAnimation(.spring(duration: 0.3)) { startSession() }
            } label: {
                Label("開始", systemImage: "play.fill")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .foregroundStyle(canStart ? .white : Color.secondary)
                    .background(
                        canStart
                            ? AnyShapeStyle(LinearGradient(colors: accentColors, startPoint: .leading, endPoint: .trailing))
                            : AnyShapeStyle(Color.gray.opacity(0.13)),
                        in: RoundedRectangle(cornerRadius: 18)
                    )
                    .shadow(color: canStart ? accentColors[0].opacity(0.4) : .clear, radius: 8, x: 0, y: 4)
            }
            .buttonStyle(.plain)
            .disabled(!canStart)

            Button {
                withAnimation(.spring(duration: 0.3)) { finishSession(bankHitZero: false) }
            } label: {
                Label("停止", systemImage: "stop.fill")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .foregroundStyle(isRunning ? .white : Color.secondary)
                    .background(
                        isRunning
                            ? AnyShapeStyle(LinearGradient(colors: [.macaronRose, .macaronPeach], startPoint: .leading, endPoint: .trailing))
                            : AnyShapeStyle(Color.gray.opacity(0.13)),
                        in: RoundedRectangle(cornerRadius: 18)
                    )
                    .shadow(color: isRunning ? Color.macaronRose.opacity(0.4) : .clear, radius: 8, x: 0, y: 4)
            }
            .buttonStyle(.plain)
            .disabled(!isRunning)
        }
    }

    // MARK: - Mode Toggle

    private func handleModeToggle() {
        if isChildMode {
            // Switch to parent — requires PIN
            pinSheetIsSetup = false
            showPINSheet    = true
        } else {
            // Switch to child
            if parentPIN.isEmpty {
                // First time: set up PIN first
                pinSheetIsSetup = true
                showPINSheet    = true
            } else {
                isChildMode = true
            }
        }
    }

    // MARK: - Timer Logic

    private func startSession() {
        let cleanName = activityName.trimmed
        guard !cleanName.isEmpty else { alertMessage = "請先輸入活動名稱。"; return }
        if selectedMode == .subtract && store.timeBankSeconds <= 0 { alertMessage = "銀行沒有時間可以扣除。"; return }
        alertMessage = nil
        sessionStartDate           = Date()
        currentDate                = sessionStartDate
        sessionStartBankSeconds    = store.timeBankSeconds
        isRunning                  = true
    }

    private func finishSession(bankHitZero: Bool) {
        guard isRunning else { return }
        let duration = max(1, Int(Date().timeIntervalSince(sessionStartDate)))
        let appliedSeconds: Int
        switch selectedMode {
        case .add:
            appliedSeconds = duration
            store.setBank(store.timeBankSeconds + appliedSeconds)
        case .subtract:
            appliedSeconds = min(duration, sessionStartBankSeconds)
            store.setBank(max(0, sessionStartBankSeconds - appliedSeconds))
        }
        appendRecord(durationSeconds: appliedSeconds, bankAfterSeconds: store.timeBankSeconds)
        isRunning   = false
        currentDate = Date()
        if bankHitZero { alertMessage = "銀行時間已歸零。"; triggerEmptyBankAlert() }
    }

    private func checkForEmptyBank() {
        guard isRunning, selectedMode == .subtract else { return }
        if sessionStartBankSeconds - elapsedSeconds <= 0 { finishSession(bankHitZero: true) }
    }

    private func appendRecord(durationSeconds: Int, bankAfterSeconds: Int) {
        var records = getHistory()
        records.insert(TimerRecord(
            date: Date(), activityName: activityName.trimmed,
            mode: selectedMode, durationSeconds: durationSeconds, bankAfterSeconds: bankAfterSeconds
        ), at: 0)
        saveHistory(records)
    }

    private func deleteRecord(id: UUID) {
        var records = getHistory()
        records.removeAll { $0.id == id }
        recalculateAndSave(records)
    }

    private func saveRecord(_ record: TimerRecord) {
        var records = getHistory()
        if let index = records.firstIndex(where: { $0.id == record.id }) {
            records[index] = record
        } else {
            records.insert(record, at: 0)
        }
        recalculateAndSave(records)
    }

    private func recalculateAndSave(_ records: [TimerRecord]) {
        var sorted = records.sorted { $0.date < $1.date }
        var bank = 0
        for i in sorted.indices {
            switch sorted[i].mode {
            case .add:      bank += sorted[i].durationSeconds
            case .subtract: bank = max(0, bank - sorted[i].durationSeconds)
            }
            sorted[i] = TimerRecord(
                id: sorted[i].id, date: sorted[i].date, activityName: sorted[i].activityName,
                mode: sorted[i].mode, durationSeconds: sorted[i].durationSeconds, bankAfterSeconds: bank
            )
        }
        saveHistory(Array(sorted.reversed()))
        store.setBank(bank)
    }

    private func getHistory() -> [TimerRecord] {
        guard !store.historyData.isEmpty else { return [] }
        return (try? JSONDecoder().decode([TimerRecord].self, from: store.historyData)) ?? []
    }

    private func saveHistory(_ records: [TimerRecord]) {
        store.setHistory((try? JSONEncoder().encode(records)) ?? Data())
    }

    private func clearHistory() { recalculateAndSave([]) }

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
        content.body  = "\(activityName.trimmed) 已把銀行時間扣完。"
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        )
        Task {
            do {
                _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                try await UNUserNotificationCenter.current().add(request)
            } catch { alertMessage = "通知送出失敗。" }
        }
    }

    private func formatDuration(_ seconds: Int) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }
}

// MARK: - TimerMode

private enum TimerMode: String, CaseIterable, Codable, Identifiable {
    case add, subtract
    var id: String { rawValue }
    var title: String     { self == .add ? "加時" : "減時" }
    var timerTitle: String { self == .add ? "已累積" : "剩餘可扣" }
    var historySymbol: String { self == .add ? "+" : "-" }
}

// MARK: - TimerRecord

private struct TimerRecord: Identifiable, Codable {
    let id: UUID
    let date: Date
    let activityName: String
    let mode: TimerMode
    let durationSeconds: Int
    let bankAfterSeconds: Int

    init(id: UUID = UUID(), date: Date, activityName: String, mode: TimerMode, durationSeconds: Int, bankAfterSeconds: Int) {
        self.id = id; self.date = date; self.activityName = activityName
        self.mode = mode; self.durationSeconds = durationSeconds; self.bankAfterSeconds = bankAfterSeconds
    }
}

// MARK: - ActivityNameSheet

private struct ActivityNameSheet: View {
    @Binding var activityName: String
    let mode: TimerMode
    let save: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var presetActivities: [String] {
        mode == .add ? ["看中文書", "看英文書"] : ["看 YouTube", "玩遊戲"]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(colors: [.bgStart, .bgEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                Form {
                    Section("\(mode.title)快速選擇") {
                        ForEach(presetActivities, id: \.self) { (preset: String) in
                            Button {
                                activityName = preset
                            } label: {
                                HStack {
                                    Text(preset)
                                    Spacer()
                                    if activityName.trimmed == preset {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(Color.macaronMint)
                                    }
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                    Section("自訂名稱") {
                        TextField("例如：看 YouTube、看書", text: $activityName)
                            .textInputAutocapitalization(.never)
                            .submitLabel(.done)
                            .onSubmit(saveIfPossible)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("設定活動")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("選擇") { saveIfPossible() }
                        .disabled(activityName.trimmed.isEmpty)
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func saveIfPossible() {
        guard !activityName.trimmed.isEmpty else { return }
        save()
    }
}

// MARK: - HistoryView

private struct HistoryView: View {
    let records: [TimerRecord]
    let totalSeconds: Int
    let isReadOnly: Bool
    let onDelete: (UUID) -> Void
    let onSave: (TimerRecord) -> Void
    let clearHistory: () -> Void

    @State private var editingRecord: TimerRecord? = nil
    @State private var isAddingRecord = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(colors: [.bgStart, .bgEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                List {
                    Section {
                        HStack {
                            Label("目前銀行", systemImage: "clock.fill")
                                .foregroundStyle(Color.macaronLavender)
                                .fontWeight(.medium)
                            Spacer()
                            Text(formatDuration(totalSeconds))
                                .font(.headline.monospacedDigit())
                        }
                        .padding(.vertical, 2)
                    }

                    Section(isReadOnly ? "過往紀錄（唯讀）" : "過往紀錄") {
                        if records.isEmpty {
                            ContentUnavailableView("尚無紀錄", systemImage: "clock.arrow.circlepath")
                                .listRowBackground(Color.clear)
                        } else {
                            recordsList
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("銀行紀錄")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }.fontWeight(.medium)
                }
                if !isReadOnly {
                    ToolbarItem(placement: .primaryAction) {
                        Button { isAddingRecord = true } label: {
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(Color.macaronMint)
                                .font(.title3)
                        }
                    }
                    ToolbarItem(placement: .destructiveAction) {
                        if !records.isEmpty {
                            Button("清除") { clearHistory() }
                                .foregroundStyle(Color.macaronRose)
                        }
                    }
                }
            }
            .sheet(item: $editingRecord) { record in
                EditRecordSheet(record: record) { name, mode, duration, date in
                    onSave(TimerRecord(id: record.id, date: date, activityName: name, mode: mode, durationSeconds: duration, bankAfterSeconds: 0))
                }
            }
            .sheet(isPresented: $isAddingRecord) {
                EditRecordSheet(record: nil) { name, mode, duration, date in
                    onSave(TimerRecord(date: date, activityName: name, mode: mode, durationSeconds: duration, bankAfterSeconds: 0))
                }
            }
        }
    }

    @ViewBuilder
    private var recordsList: some View {
        if isReadOnly {
            ForEach(records) { record in
                HistoryRow(record: record, formatDuration: formatDuration)
            }
        } else {
            ForEach(records) { record in
                HistoryRow(record: record, formatDuration: formatDuration)
                    .contentShape(Rectangle())
                    .onTapGesture { editingRecord = record }
            }
            .onDelete { offsets in
                for i in offsets { onDelete(records[i].id) }
            }
        }
    }

    private func formatDuration(_ seconds: Int) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }
}

// MARK: - HistoryRow

private struct HistoryRow: View {
    let record: TimerRecord
    let formatDuration: (Int) -> String

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(record.mode == .add ? Color.macaronMint : Color.macaronRose)
                .frame(width: 4)
                .padding(.vertical, 8)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(record.activityName).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(record.mode.historySymbol)\(formatDuration(record.durationSeconds))")
                        .font(.subheadline.monospacedDigit().weight(.medium))
                        .foregroundStyle(record.mode == .add ? Color.macaronMint : Color.macaronRose)
                }
                HStack {
                    Text(record.date.formatted(date: .numeric, time: .shortened))
                    Spacer()
                    Text("銀行 \(formatDuration(record.bankAfterSeconds))")
                }
                .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }
}

// MARK: - EditRecordSheet

private struct EditRecordSheet: View {
    @State private var activityName: String
    @State private var mode: TimerMode
    @State private var hours: Int
    @State private var minutes: Int
    @State private var seconds: Int
    @State private var date: Date

    let isNew: Bool
    let save: (String, TimerMode, Int, Date) -> Void
    @Environment(\.dismiss) private var dismiss

    init(record: TimerRecord?, save: @escaping (String, TimerMode, Int, Date) -> Void) {
        self.isNew = record == nil
        self.save  = save
        let d = record?.durationSeconds ?? 0
        _activityName = State(initialValue: record?.activityName ?? "")
        _mode    = State(initialValue: record?.mode ?? .add)
        _hours   = State(initialValue: d / 3600)
        _minutes = State(initialValue: (d % 3600) / 60)
        _seconds = State(initialValue: d % 60)
        _date    = State(initialValue: record?.date ?? Date())
    }

    private var totalSeconds: Int { hours * 3600 + minutes * 60 + seconds }
    private var canSave: Bool { !activityName.trimmed.isEmpty && totalSeconds > 0 }

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(colors: [.bgStart, .bgEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                Form {
                    Section("活動") {
                        TextField("活動名稱", text: $activityName).textInputAutocapitalization(.never)
                        Picker("類型", selection: $mode) {
                            ForEach(TimerMode.allCases) { m in Text(m.title).tag(m) }
                        }
                    }
                    Section("時間長度") {
                        HStack(spacing: 0) {
                            Picker("小時", selection: $hours) {
                                ForEach(0..<24, id: \.self) { Text("\($0) 時").tag($0) }
                            }.pickerStyle(.wheel).frame(maxWidth: .infinity)
                            Picker("分鐘", selection: $minutes) {
                                ForEach(0..<60, id: \.self) { Text("\($0) 分").tag($0) }
                            }.pickerStyle(.wheel).frame(maxWidth: .infinity)
                            Picker("秒", selection: $seconds) {
                                ForEach(0..<60, id: \.self) { Text("\($0) 秒").tag($0) }
                            }.pickerStyle(.wheel).frame(maxWidth: .infinity)
                        }
                        .frame(height: 150)
                    }
                    Section("日期時間") {
                        DatePicker("時間", selection: $date).datePickerStyle(.compact)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle(isNew ? "新增紀錄" : "編輯紀錄")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") { save(activityName.trimmed, mode, totalSeconds, date); dismiss() }
                        .disabled(!canSave).fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - PINSheet

private struct PINSheet: View {
    enum SheetMode { case setup, entry }

    let mode: SheetMode
    let existingPIN: String
    let onSuccess: (String) -> Void

    @State private var firstPIN   = ""
    @State private var confirmPIN = ""
    @State private var isConfirming  = false
    @State private var errorMessage  = ""
    @Environment(\.dismiss) private var dismiss

    private var displayPIN: String { isConfirming ? confirmPIN : firstPIN }

    private var title: String {
        switch mode {
        case .setup:  return isConfirming ? "再輸入一次確認" : "設定家長密碼"
        case .entry:  return "輸入家長密碼"
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(colors: [.bgStart, .bgEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()

                VStack(spacing: 36) {
                    Spacer()

                    VStack(spacing: 12) {
                        Image(systemName: "lock.circle.fill")
                            .font(.system(size: 64))
                            .foregroundStyle(Color.macaronLavender)
                        Text(title)
                            .font(.title2.weight(.semibold))
                    }

                    // PIN dots
                    HStack(spacing: 22) {
                        ForEach(0..<4, id: \.self) { i in
                            Circle()
                                .fill(i < displayPIN.count ? Color.macaronLavender : Color.gray.opacity(0.25))
                                .frame(width: 22, height: 22)
                                .animation(.spring(duration: 0.2), value: displayPIN.count)
                        }
                    }

                    if !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(.callout)
                            .foregroundStyle(.red)
                    }

                    // Number pad
                    VStack(spacing: 14) {
                        ForEach([["1","2","3"], ["4","5","6"], ["7","8","9"]], id: \.self) { row in
                            HStack(spacing: 20) {
                                ForEach(row, id: \.self) { digit in
                                    PINButton(label: digit) { addDigit(digit) }
                                }
                            }
                        }
                        HStack(spacing: 20) {
                            Color.clear.frame(width: 80, height: 80)
                            PINButton(label: "0") { addDigit("0") }
                            Button { deleteDigit() } label: {
                                Image(systemName: "delete.left")
                                    .font(.title2)
                                    .frame(width: 80, height: 80)
                                    .foregroundStyle(Color.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Spacer()
                }
                .padding(.horizontal, 20)
            }
            .navigationTitle("")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private func addDigit(_ d: String) {
        errorMessage = ""
        if isConfirming {
            guard confirmPIN.count < 4 else { return }
            confirmPIN += d
            if confirmPIN.count == 4 { handleComplete() }
        } else {
            guard firstPIN.count < 4 else { return }
            firstPIN += d
            if firstPIN.count == 4 { handleComplete() }
        }
    }

    private func deleteDigit() {
        errorMessage = ""
        if isConfirming {
            guard !confirmPIN.isEmpty else { return }
            confirmPIN = String(confirmPIN.dropLast())
        } else {
            guard !firstPIN.isEmpty else { return }
            firstPIN = String(firstPIN.dropLast())
        }
    }

    private func handleComplete() {
        switch mode {
        case .setup:
            if !isConfirming {
                isConfirming = true
            } else {
                if confirmPIN == firstPIN {
                    onSuccess(firstPIN)
                    dismiss()
                } else {
                    errorMessage = "密碼不一致，請重新設定"
                    firstPIN     = ""
                    confirmPIN   = ""
                    isConfirming = false
                }
            }
        case .entry:
            if firstPIN == existingPIN {
                onSuccess("")
                dismiss()
            } else {
                errorMessage = "密碼錯誤，請再試一次"
                firstPIN     = ""
            }
        }
    }
}

// MARK: - PINButton

private struct PINButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.title.weight(.medium))
                .frame(width: 80, height: 80)
                .background(Color.white.opacity(0.82), in: Circle())
                .shadow(color: .macaronLavender.opacity(0.2), radius: 4, x: 0, y: 2)
                .foregroundStyle(Color.primary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - String Extension

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

#Preview { ContentView().environmentObject(TimeBankStore()) }
