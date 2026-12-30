import SwiftUI

// 피드백 보내기 화면(EOLLA-213). 설정의 "피드백" 카드와 메뉴 막대의 "피드백 보내기"에서 연다.
// 관리 창 안의 판에 펼친다(설정, 도감과 같은 PetPage). 따로 작은 창을 띄우지 않는다(사용자 결정, 2026-11-12).
// 보낼 진단 정보는 "함께 전송되는 정보"에 모두 보여 준다(App Store 심사 지침 5.1.1). 보내는 방법과 형식은 PetFeedback에 있다.
// 낙관적으로 처리한다(사용자 결정, 2026-11-30): 전송을 누르면 바로 감사 화면을 보이고, 실제 전송과 다시 보내기는
// PetFeedbackOutbox가 뒤에서 한다. 대기열에 저장하지 못했을 때만 실패를 안내한다.
// 문구는 사용자가 피드백 화면 문구 정리 문서에서 정했다(2026-11-30).
struct PetFeedbackView: View {
    @EnvironmentObject private var store: PetStore
    @ObservedObject private var draft = PetFeedbackDraft.shared
    var onClose: () -> Void = {}
    @State private var saveFailed = false
    @State private var sent = false
    // 감사 화면 문구를 고르려고 보낸 순간의 선택을 기억한다(쓰던 글은 보내자마자 비운다).
    @State private var sentWithEmail = false
    @State private var showsContext = false
    @FocusState private var focus: Field?

    private enum Field { case message, email }

    private var context: PetFeedback.Context { PetFeedback.context(store: store) }
    private var trimmed: String { draft.message.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var emailInvalid: Bool { draft.wantsReply && !draft.email.isEmpty && !PetFeedback.isEmail(draft.email) }
    private var canSend: Bool {
        !trimmed.isEmpty && draft.message.count <= PetFeedback.maxLength && (!draft.wantsReply || PetFeedback.isEmail(draft.email))
    }
    // 전송 뒤 1분 동안은 다시 보낼 수 없다(EOLLA-223, PetFeedbackOutbox.cooldown).
    private func coolingDown(_ now: Date) -> Bool { PetFeedbackOutbox.shared.cooldownRemaining(now: now) > 0 }

    var body: some View {
        PetPage(title: "피드백 보내기", width: 640, onClose: onClose) {
            if sent { thanks } else { form }
        }
        .onAppear { if !sent { focus = .message } }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 28) {
            Text("Eolla를 쓰면서 불편했던 점이나 바라는 점을 알려주세요")
                .petFont(14).foregroundStyle(HabitatStyle.secondary).fixedSize(horizontal: false, vertical: true)
            messageField
            replyField
            contextList
            if saveFailed {
                Label("피드백을 저장하지 못했습니다. 다시 시도해 주세요.", systemImage: "exclamationmark.circle")
                    .petFont(13).foregroundStyle(HabitatStyle.danger)
            }
            footer
        }
    }

    // 입력란. 비어 있을 때만 안내 글자를 겹쳐 둔다(VoiceOver는 입력란 이름으로 읽는다).
    private var messageField: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $draft.message)
                    .font(PetFont.font(14)).scrollContentBackground(.hidden)
                    .focused($focus, equals: .message)
                    .accessibilityLabel(Text("피드백"))
                if draft.message.isEmpty {
                    Text("피드백을 입력하세요").petFont(14).foregroundStyle(HabitatStyle.muted)
                        .padding(.leading, 5).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .padding(14).frame(height: 200)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.white.opacity(focus == .message ? 0.25 : 0.08), lineWidth: 1))
            let over = draft.message.count > PetFeedback.maxLength
            HStack {
                if over { Text("최대 2,000자까지 입력할 수 있습니다") }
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
            .toggleStyle(.checkbox).petPointer()
            .onChange(of: draft.wantsReply) { _, on in focus = on ? .email : .message }
            if draft.wantsReply {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("이메일 주소", text: $draft.email, prompt: Text("이메일 주소"))
                        .textInputSuggestions { ForEach(emailSuggestions, id: \.self) { Text(verbatim: $0).textInputCompletion($0) } }
                        .textFieldStyle(.plain).textContentType(.emailAddress).autocorrectionDisabled()
                        .petFont(14).focused($focus, equals: .email)
                        .padding(.horizontal, 14).frame(height: 40)
                        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(emailInvalid ? HabitatStyle.danger : .white.opacity(focus == .email ? 0.25 : 0.08), lineWidth: 1))
                        .accessibilityValue(emailInvalid ? Text("이메일 주소가 올바르지 않습니다.") : Text(draft.email))
                    if emailInvalid {
                        Label("이메일 주소가 올바르지 않습니다.", systemImage: "exclamationmark.circle")
                            .petFont(12.5).foregroundStyle(HabitatStyle.danger)
                    }
                }
                .padding(.leading, 22)
                .transition(.opacity)
            }
        }
    }

    // 함께 전송되는 정보. 접어 두지만 펼치면 보낼 값을 그대로 보여 준다.
    // 여닫는 줄은 줄 전체를 누를 수 있는 버튼이다. 기본 DisclosureGroup은 꺾쇠와 글자만 눌려 잘 안 눌렸다(사용자 의견, 2026-11-30).
    // 모양과 동작은 확률 화면의 펼치기 줄(PetOddsView.disclosure)과 같다.
    private var contextList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(store.reducedMotion ? nil : .easeInOut(duration: 0.2)) { showsContext.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                        .rotationEffect(.degrees(showsContext ? 90 : 0))
                        .foregroundStyle(HabitatStyle.muted)
                    Text("함께 전송되는 정보").petFont(14, .medium)
                    Spacer(minLength: 8)
                }
                .frame(height: 36).contentShape(Rectangle())
            }
            .buttonStyle(.plain).petPointer()
            .accessibilityValue(showsContext ? Text("펼침") : Text("접힘"))
            if showsContext {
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
                .padding(.top, 4).padding(.leading, 20)
                .transition(.opacity)
            }
        }
    }

    // 이메일 아이디를 치면 자주 쓰는 메일 주소를 이어 붙여 추천한다. "@" 뒤를 치기 시작하면 그 글자로 시작하는 곳만 남긴다.
    private static let emailDomains = ["gmail.com", "naver.com", "icloud.com", "daum.net", "hanmail.net", "kakao.com", "outlook.com", "nate.com"]

    private var emailSuggestions: [String] {
        let text = draft.email.trimmingCharacters(in: .whitespaces)
        let parts = text.split(separator: "@", omittingEmptySubsequences: false)
        guard let id = parts.first, !id.isEmpty, parts.count <= 2, !text.contains(" ") else { return [] }
        let typed = parts.count == 2 ? parts[1].lowercased() : ""
        return Self.emailDomains.filter { $0.hasPrefix(typed) && $0 != typed }.map { "\(id)@\($0)" }
    }

    // 1초마다 다시 그려 1분 기다림이 끝나면 버튼이 저절로 켜진다.
    private var footer: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let waiting = coolingDown(timeline.date)
            let ready = canSend && !waiting
            HStack(spacing: 16) {
                if waiting {
                    Text("1분 뒤에 다시 전송할 수 있습니다").petFont(13).foregroundStyle(HabitatStyle.secondary)
                }
                Spacer(minLength: 0)
                PetPrimaryButton(title: "전송", symbol: "paperplane", height: 40, padding: 22) { send() }
                    .fixedSize()
                    .disabled(!ready)
                    .opacity(ready ? 1 : 0.45)
                    .keyboardShortcut(.return, modifiers: .command)
                    .help(Text("전송"))
                    .accessibilityHint(ready ? Text(verbatim: "") : waiting ? Text("1분 뒤에 다시 전송할 수 있습니다") : Text("피드백을 입력해야 전송할 수 있습니다"))
            }
        }
    }

    private var thanks: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "checkmark.circle").font(.system(size: 30, weight: .medium)).foregroundStyle(HabitatStyle.green)
                .accessibilityHidden(true)
            Text("감사합니다").petFont(18, .semibold).accessibilityAddTraits(.isHeader)
            Text(sentWithEmail
                 ? "피드백 처리가 완료되면, 결과를 이메일로 전송해드리겠습니다. 참여해 주셔서 감사합니다."
                 : "피드백 처리가 완료되면, 추후 업데이트에 반영됩니다. 참여해 주셔서 감사합니다.")
                .petFont(14).foregroundStyle(HabitatStyle.secondary).fixedSize(horizontal: false, vertical: true)
            PetPrimaryButton(title: "닫기", height: 40, padding: 22) {
                sent = false
                onClose()
            }
            .fixedSize()
            .padding(.top, 8)
        }
    }

    // 본문을 만들어 보낼 줄에 넣고 바로 감사 화면으로 넘어간다. 실제 전송은 PetFeedbackOutbox가 한다.
    private func send() {
        guard canSend, !coolingDown(Date()) else { return }
        let requestId = UUID()
        let email = draft.wantsReply ? draft.email : nil
        do {
            let body = try PetFeedback.body(requestId: requestId, message: draft.message, email: email, context: context)
            try PetFeedbackOutbox.shared.enqueue(id: requestId, body: body)
        } catch {
            saveFailed = true
            AccessibilityNotification.Announcement(String(localized: "피드백을 저장하지 못했습니다. 다시 시도해 주세요.")).post()
            return
        }
        saveFailed = false
        sentWithEmail = email != nil
        draft.clear()
        sent = true
        AccessibilityNotification.Announcement(String(localized: "피드백을 전송했습니다")).post()
    }
}

#Preview("피드백") {
    PetFeedbackView().environmentObject(PetStore(startTimer: false))
        .frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() }
        .preferredColorScheme(.dark)
}
