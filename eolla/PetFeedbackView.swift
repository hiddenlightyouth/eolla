import SwiftUI

// 피드백 보내기 화면(EOLLA-213). 설정의 "피드백" 카드와 메뉴 막대의 "피드백 보내기"에서 연다.
// 관리 창 전체에 펼친다(설정, 도감과 같은 PetPage). 따로 작은 창을 띄우지 않는다(사용자 결정, 2026-11-12).
// 보낼 진단 정보는 "함께 보내는 정보"에 모두 보여 준다(App Store 심사 지침 5.1.1). 보내는 방법과 형식은 PetFeedback에 있다.
struct PetFeedbackView: View {
    @EnvironmentObject private var store: PetStore
    @ObservedObject private var draft = PetFeedbackDraft.shared
    var onClose: () -> Void = {}
    @State private var phase = Phase.writing
    @State private var showsContext = false
    @FocusState private var focus: Field?

    private enum Phase: Equatable { case writing, sending, sent, failed(PetFeedback.Outcome) }
    private enum Field { case message, email }

    private var context: PetFeedback.Context { PetFeedback.context(store: store) }
    private var trimmed: String { draft.message.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var emailInvalid: Bool { draft.wantsReply && !draft.email.isEmpty && !PetFeedback.isEmail(draft.email) }
    private var canSend: Bool {
        !trimmed.isEmpty && draft.message.count <= PetFeedback.maxLength
            && (!draft.wantsReply || PetFeedback.isEmail(draft.email)) && phase != .sending
    }

    var body: some View {
        PetPage(title: "피드백 보내기", width: 640, onClose: onClose) {
            if phase == .sent { thanks } else { form }
        }
        .onAppear { if phase != .sent { focus = .message } }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 28) {
            Text("Eolla를 쓰면서 불편했던 점이나 바라는 점을 자유롭게 적어 주세요. 개발팀이 모두 읽습니다.")
                .petFont(14).foregroundStyle(HabitatStyle.secondary).fixedSize(horizontal: false, vertical: true)
            messageField
            replyField
            contextList
            footer
        }
    }

    // 의견 입력란. 비어 있을 때만 안내 글자를 겹쳐 둔다(VoiceOver는 입력란 이름으로 읽는다).
    private var messageField: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $draft.message)
                    .font(PetFont.font(14)).scrollContentBackground(.hidden)
                    .focused($focus, equals: .message)
                    .accessibilityLabel(Text("의견"))
                    .disabled(phase == .sending)
                if draft.message.isEmpty {
                    Text("예: 펫이 가끔 화면 밖으로 나가요").petFont(14).foregroundStyle(HabitatStyle.muted)
                        .padding(.leading, 5).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .padding(14).frame(height: 200)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.white.opacity(focus == .message ? 0.25 : 0.08), lineWidth: 1))
            let over = draft.message.count > PetFeedback.maxLength
            HStack {
                if over { Text("2,000자까지 보낼 수 있습니다") }
                Spacer()
                Text(verbatim: "\(draft.message.count.formatted()) / \(PetFeedback.maxLength.formatted())").monospacedDigit()
                    .accessibilityLabel(Text("\(PetFeedback.maxLength)자 중 \(draft.message.count)자"))
            }
            .petFont(12).foregroundStyle(over ? HabitatStyle.danger : HabitatStyle.muted)
        }
    }

    // 처리 결과 메일. 고르기 전에는 꺼져 있고(App Store 심사 지침 5.1.1(ii)), 고르면 이메일 입력란이 나온다.
    private var replyField: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $draft.wantsReply.animation(store.reducedMotion ? nil : .easeInOut(duration: 0.18))) {
                Text("처리 결과를 이메일로 받기").petFont(14, .medium)
            }
            .toggleStyle(.checkbox).petPointer().disabled(phase == .sending)
            .onChange(of: draft.wantsReply) { _, on in focus = on ? .email : .message }
            if draft.wantsReply {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("이메일 주소", text: $draft.email, prompt: Text(verbatim: "name@example.com"))
                        .textFieldStyle(.plain).textContentType(.emailAddress).autocorrectionDisabled()
                        .petFont(14).focused($focus, equals: .email)
                        .padding(.horizontal, 14).frame(height: 40)
                        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(emailInvalid ? HabitatStyle.danger : .white.opacity(focus == .email ? 0.25 : 0.08), lineWidth: 1))
                        .accessibilityValue(emailInvalid ? Text("이메일 주소 형식이 맞지 않습니다") : Text(draft.email))
                        .disabled(phase == .sending)
                    if emailInvalid {
                        Label("이메일 주소 형식이 맞지 않습니다", systemImage: "exclamationmark.circle")
                            .petFont(12.5).foregroundStyle(HabitatStyle.danger)
                    }
                    Text("처리 결과를 알리는 데만 쓰고, 알린 뒤 지웁니다. 알리지 못해도 90일 뒤에 지웁니다.")
                        .petFont(12.5).foregroundStyle(HabitatStyle.muted).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 22)
                .transition(.opacity)
            }
        }
    }

    // 함께 보내는 정보. 접어 두지만 펼치면 보낼 값을 그대로 보여 준다.
    private var contextList: some View {
        VStack(alignment: .leading, spacing: 10) {
            DisclosureGroup(isExpanded: $showsContext) {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(context.sections) { section in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(section.title).petFont(12.5, .semibold).foregroundStyle(HabitatStyle.secondary)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(section.fields, id: \.key) { field in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(field.label).foregroundStyle(HabitatStyle.muted).frame(width: 150, alignment: .leading)
                                    Text(verbatim: field.value.shown.isEmpty ? "-" : field.value.shown).foregroundStyle(HabitatStyle.ink)
                                        .textSelection(.enabled)
                                    Spacer(minLength: 0)
                                }
                                .petFont(12.5)
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
                .padding(.top, 12).padding(.leading, 4)
            } label: {
                Text("함께 보내는 정보").petFont(14, .medium)
            }
            .petPointer()
            Text("앱과 macOS 버전, 기기 모델, 지금 펫의 상태와 주요 설정을 함께 보내 문제를 찾는 데 씁니다. 펫 이름, 위치, 기기 고유 번호는 보내지 않습니다.")
                .petFont(12.5).foregroundStyle(HabitatStyle.muted).fixedSize(horizontal: false, vertical: true)
            Link("개인정보 처리방침", destination: PetSettingsView.privacyPolicy).petFont(12.5).petPointer()
        }
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 16) {
            if case .failed(let outcome) = phase {
                Label(failureText(outcome), systemImage: "exclamationmark.triangle")
                    .petFont(13).foregroundStyle(HabitatStyle.secondary).fixedSize(horizontal: false, vertical: true)
            } else if phase == .sending {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("보내는 중")
                }
                .petFont(13).foregroundStyle(HabitatStyle.secondary)
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 0)
            PetPrimaryButton(title: "보내기", symbol: "paperplane", height: 40, padding: 22) { send() }
                .fixedSize()
                .disabled(!canSend)
                .opacity(canSend ? 1 : 0.45)
                .keyboardShortcut(.return, modifiers: .command)
                .help(Text("보내기"))
                .accessibilityHint(canSend ? Text(verbatim: "") : Text("의견을 적어야 보낼 수 있습니다"))
        }
    }

    private var thanks: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "checkmark.circle").font(.system(size: 30, weight: .medium)).foregroundStyle(HabitatStyle.green)
                .accessibilityHidden(true)
            Text("보내 주셔서 고맙습니다").petFont(18, .semibold).accessibilityAddTraits(.isHeader)
            Text(draft.wantsReply ? "꼼꼼히 읽어 보고, 처리 결과를 남겨 주신 이메일로 알려 드릴게요." : "꼼꼼히 읽어 보고 다음 업데이트에 반영할게요.")
                .petFont(14).foregroundStyle(HabitatStyle.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                PetPrimaryButton(title: "닫기", height: 40, padding: 22) {
                    draft.clear()
                    onClose()
                }
                .fixedSize()
                Button("다른 의견 보내기") {
                    draft.clear()
                    phase = .writing
                    focus = .message
                }
                .buttonStyle(.link).petPointer().petFont(13)
            }
            .padding(.top, 8)
        }
    }

    private func failureText(_ outcome: PetFeedback.Outcome) -> LocalizedStringKey {
        switch outcome {
        case .busy: "잠시 동안 너무 많이 보냈습니다. 한 시간쯤 뒤에 다시 보내 주세요."
        case .rejected: "보낼 내용을 확인하지 못했습니다. 앱을 최신 버전으로 업데이트한 뒤 다시 보내 주세요."
        default: "보내지 못했습니다. 인터넷 연결을 확인하고 다시 보내 주세요. 쓴 글은 그대로 남아 있습니다."
        }
    }

    private func send() {
        guard canSend else { return }
        let message = draft.message
        let email = draft.wantsReply ? draft.email : nil
        let context = context
        phase = .sending
        Task {
            let outcome = await PetFeedback.send(message: message, email: email, context: context)
            if outcome == .sent {
                phase = .sent
                AccessibilityNotification.Announcement(String(localized: "피드백을 보냈습니다")).post()
            } else {
                phase = .failed(outcome)
                AccessibilityNotification.Announcement(String(localized: "피드백을 보내지 못했습니다")).post()
            }
        }
    }
}

#Preview("피드백") {
    PetFeedbackView().environmentObject(PetStore(startTimer: false))
        .frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() }
        .preferredColorScheme(.dark)
}
