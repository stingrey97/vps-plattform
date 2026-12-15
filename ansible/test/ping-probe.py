# Nimmt in der Test-VM die Meldungen von Backup und Zustandsprüfung entgegen und schreibt die
# aufgerufenen Pfade nach /run/ping-probe.log. Ersetzt dort den Wächter-Dienst, siehe check.sh.
import http.server


class Handler(http.server.BaseHTTPRequestHandler):
    def notiere(self):
        with open("/run/ping-probe.log", "a") as log:
            log.write(self.path + "\n")
        self.send_response(200)
        self.end_headers()

    def do_GET(self):
        self.notiere()

    # Die Zustandsprüfung schickt den Befund als Inhalt mit.
    def do_POST(self):
        self.rfile.read(int(self.headers.get("Content-Length", 0)))
        self.notiere()

    def log_message(self, *args):
        pass


http.server.HTTPServer(("127.0.0.1", 8099), Handler).serve_forever()
