#!/usr/bin/env python3
"""Stand-in mail servers for LiveCLITests: implicit-TLS SMTP and IMAP on
127.0.0.1, speaking just enough of each protocol for the real CLI's
smtplib/imaplib clients. Records every login and message as JSON lines
in --log; serves the seeded messages in --messages (a JSON list of raw
RFC 822 strings) from INBOX. Never sends anything anywhere.

Used only by tests: the CLI is a subprocess, so in-process mocking of
smtplib/imaplib (as tests/support.py does for the Python suite) is not
available here. The cert must be trusted via FDB_MAIL_CA_FILE.
"""

import argparse
import base64
import json
import ssl
import socket
import threading
import time


def log(log_path, record):
    with open(log_path, "a", encoding="utf-8") as handle:
        handle.write(json.dumps(record) + "\n")


class SMTPServer:
    def __init__(self, port, cert, key, log_path, password, refuse):
        self.port = port
        self.context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        self.context.load_cert_chain(cert, key)
        self.log_path = log_path
        self.password = password
        self.refuse = set(refuse)

    def serve(self):
        listener = socket.socket()
        listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        listener.bind(("127.0.0.1", self.port))
        listener.listen(5)
        while True:
            conn, _ = listener.accept()
            threading.Thread(target=self.handle, args=(conn,), daemon=True).start()

    def handle(self, raw):
        try:
            conn = self.context.wrap_socket(raw, server_side=True)
        except OSError:
            return
        buffer = b""
        def read_line():
            nonlocal buffer
            while b"\n" not in buffer:
                chunk = conn.recv(4096)
                if not chunk:
                    return None
                buffer += chunk
            line, buffer = buffer.split(b"\n", 1)
            return line.rstrip(b"\r").decode("utf-8", "replace")
        try:
            conn.sendall(b"220 mock.local ESMTP ready\r\n")
            while True:
                line = read_line()
                if line is None:
                    return
                verb = line.split(" ", 1)[0].upper()
                if verb == "EHLO":
                    conn.sendall(b"250-mock.local\r\n250 AUTH LOGIN PLAIN\r\n")
                elif verb == "HELO":
                    conn.sendall(b"250 mock.local\r\n")
                elif verb == "AUTH":
                    if not self.auth(conn, read_line, line):
                        return
                elif verb == "MAIL":
                    conn.sendall(b"250 OK\r\n")
                elif verb == "RCPT":
                    addr = line[line.find("<") + 1: line.find(">")]
                    if addr in self.refuse:
                        conn.sendall(b"550 5.1.1 User unknown\r\n")
                    else:
                        conn.sendall(b"250 OK\r\n")
                elif verb == "DATA":
                    conn.sendall(b"354 End data with <CR><LF>.<CR><LF>\r\n")
                    data_lines = []
                    while True:
                        part = read_line()
                        if part is None:
                            return
                        if part == ".":
                            break
                        data_lines.append(part)
                    log(self.log_path, {"kind": "smtp_message", "raw": "\n".join(data_lines)})
                    conn.sendall(b"250 OK queued\r\n")
                elif verb == "RSET":
                    conn.sendall(b"250 OK\r\n")
                elif verb == "NOOP":
                    conn.sendall(b"250 OK\r\n")
                elif verb == "QUIT":
                    conn.sendall(b"221 Bye\r\n")
                    return
                else:
                    conn.sendall(b"502 Not implemented\r\n")
        except OSError:
            return
        finally:
            try:
                conn.close()
            except OSError:
                pass

    def auth(self, conn, read_line, line):
        parts = line.split()
        if len(parts) >= 3 and parts[1].upper() == "PLAIN":
            try:
                decoded = base64.b64decode(parts[2]).decode("utf-8", "replace")
            except Exception:
                decoded = ""
            user, _, password = decoded.partition("\x00")
            if password == self.password:
                log(self.log_path, {"kind": "smtp_login", "user": user})
                conn.sendall(b"235 Authentication successful\r\n")
                return True
            conn.sendall(b"535 Authentication failed\r\n")
            return True
        conn.sendall(b"334 VXNlcm5hbWU6\r\n")
        user_line = read_line()
        if user_line is None:
            return False
        conn.sendall(b"334 UGFzc3dvcmQ6\r\n")
        pass_line = read_line()
        if pass_line is None:
            return False
        try:
            user = base64.b64decode(user_line).decode("utf-8", "replace")
            password = base64.b64decode(pass_line).decode("utf-8", "replace")
        except Exception:
            user, password = "", ""
        log(self.log_path, {"kind": "smtp_login", "user": user, "ok": password == self.password})
        if password == self.password:
            conn.sendall(b"235 Authentication successful\r\n")
        else:
            conn.sendall(b"535 Authentication failed\r\n")
        return True


class IMAPServer:
    def __init__(self, port, cert, key, log_path, password, messages):
        self.port = port
        self.context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        self.context.load_cert_chain(cert, key)
        self.log_path = log_path
        self.password = password
        self.messages = messages

    def serve(self):
        listener = socket.socket()
        listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        listener.bind(("127.0.0.1", self.port))
        listener.listen(5)
        while True:
            conn, _ = listener.accept()
            threading.Thread(target=self.handle, args=(conn,), daemon=True).start()

    def handle(self, raw):
        try:
            conn = self.context.wrap_socket(raw, server_side=True)
        except OSError:
            return
        buffer = b""
        def read_line():
            nonlocal buffer
            while b"\n" not in buffer:
                chunk = conn.recv(4096)
                if not chunk:
                    return None
                buffer += chunk
            line, buffer = buffer.split(b"\n", 1)
            return line.rstrip(b"\r").decode("utf-8", "replace")
        try:
            conn.sendall(b"* OK mock.local IMAP4rev1 ready\r\n")
            while True:
                line = read_line()
                if line is None:
                    return
                tag, _, rest = line.partition(" ")
                verb = rest.split(" ", 1)[0].upper() if rest else ""
                if verb == "LOGIN":
                    fields = rest.split(None, 2)
                    password = fields[2].strip('"') if len(fields) > 2 else ""
                    log(self.log_path, {"kind": "imap_login", "ok": password == self.password})
                    if password == self.password:
                        conn.sendall(f"{tag} OK LOGIN completed\r\n".encode())
                    else:
                        conn.sendall(f"{tag} NO LOGIN failed\r\n".encode())
                elif verb == "LIST":
                    conn.sendall(b'* LIST (\\HasNoChildren) "/" INBOX\r\n')
                    conn.sendall(f"{tag} OK LIST completed\r\n".encode())
                elif verb in ("SELECT", "EXAMINE"):
                    count = len(self.messages)
                    conn.sendall(f"* FLAGS (\\Answered \\Flagged \\Deleted \\Draft \\Seen)\r\n".encode())
                    conn.sendall(f"* {count} EXISTS\r\n* {count} RECENT\r\n".encode())
                    conn.sendall(f"{tag} OK [READ-ONLY] {verb} completed\r\n".encode())
                elif verb == "SEARCH":
                    ids = " ".join(str(i + 1) for i in range(len(self.messages)))
                    conn.sendall(f"* SEARCH {ids}\r\n".encode())
                    conn.sendall(f"{tag} OK SEARCH completed\r\n".encode())
                elif verb == "FETCH":
                    self.fetch(conn, tag, rest)
                elif verb == "LOGOUT":
                    conn.sendall(b"* BYE Logging out\r\n")
                    conn.sendall(f"{tag} OK LOGOUT completed\r\n".encode())
                    return
                elif verb == "CAPABILITY":
                    conn.sendall(b"* CAPABILITY IMAP4rev1\r\n")
                    conn.sendall(f"{tag} OK CAPABILITY completed\r\n".encode())
                else:
                    conn.sendall(f"{tag} BAD Unknown command\r\n".encode())
        except OSError:
            return
        finally:
            try:
                conn.close()
            except OSError:
                pass

    def fetch(self, conn, tag, rest):
        # Rest looks like: FETCH 1 (INTERNALDATE BODY.PEEK[HEADER.FIELDS (...)] or FETCH 1 (BODY.PEEK[])
        log(self.log_path, {"kind": "imap_fetch", "rest": rest})
        seq = rest.split(" ", 2)[1] if " " in rest else "1"
        try:
            index = int(seq.split(",")[0]) - 1
        except ValueError:
            index = 0
        raw = self.messages[index] if 0 <= index < len(self.messages) else ""
        if "HEADER.FIELDS" in rest:
            head = "".join(line + "\r\n" for line in raw.splitlines() if ":" in line.split(" ", 1)[0] and line.split(":", 1)[0].strip().lower() in ("from", "subject", "message-id", "in-reply-to", "references", "date"))
            stamp = time.strftime("%d-%b-%Y %H:%M:%S +0000", time.gmtime())
            body = head.encode()
            # The literal marker must end the line; the closing paren
            # comes after the literal, as real servers send it.
            conn.sendall(f"* {seq} FETCH (INTERNALDATE \"{stamp}\" BODY[HEADER.FIELDS (FROM SUBJECT MESSAGE-ID IN-REPLY-TO REFERENCES)] {{{len(body)}}}\r\n".encode())
            conn.sendall(body + b")\r\n")
        else:
            body = raw.replace("\n", "\r\n").replace("\r\r\n", "\r\n").encode()
            conn.sendall(f"* {seq} FETCH (BODY[] {{{len(body)}}}\r\n".encode())
            conn.sendall(body + b")\r\n")
        conn.sendall(f"{tag} OK FETCH completed\r\n".encode())


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--smtp-port", type=int, required=True)
    parser.add_argument("--imap-port", type=int, required=True)
    parser.add_argument("--cert", required=True)
    parser.add_argument("--key", required=True)
    parser.add_argument("--log", required=True)
    parser.add_argument("--messages", default="")
    parser.add_argument("--smtp-password", default="smtp-test-pass")
    parser.add_argument("--imap-password", default="imap-test-pass")
    parser.add_argument("--refuse", default="")
    parser.add_argument("--ready", required=True)
    args = parser.parse_args()
    messages = []
    if args.messages:
        with open(args.messages, encoding="utf-8") as handle:
            messages = json.load(handle)
    smtp = SMTPServer(args.smtpPort if hasattr(args, "smtpPort") else args.smtp_port, args.cert, args.key,
                      args.log, args.smtp_password, args.refuse.split(",") if args.refuse else [])
    imap = IMAPServer(args.imap_port, args.cert, args.key, args.log, args.imap_password, messages)
    threading.Thread(target=smtp.serve, daemon=True).start()
    threading.Thread(target=imap.serve, daemon=True).start()
    with open(args.ready, "w", encoding="utf-8") as handle:
        handle.write("ready")
    while True:
        time.sleep(3600)


if __name__ == "__main__":
    main()
