"""Boîte IMAP de test du banc (sur l'hôte, en root) : prépare les dossiers, dépose des mails, montre l'état.
  python3 boite.py dossiers                     crée « Clients et prospects » et « Newsletters » (dossiers existants de l'élève)
  python3 boite.py depose <prospect|newsletter> <n>
  python3 boite.py etat                         dossiers, nombre de mails, drapeaux et en-têtes utiles
Boîte : BANC_COMPTE (défaut camille@example.com) ; mot de passe lu dans /root/banc-agents/imap-pass (jamais affiché)."""
import email.utils
import imaplib
import os
import socket
import ssl
import sys
import time

USER = os.environ.get("BANC_COMPTE") or "camille@example.com"
PASS = open("/root/banc-agents/imap-pass", encoding="utf-8").read().strip()


class Boite(imaplib.IMAP4_SSL):
    """Connexion à 127.0.0.1:19993 avec vérification du certificat de imap.banc.test (autorité du banc)."""

    def _create_socket(self, timeout):
        sock = socket.create_connection(("127.0.0.1", 19993), timeout)
        return self.ssl_context.wrap_socket(sock, server_hostname="imap.banc.test")


def main():
    m = Boite("imap.banc.test", 19993, ssl_context=ssl.create_default_context())
    m.login(USER, PASS)
    cmd = sys.argv[1]
    if cmd == "dossiers":
        for f in ("INBOX.Clients et prospects", "INBOX.Newsletters"):
            print("création", f, m.create(f'"{f}"')[0], m.subscribe(f'"{f}"')[0])
    elif cmd == "depose":
        kind, n = sys.argv[2], sys.argv[3]
        if kind == "prospect":
            frm, subj = "Léa Prospect <prospect@example.com>", f"Demande de devis {n} pour un site vitrine"
            body, extra = "Bonjour,\nJe souhaiterais un devis pour la création d'un site vitrine.\nMerci,\nLéa", ""
        else:
            frm, subj = "La Lettre Outils <newsletter@example.com>", f"Newsletter {n} : les nouveautés du mois"
            body = "Voici notre newsletter mensuelle.\nPour vous désinscrire, répondez STOP."
            extra = "List-Unsubscribe: <mailto:desinscription@example.com>\r\nPrecedence: bulk\r\n"
        msg = (f"From: {frm}\r\nTo: Camille <{USER}>\r\nSubject: {subj}\r\n"
               f"Date: {email.utils.formatdate(localtime=True)}\r\n"
               f"Message-ID: <banc-{kind}-{n}-{int(time.time())}@example.com>\r\nMIME-Version: 1.0\r\n"
               f"Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: 8bit\r\n{extra}"
               f"\r\n{body}\r\n").encode("utf-8")
        print("dépôt", kind, n, m.append("INBOX", None, imaplib.Time2Internaldate(time.time()), msg)[0])
    elif cmd == "etat":
        for line in m.list()[1]:
            name = line.decode().rsplit(' "." ', 1)[-1].strip('"')
            typ, cnt = m.select(f'"{name}"', readonly=True)
            n = int(cnt[0]) if typ == "OK" else 0
            print(f"{name} : {n} mail(s)")
            if not n:
                continue
            typ, items = m.uid("fetch", "1:*", "(FLAGS BODY.PEEK[HEADER.FIELDS (SUBJECT X-MAIL-AGENT-REF IN-REPLY-TO)])")
            for it in items:
                if isinstance(it, tuple):
                    head = it[0].decode()
                    flags = head[head.find("FLAGS"):head.find(")", head.find("FLAGS")) + 1]
                    hdr = " | ".join(x for x in it[1].decode("utf-8", "replace").splitlines() if x.strip())
                    print(f"    {flags} {hdr}")
    m.logout()


if __name__ == "__main__":
    main()
