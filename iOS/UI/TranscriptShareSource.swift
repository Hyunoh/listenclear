import UIKit

/// 기록 텍스트 공유 항목 (2026-11-24).
/// 공유 대상마다 받는 형태가 달라 `UIActivityItemSource`로 대상별로 고른다.
/// - AirDrop·파일에 저장: `.txt` 파일 (글만 보내면 `.data` 파일로 저장되는 곳이 있다)
/// - 그 외(복사·메모·메시지·메일·카카오톡 등): 글 그대로
final class TranscriptShareSource: NSObject, UIActivityItemSource {
    /// '파일에 저장' 활동의 식별자
    private static let saveToFilesType = "com.apple.DocumentManagerUICore.SaveToFiles"

    private let text: String
    /// 예: "ListenClear 2026-11-23 1159.txt" (ASCII만)
    private let fileName: String
    private let subject: String

    init(text: String, fileName: String, subject: String) {
        self.text = text
        self.fileName = fileName
        self.subject = subject
        super.init()
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        text
    }

    func activityViewController(_ activityViewController: UIActivityViewController,
                                itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
        let wantsFile = activityType == .airDrop
            || activityType?.rawValue == Self.saveToFilesType
        guard wantsFile else { return text }

        // 임시 폴더에 .txt 파일로 쓴다 (같은 이름이면 덮어씀). 실패하면 글로 보낸다
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try Data(text.utf8).write(to: url, options: .atomic)
            return url
        } catch {
            return text
        }
    }

    func activityViewController(_ activityViewController: UIActivityViewController,
                                subjectForActivityType activityType: UIActivity.ActivityType?) -> String {
        subject
    }
}

/// 공유 화면(`UIActivityViewController`)을 가장 위에 떠 있는 화면에서 연다.
/// SwiftUI `.sheet`가 열려 있어도 그 위에 뜨도록 맨 위 presentedViewController에서 띄운다.
enum SharePresenter {
    @MainActor
    static func present(_ items: [Any]) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first,
              var top = window.rootViewController else { return }
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }

        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // iPad 등 팝오버로 뜨는 환경에서 앵커가 없으면 비정상 종료하므로 항상 지정한다
        if let popover = controller.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 1,
                                        width: 1, height: 1)
            popover.permittedArrowDirections = [.down]
        }
        top.present(controller, animated: true)
    }
}
