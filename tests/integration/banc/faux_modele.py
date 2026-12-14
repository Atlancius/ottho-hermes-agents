"""Faux fournisseur de modèle (API OpenAI Chat Completions), sans clé ni coût, pour le banc des agents.
Réponses scriptées pour un tour de l'agent mail : mail_triage, puis (prospect) mail_save_draft et mail_notify,
puis une note finale. Toute autre requête reçoit un court texte. Chaque requête est journalisée (outils reçus)."""
import json
import re
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LOG = sys.argv[1] if len(sys.argv) > 1 else "/banc/logs/modele.jsonl"
PORT = int(sys.argv[2]) if len(sys.argv) > 2 else 8080
REF = re.compile(r"\bM\d{1,12}\b")


def text_of(content):
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return " ".join(p.get("text", "") for p in content if isinstance(p, dict))
    return ""


def decide(body):
    msgs = body.get("messages") or []
    tools = [t.get("function", {}).get("name") for t in body.get("tools") or []]
    users = [text_of(m.get("content")) for m in msgs if m.get("role") == "user"]
    first = users[0] if users else ""
    called = [tc.get("function", {}).get("name") for m in msgs if m.get("role") == "assistant"
              for tc in (m.get("tool_calls") or [])]
    m = REF.search(first)
    if "mail_triage" not in tools or not m:
        return None, "Compris."
    ref, low = m.group(0), first.lower()
    prospect = "devis" in low
    if "mail_triage" not in called:
        return ("mail_triage", {"ref": ref, "category": "clients" if prospect else "newsletters",
                                "needs_reply": prospect, "brand": "principale",
                                "register": "chaleureux" if prospect else "neutre",
                                "priority": "haute" if prospect else "basse",
                                "summary": "Demande de devis d'un prospect." if prospect else "Lettre d'information."}), None
    if prospect and "mail_save_draft" not in called:
        return ("mail_save_draft", {"ref": ref, "body": "Bonjour,\n\nMerci pour votre demande de devis. "
                                    "Je reviens vers vous avec une proposition [À COMPLÉTER : tarif et délai].\n\nBien à vous"}), None
    if prospect and "mail_notify" not in called:
        return ("mail_notify", {"ref": ref, "reason": "Prospect principale : demande de devis à traiter"}), None
    return None, ("Prospect classé dans clients, brouillon prêt, alerte envoyée." if prospect
                  else "Lettre d'information rangée, aucune réponse.")


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def _send(self, code, payload, ctype="application/json"):
        data = payload if isinstance(payload, bytes) else json.dumps(payload).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path.rstrip("/").endswith("/models"):
            return self._send(200, {"object": "list", "data": [{"id": "banc-modele", "object": "model", "owned_by": "banc"}]})
        self._send(404, {"error": {"message": "inconnu"}})

    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        try:
            body = json.loads(raw or b"{}")
        except ValueError:
            body = {}
        call, text = decide(body) if self.path.rstrip("/").endswith("/chat/completions") else (None, None)
        tools = [t.get("function", {}).get("name") for t in body.get("tools") or []]
        with open(LOG, "a", encoding="utf-8") as fh:
            fh.write(json.dumps({"t": time.time(), "path": self.path, "stream": bool(body.get("stream")),
                                 "tools": tools, "roles": [m.get("role") for m in body.get("messages") or []],
                                 "extrait": " ".join(text_of(([m for m in body.get("messages") or [] if m.get("role") == "user"]
                                                              or [{}])[-1].get("content")).split())[:240],
                                 "reponse": call[0] if call else (text or "")[:60]}, ensure_ascii=False) + "\n")
        if not self.path.rstrip("/").endswith("/chat/completions"):
            return self._send(404, {"error": {"message": f"chemin non simulé : {self.path}"}})
        model = body.get("model") or "banc-modele"
        tc = None
        if call:
            tc = {"index": 0, "id": f"call_{int(time.time() * 1000)}", "type": "function",
                  "function": {"name": call[0], "arguments": json.dumps(call[1], ensure_ascii=False)}}
        usage = {"prompt_tokens": 100, "completion_tokens": 20, "total_tokens": 120}
        if body.get("stream"):
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Cache-Control", "no-cache")
            self.end_headers()

            def chunk(delta, finish=None, extra=None):
                d = {"id": "chatcmpl-banc", "object": "chat.completion.chunk", "created": int(time.time()),
                     "model": model, "choices": [{"index": 0, "delta": delta, "finish_reason": finish}]}
                if extra:
                    d.update(extra)
                self.wfile.write(b"data: " + json.dumps(d, ensure_ascii=False).encode() + b"\n\n")
                self.wfile.flush()
            if tc:
                chunk({"role": "assistant", "content": None, "tool_calls": [tc]})
                chunk({}, "tool_calls")
            else:
                chunk({"role": "assistant", "content": text})
                chunk({}, "stop")
            if (body.get("stream_options") or {}).get("include_usage"):
                d = {"id": "chatcmpl-banc", "object": "chat.completion.chunk", "created": int(time.time()),
                     "model": model, "choices": [], "usage": usage}
                self.wfile.write(b"data: " + json.dumps(d).encode() + b"\n\n")
            self.wfile.write(b"data: [DONE]\n\n")
            self.wfile.flush()
            return
        msg = {"role": "assistant", "content": None if tc else text}
        if tc:
            msg["tool_calls"] = [{k: v for k, v in tc.items() if k != "index"}]
        self._send(200, {"id": "chatcmpl-banc", "object": "chat.completion", "created": int(time.time()), "model": model,
                         "choices": [{"index": 0, "message": msg, "finish_reason": "tool_calls" if tc else "stop"}],
                         "usage": usage})


ThreadingHTTPServer(("0.0.0.0", PORT), H).serve_forever()
