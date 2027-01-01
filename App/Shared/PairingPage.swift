import BijouCore
import Foundation

/// The page on the phone. It shows nothing that came from outside.
enum PairingPage {
    static func response(to answer: Pairing.Answer) -> Data {
        let page =
            switch answer {
            case .form: html(form(problem: nil))
            case .badLink(.empty): html(form(problem: "Paste the link first."))
            case .badLink(.notALink): html(form(problem: "That is not an add-on link."))
            case .received: html("<h1>Look at your TV</h1><p>Confirm the add-on there. You can close this page.</p>")
            case .expired: html("<h1>This code no longer works</h1><p>Scan the new code on your TV.</p>")
            case .notFound: html("<h1>Not found</h1><p>Scan the code on your TV.</p>")
            }
        let status =
            switch answer {
            case .form, .received: "200 OK"
            case .badLink: "400 Bad Request"
            case .expired: "410 Gone"
            case .notFound: "404 Not Found"
            }
        let head = [
            "HTTP/1.1 \(status)", "Content-Type: text/html; charset=utf-8", "Content-Length: \(page.utf8.count)",
            "Cache-Control: no-store", "Referrer-Policy: no-referrer", "Connection: close",
            "Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; form-action 'self'",
        ]
        return Data((head.joined(separator: "\r\n") + "\r\n\r\n" + page).utf8)
    }

    private static func form(problem: String?) -> String {
        """
        <h1>Add an add-on</h1>
        <form method="post">
        <textarea name="link" rows="5" aria-label="Add-on link" placeholder="Paste the add-on link here" \
        autocapitalize="off" autocomplete="off" autocorrect="off" spellcheck="false" autofocus></textarea>
        \(problem.map { "<p class=\"problem\" role=\"alert\">\($0)</p>" } ?? "")
        <button>Send to TV</button>
        </form>
        """
    }

    private static func html(_ body: String) -> String {
        """
        <!doctype html><html lang="en"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1"><title>Add-on</title><style>
        :root { color-scheme: light dark; font: -apple-system-body; }
        body { font-family: -apple-system, system-ui, sans-serif; margin: 0 auto; max-width: 32rem; padding: 2rem 1.25rem; }
        h1 { font-size: 1.75rem; }
        textarea, button { box-sizing: border-box; width: 100%; font: inherit; font-size: 1.0625rem; border-radius: 12px; }
        textarea { padding: 1rem; border: 1px solid #8888; background: Field; color: FieldText; }
        button { margin-top: 1rem; padding: 1rem; border: 0; font-weight: 600; background: CanvasText; color: Canvas; }
        .problem { color: #d70015; } @media (prefers-color-scheme: dark) { .problem { color: #ff6961; } }
        </style></head><body>\(body)</body></html>
        """
    }
}
