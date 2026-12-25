"""Test-only static mount mirroring the public /web/ URL and exact generated Pages headers."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path("dist").resolve()
HEADERS = []
for line in (ROOT / "_headers").read_text(encoding="utf-8").splitlines():
    if line.startswith("  "):
        key, value = line.strip().split(":", 1)
        HEADERS.append((key, value.strip()))


class NestedPreview(SimpleHTTPRequestHandler):
    def do_GET(self):
        # Test-only document with a script not in the exact deployment CSP hashes.
        if urlsplit(self.path).path == "/web/csp-probe":
            data = b'<!doctype html><p id="probe">Not executed</p><script>document.getElementById("probe").textContent="Unexpected execution"</script>'
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
            return
        super().do_GET()

    def translate_path(self, path):
        if path == "/web" or path.startswith("/web/"):
            path = path[4:] or "/"
        return super().translate_path(path)

    def end_headers(self):
        if urlsplit(self.path).path.startswith("/web/"):
            for key, value in HEADERS:
                self.send_header(key, value)
        super().end_headers()


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", 4173), partial(NestedPreview, directory=str(ROOT))).serve_forever()
