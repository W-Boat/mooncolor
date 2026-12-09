"""Share the book provided by Sigil's output plugin API."""

import hmac
import ipaddress
import secrets
import socket
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.parse import quote
from xml.etree import ElementTree
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile


DISCOVER_PORT = 18926
DISCOVER = b"MOONFLOW_SIGIL_DISCOVER/1"
REPLY = b"MOONFLOW_SIGIL/1:"
MAX_BOOK = 64 * 1024 * 1024


def is_lan(host):
    ip = ipaddress.IPv4Address(host)
    return any(ip in network for network in LAN_NETWORKS)


LAN_NETWORKS = tuple(map(ipaddress.IPv4Network, (
    "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "169.254.0.0/16",
)))


def create_snapshot(book, directory):
    content = directory / "book"
    content.mkdir()
    book.copy_book_contents_to(str(content))
    opf_path = Path(book.get_opfbookpath())
    if opf_path.is_absolute() or ".." in opf_path.parts:
        raise ValueError("无效的 EPUB 资源路径")
    files = [path for path in content.rglob("*") if path.is_file()]
    if sum(path.stat().st_size for path in files) > 256 * 1024 * 1024:
        raise ValueError("EPUB 解包后超过 256 MiB")
    if not (content / "META-INF/container.xml").is_file() or not (content / opf_path).is_file():
        raise ValueError("Sigil 未生成完整的 EPUB 结构")
    metadata = ElementTree.parse(content / opf_path)
    title = metadata.findtext(".//{http://purl.org/dc/elements/1.1/}title")
    filename = Path(book.get_epub_filepath() or "Sigil.epub").stem
    title = (title or "").strip() or filename
    snapshot = directory / "book.epub"
    with ZipFile(snapshot, "w", compression=ZIP_DEFLATED) as archive:
        archive.writestr("mimetype", "application/epub+zip", compress_type=ZIP_STORED)
        for path in sorted(files):
            name = path.relative_to(content).as_posix()
            if name != "mimetype":
                archive.write(path, name)
    if snapshot.stat().st_size > MAX_BOOK:
        raise ValueError("EPUB 快照超过 64 MiB")
    return snapshot, title[:100]


class Share:
    def __init__(self, snapshot, title, bind="0.0.0.0", discovery_port=DISCOVER_PORT):
        self.snapshot = snapshot
        self.title = title
        self.code = f"{secrets.randbelow(100000000):08d}"
        self.stopped = threading.Event()
        self.blocked_until = 0
        self.failures = 0
        self.last_failure = 0
        self.completed = 0
        self.discovery = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            self.discovery.bind((bind, discovery_port))
            self.discovery.settimeout(0.3)
            self.server = HTTPServer((bind, 0), self.handler())
        except Exception:
            self.discovery.close()
            raise
        self.port = self.server.server_port

    def handler(self):
        share = self

        class Handler(BaseHTTPRequestHandler):
            def setup(self):
                self.request.settimeout(4)
                super().setup()

            def log_message(self, *_args):
                pass

            def do_GET(self):
                if self.path != "/epub" or not is_lan(self.client_address[0]):
                    self.send_error(404)
                    return
                if not share.valid_code(self.headers.get("X-Moonflow-Code", "")):
                    self.send_error(403)
                    return
                self.send_response(200)
                self.send_header("Content-Type", "application/epub+zip")
                self.send_header("Content-Length", str(share.snapshot.stat().st_size))
                self.send_header("X-Moonflow-Title", quote(share.title, safe=""))
                self.send_header("Cache-Control", "no-store")
                self.end_headers()
                try:
                    with share.snapshot.open("rb") as stream:
                        while not share.stopped.is_set():
                            chunk = stream.read(64 * 1024)
                            if not chunk:
                                share.completed += 1
                                break
                            self.wfile.write(chunk)
                except (OSError, TimeoutError):
                    pass

        return Handler

    def valid_code(self, code):
        now = time.monotonic()
        if now < self.blocked_until:
            return False
        supplied = code.encode("utf-8")
        if hmac.compare_digest(supplied, self.code.encode("ascii")):
            self.failures = 0
            return True
        if now - self.last_failure > 60:
            self.failures = 0
        self.last_failure = now
        self.failures += 1
        if self.failures >= 5:
            self.blocked_until = now + 30
            self.failures = 0
        return False

    def discover(self):
        response = REPLY + str(self.port).encode("ascii")
        while not self.stopped.is_set():
            try:
                message, client = self.discovery.recvfrom(128)
                if message == DISCOVER and is_lan(client[0]):
                    self.discovery.sendto(response, client)
            except socket.timeout:
                continue
            except OSError:
                break

    def __enter__(self):
        self.listener = threading.Thread(target=self.discover, daemon=True)
        self.http = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.listener.start()
        self.http.start()
        return self

    def __exit__(self, *_args):
        self.stopped.set()
        self.discovery.close()
        self.server.shutdown()
        self.server.server_close()
        self.listener.join()
        self.http.join()


def local_addresses():
    addresses = set()
    try:
        addresses.update(socket.gethostbyname_ex(socket.gethostname())[2])
    except OSError:
        pass
    # UDP connect chooses the routing interface without sending a packet.
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        try:
            probe.connect(("192.168.255.255", 9))
            addresses.add(probe.getsockname()[0])
        except OSError:
            pass
    return sorted(host for host in addresses if is_lan(host))


def run(book):
    from PySide6.QtCore import QTimer
    from PySide6.QtWidgets import QApplication, QDialog, QLabel, QPushButton, QVBoxLayout

    app = QApplication.instance() or QApplication([])
    with TemporaryDirectory(prefix="sigil-moonflow-") as temp:
        snapshot, title = create_snapshot(book, Path(temp))
        with Share(snapshot, title) as share:
            dialog = QDialog()
            dialog.setWindowTitle("Moonflow · 分享 EPUB")
            layout = QVBoxLayout(dialog)
            label = QLabel(f"在 Moonflow 选择「连接 Sigil」\n\n配对码  {share.code}")
            layout.addWidget(label)
            addresses = ", ".join(f"{ip}:{share.port}" for ip in local_addresses())
            layout.addWidget(QLabel(addresses or f"手动连接端口  {share.port}"))
            result = QLabel("等待阅读器连接")
            layout.addWidget(result)
            stop = QPushButton("停止分享")
            stop.clicked.connect(dialog.accept)
            layout.addWidget(stop)
            status = QTimer(dialog)
            status.timeout.connect(lambda: result.setText("快照已发送") if share.completed else None)
            status.start(1000)
            QTimer.singleShot(10 * 60 * 1000, dialog.accept)
            dialog.exec()
    return 0
