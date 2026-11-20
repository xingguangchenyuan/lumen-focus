"""Serve a local, offline-only Flutter build for integration review."""
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from functools import partial
import argparse

parser = argparse.ArgumentParser()
parser.add_argument('--port', type=int, default=8765)
options = parser.parse_args()
root = Path(__file__).resolve().parent.parent / 'build/web'

class Handler(SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Cache-Control', 'no-cache')
        self.send_header('Cross-Origin-Opener-Policy', 'same-origin')
        self.send_header('Cross-Origin-Embedder-Policy', 'credentialless')
        super().end_headers()

if not root.joinpath('index.html').is_file():
    raise SystemExit('Run flutter build web first.')
print(f'Serving Flutter review at http://127.0.0.1:{options.port}', flush=True)
ThreadingHTTPServer(('127.0.0.1', options.port), partial(Handler, directory=str(root))).serve_forever()
