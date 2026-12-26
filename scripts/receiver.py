import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import os

DELAY = float(os.getenv("DELAY", "0.2"))

class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        self.rfile.read(int(self.headers["content-length"]))
        time.sleep(DELAY)
        self.send_response(200)
        self.end_headers()

    def log_message(self, *args):
        pass

ThreadingHTTPServer.request_queue_size = 128
server = ThreadingHTTPServer(("127.0.0.1", 9000), Handler)
print("Receiver is listening on 127.0.0.1:9000", flush=True)
server.serve_forever()