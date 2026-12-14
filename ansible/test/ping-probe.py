# Nimmt in der Test-VM die Meldungen des Backups entgegen und schreibt die aufgerufenen Pfade
# nach /run/ping-probe.log. Ersetzt dort den Wächter-Dienst, siehe check.sh.
import http.server


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        with open("/run/ping-probe.log", "a") as log:
            log.write(self.path + "\n")
        self.send_response(200)
        self.end_headers()

    def log_message(self, *args):
        pass


http.server.HTTPServer(("127.0.0.1", 8099), Handler).serve_forever()
