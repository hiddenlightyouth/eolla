import SwiftUI

// 공지사항 화면(EOLLA-339, docs/feature-notices.md). 첫 화면 오른쪽 아래 "공지사항" 링크로 연다.
// 목록은 고정 공지 먼저, 그다음 게시가 늦은 순서의 줄이고, 줄을 누르면 같은 창 안에서 본문(마크다운)을 연다. X나 Esc로 목록으로 돌아간다.
// 안 읽은 공지는 줄 왼쪽에 금빛 점을 찍고 VoiceOver 값에 "새 공지"를 적는다. 목록은 서버가 주고(PetNoticeBoard) 이 Mac에 기억한다.
struct PetNoticesView: View {
    @ObservedObject private var board = PetNoticeBoard.shared
    var onClose: () -> Void = {}
    @State private var selected: String?

    var body: some View {
        Group {
            if let id = selected, let notice = board.notices.first(where: { $0.id == id }) {
                PetPage(title: "공지사항", width: 720, onClose: { selected = nil }) {
                    PetNoticeDetail(notice: notice)
                }
                .transition(.opacity)
            } else {
                PetPage(title: "공지사항", width: 720, onClose: onClose) {
                    list
                } trailing: {
                    refreshButton
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: selected)
        .task { await board.opened() }
    }

    @ViewBuilder private var list: some View {
        let notices = board.visible()
        if notices.isEmpty {
            // 글이 없으면 선 아이콘과 한 줄을 창 가운데에 둔다(EOLLA-341, PetBoardEmpty).
            PetBoardEmpty(text: board.loading && board.checkedAt == nil ? "공지사항을 확인하는 중" : "공지사항이 없어요", message: board.message)
                .petPageCentered()
        } else {
            rows(notices)
        }
    }

    private func rows(_ notices: [PetNotice]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(notices) { notice in
                PetNoticeRow(notice: notice, fresh: board.isNew(notice)) {
                    board.markRead(notice)
                    PetAnalytics.shared.log("notice_opened", ["notice": notice.id, "pinned": notice.pinned])
                    selected = notice.id
                }
            }
            if let message = board.message {
                Text(verbatim: message).petFont(12, .semibold).foregroundStyle(HabitatStyle.secondary).padding(.top, 6)
            }
        }
    }

    // 새로 고침 중에도 크기가 바뀌지 않게 자리를 고정한다(이벤트 화면과 같은 모양).
    private var refreshButton: some View {
        ZStack {
            if board.loading {
                ProgressView().controlSize(.small).accessibilityLabel(Text("공지사항을 확인하는 중"))
            } else {
                Button { Task { await board.refresh() } } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 14, weight: .semibold))
                        .frame(width: 40, height: 40).contentShape(Circle())
                }
                .buttonStyle(.plain).petPointer().petGlass(in: Circle())
                .help("공지사항 다시 확인하기").accessibilityLabel("공지사항 다시 확인하기")
                .accessibilityInputLabels([Text("공지사항 다시 확인하기"), Text("새로 고침")])
            }
        }
        .frame(width: 40, height: 40)
    }
}

// 공지 한 줄. 왼쪽 점(안 읽음), 고정 표시, 제목, 날짜, 오른쪽 화살표 기호다.
private struct PetNoticeRow: View {
    let notice: PetNotice
    let fresh: Bool
    let open: () -> Void
    @State private var hovering = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 18, style: .continuous) }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                Circle().fill(fresh ? HabitatStyle.gold : .clear).frame(width: 8, height: 8).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        if notice.pinned {
                            Label("고정", systemImage: "pin.fill").labelStyle(.titleAndIcon)
                                .petFont(11.5, .bold).foregroundStyle(HabitatStyle.gold)
                        }
                        Text(verbatim: notice.titleText).petFont(16, fresh ? .bold : .semibold).lineLimit(1)
                    }
                    Text(verbatim: notice.dateText).petFont(12.5).monospacedDigit().foregroundStyle(HabitatStyle.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(HabitatStyle.muted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
            .background { shape.fill(.white.opacity(hovering ? 0.075 : 0.045)) }
            .overlay { shape.strokeBorder(.white.opacity(0.07), lineWidth: 1) }
            .contentShape(shape)
        }
        .buttonStyle(.plain).petPointer()
        .onHover { hovering = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: notice.titleText))
        .accessibilityValue(Self.value(notice: notice, fresh: fresh))
        .accessibilityHint("자세히 보기")
        .accessibilityAddTraits(.isButton)
        .accessibilityInputLabels([Text(verbatim: notice.titleText)])
    }

    private static func value(notice: PetNotice, fresh: Bool) -> Text {
        var parts: [Text] = []
        if fresh { parts.append(Text("새 공지")) }
        if notice.pinned { parts.append(Text("고정")) }
        parts.append(Text(verbatim: notice.dateText))
        return parts.dropFirst().reduce(parts[0]) { $0 + Text(verbatim: ", ") + $1 }
    }
}

// 공지 본문. 고정 표시, 큰 제목, 게시일, 구분선, 마크다운 본문 순서다.
private struct PetNoticeDetail: View {
    let notice: PetNotice

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if notice.pinned {
                Label("고정", systemImage: "pin.fill").petFont(13, .bold).foregroundStyle(HabitatStyle.gold).padding(.bottom, 12)
            }
            Text(verbatim: notice.titleText).petFont(30, .bold).lineSpacing(6).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: notice.dateText).petFont(13.5).monospacedDigit().foregroundStyle(HabitatStyle.secondary).padding(.top, 10)
            Rectangle().fill(.white.opacity(0.1)).frame(height: 1).padding(.vertical, 26).accessibilityHidden(true)
            PetMarkdownView(source: notice.bodyText, size: 15.5)
        }
    }
}

private extension PetNotice {
    static let preview = PetNotice(id: "n1", title: ["ko": "1.3.0 업데이트 안내"],
                                   body: ["ko": "## 새로 생긴 것\n\n- 이벤트 화면\n- **공지사항**\n\n자세한 것은 [홈페이지](https://eolla.hidly.dev)에서 보세요."],
                                   publishedAt: .now, pinned: true)
}

#Preview("공지 자세히") {
    PetNoticeDetail(notice: .preview).padding(40).frame(width: 800, height: 600).background { HabitatSurface() }.foregroundStyle(HabitatStyle.ink)
}
#Preview("공지사항") { PetNoticesView().frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() } }
