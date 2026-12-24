"""Local dev server for the Nimbara Builder plugin's sync bridge (tools/plugin).

    python tools/devserver.py            (from the repo root; listens on 127.0.0.1:8765)

GET  /<repo path>        -> the file (the plugin writes it into a Studio script)
POST /upload/<name>      -> saves the body as tools/blender/out/<name> (Studio -> disk: layouts, scene dumps)
Only binds to localhost; upload names are plain file names, nothing else on disk is written.
"""
import http.server, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "tools", "blender", "out")


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k):
        super().__init__(*a, directory=ROOT, **k)

    def do_POST(self):
        m = re.fullmatch(r"/upload/([\w.\-]+)", self.path)
        if not m:
            self.send_error(404)
            return
        n = int(self.headers.get("Content-Length", 0))
        body = self.rfile.read(n)
        os.makedirs(OUT, exist_ok=True)
        with open(os.path.join(OUT, m.group(1)), "wb") as f:
            f.write(body)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"ok %d" % len(body))

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1]) if len(sys.argv) > 1 else 8765), Handler).serve_forever()
