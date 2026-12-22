// The Interruptions page: when it may speak up unasked, and how much it may do by itself.
import SwiftUI

extension SettingsView {
    @ViewBuilder var interruptionsPage: some View {
        Section {
            // The one gate for anything unasked (Unasked.swift): calls, focus and a shared screen hold it too.
            LabeledContent {
                HStack {
                    hourPicker($quietFrom)
                    Text("–")
                    hourPicker($quietTo)
                }
            } label: {
                label(Language.pick("Quiet hours", "Тихі години"), quietFrom == quietTo
                      ? Language.pick("None: choose two different hours.", "Немає: виберіть дві різні години.")
                      : Language.pick("Nothing unasked. Your timers still ring.", "Не турбує сам. Ваші таймери дзвонять."))
            }
            .onChange(of: quietFrom) { model.sendAllowance() }
            .onChange(of: quietTo) { model.sendAllowance() }
            Toggle(isOn: $urgentAppear) {
                label(Language.pick("Show urgent messages anyway", "Усе одно показувати термінове"),
                      Language.pick("Silently, during quiet hours, calls and focus.", "Без звуку: у тихі години, під час дзвінків і зосередження."))
            }
            Toggle(isOn: $model.hideBuddyWhileSharing) {
                label(Language.pick("Hide while sharing the screen", "Ховатися під час показу екрана"),
                      !ScreenWatch.available ? Language.pick("This Mac can't tell when the screen is shared.", "Цей Mac не може визначити, коли екран показують.")
                      : model.hideBuddyWhileSharing ? Language.pick("On all displays, also while the screen is recorded.", "На всіх екранах, також під час запису екрана.")
                      : Language.pick("Viewers can see new replies, cards and drawings.", "Глядачі бачитимуть нові відповіді, картки й малюнки."))
            }
            .disabled(!ScreenWatch.available)
        }
        Section {
            // Its own pace of speaking up when something waits (Queue.swift): shown, never set here; Reset starts it over.
            let every = Model.minutesText(pace > 0 ? Model.paceKept(pace) : Model.paceDefault)
            LabeledContent {
                Button(Language.pick("Reset", "Скинути")) { pace = 0; model.attention = AttentionHistory(); model.sceneLearning = SceneLearning() }
                    .disabled(pace == 0 && model.attention.isEmpty && model.sceneLearning.isEmpty)
            } label: {
                label(Language.pick("How often it speaks up", "Як часто озивається"),
                      Language.pick("About every \(every), learned from your reactions.", "Приблизно раз на \(every.replacingOccurrences(of: "min", with: "хв")), за вашими реакціями."))
            }
            // The day's allowance for what it does by itself (bridge/allowance.mjs): spread over the hours outside quiet hours.
            Picker(selection: $dailyTokens) {
                ForEach(Model.dailyTokensChoices, id: \.self) { n in Text(Model.groupedTokens(n)).tag(n) }
            } label: {
                label(Language.pick("Daily tokens for its own activity", "Токени на день для власних справ"),
                      Language.pick("Looks, news searches and its own scenes. Your requests don't count.", "Погляди, пошук новин і власні сцени. Ваші запити не враховуються."))
            }
            .onChange(of: dailyTokens) { model.sendAllowance() }
        }
    }
    private func hourPicker(_ hour: Binding<Int>) -> some View {
        Picker("", selection: hour) { ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) } }.labelsHidden().frame(width: 80)
    }
}
