"""Faux serveur de l'API Bot Telegram (HTTPS, certificat signé par l'autorité du banc), pour le banc des agents.
getMe répond pour tout jeton bien formé ; sendMessage est journalisé (chat et texte) ; getUpdates attend puis
renvoie une liste vide ; toute autre méthode répond ok. Aucun message ne part vers Telegram."""
import json
import ssl
import sys
import time
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LOG, CERT, KEY = sys.argv[1], sys.argv[2], sys.argv[3]
COUNT = [0]


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def _params(self):
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0)) if self.command == "POST" else b""
        params = dict(urllib.parse.parse_qsl(urllib.parse.urlsplit(self.path).query))
        if raw:
            ctype = self.headers.get("Content-Type") or ""
            if "json" in ctype:
                try:
                    params.update(json.loads(raw))
                except ValueError:
                    pass
            elif "x-www-form-urlencoded" in ctype:
                params.update(urllib.parse.parse_qsl(raw.decode("utf-8", "replace")))
        return params

    def handle_one(self):
        parts = urllib.parse.urlsplit(self.path).path.strip("/").split("/")
        method = parts[-1] if len(parts) >= 2 and parts[0].startswith("bot") else ""
        params = self._params()
        if method == "getMe":
            result = {"id": 900000001, "is_bot": True, "first_name": "Banc", "username": "banc_agent_bot",
                      "can_join_groups": False, "can_read_all_group_messages": False, "supports_inline_queries": False}
        elif method == "getUpdates":
            time.sleep(min(float(params.get("timeout") or 0), 20))
            result = []
        elif method == "sendMessage":
            COUNT[0] += 1
            with open(LOG, "a", encoding="utf-8") as fh:
                fh.write(json.dumps({"t": time.time(), "chat_id": str(params.get("chat_id")),
                                     "text": params.get("text")}, ensure_ascii=False) + "\n")
            result = {"message_id": COUNT[0], "date": int(time.time()),
                      "chat": {"id": int(str(params.get("chat_id") or 0) or 0), "type": "private"},
                      "text": params.get("text")}
        else:
            result = True
        data = json.dumps({"ok": True, "result": result}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    do_GET = do_POST = handle_one


srv = ThreadingHTTPServer(("0.0.0.0", 443), H)
ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
ctx.load_cert_chain(CERT, KEY)
srv.socket = ctx.wrap_socket(srv.socket, server_side=True)
srv.serve_forever()
