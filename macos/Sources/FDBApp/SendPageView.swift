// The CLI's own review page for the unsent drafts, shown in-app:
// `letters` writes outbox/send.html, and this sheet renders it as-is
// in a WebView. The app never writes or edits the page — it only
// displays what the CLI generated. Links inside the page (mailto:,
// Gmail compose) still go to the mail app or browser, as the page
// intends; only the local file itself loads in the sheet.

import AppKit
import SwiftUI
import WebKit

/// Whether the review page exists yet — the one decision both the
/// sheet and the sidebar pane make, kept out of the views so it can
/// be tested without rendering.
enum ReviewPageState: Equatable {
    case ready(URL)
    case missing

    static func load(fileURL: URL) -> ReviewPageState {
        FileManager.default.fileExists(atPath: fileURL.path) ? .ready(fileURL) : .missing
    }
}

struct SendPageView: View {
    let fileURL: URL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Review drafts").font(.headline)
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
            Divider()
            switch ReviewPageState.load(fileURL: fileURL) {
            case .ready(let url):
                SendPageWebView(fileURL: url)
            case .missing:
                ContentUnavailableView("No send page yet",
                                       systemImage: "doc.text",
                                       description: Text("Write letters first — the send page is generated when drafts are written."))
            }
        }
        .frame(minWidth: 600, minHeight: 520)
    }
}

/// The same page as a full sidebar pane (Get started, between Write
/// letters and Send), for reviewing drafts without a sheet. The
/// walkthrough's pause keeps the sheet above.
struct ReviewDraftsView: View {
    let fileURL: URL

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("The drafts `letters` wrote, as the tool printed them. Nothing here is sent until you run Send.")
                .font(.callout).foregroundStyle(.secondary)
                .padding(12)
            Divider()
            switch ReviewPageState.load(fileURL: fileURL) {
            case .ready(let url):
                SendPageWebView(fileURL: url)
            case .missing:
                ContentUnavailableView("No send page yet",
                                       systemImage: "doc.text",
                                       description: Text("Write letters first — the send page is generated when drafts are written."))
            }
        }
        .navigationTitle("Review drafts")
    }
}

struct SendPageWebView: NSViewRepresentable {
    let fileURL: URL

    func makeNSView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.navigationDelegate = context.coordinator
        webView.loadFileURL(fileURL, allowingReadAccessTo: fileURL.deletingLastPathComponent())
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            // The local page itself stays in the sheet; everything the
            // page links out to (mailto:, Gmail compose) goes to the
            // mail app or browser, exactly as a browser tab would.
            if navigationAction.request.url?.scheme == "file" {
                decisionHandler(.allow)
            } else if let url = navigationAction.request.url {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.cancel)
            }
        }
    }
}
