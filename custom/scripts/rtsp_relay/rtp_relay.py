#!/usr/bin/env python3
"""Multi-link heartbeat / RTP relay for QGroundControl. GUI only; standard library."""

import json
import math
import uuid
from dataclasses import dataclass, asdict
import logging
from logging.handlers import RotatingFileHandler
import os
from pathlib import Path
import queue
import threading
import socket
import sys
import time

NAME = "HB-RELAY"
# Protocol: keep in step with gst_launcher/rtsp_republish.py (HB_MAGIC, ACK_MAGIC).
HB_MAGIC = b"\x00HB1"   # + uint64 big-endian client time in ms
ACK_MAGIC = b"\x00HA1"  # + ASCII " codec=<h264|h265> you=<ip>:<port>"
DEFAULT_SERVER_PORT = 5004
DEFAULT_OUT = "127.0.0.1:5600"
# A pause in RTP longer than this is logged when RTP comes again.
GAP_LOG_S = 1.0
# Warn when the device does not answer, or answers without video, for this long.
NO_ACK_WARN_S = 5.0
NO_RTP_WARN_S = 3.0
# A forward jump of the RTP sequence number up to this size counts as lost packets; a larger one as a restart.
MAX_SEQ_GAP = 3000
MAX_DATAGRAM = 65535
QGC_SOURCE = {"h264": "UDP h.264 Video Stream", "h265": "UDP h.265 Video Stream"}

LOG_CONTEXT = threading.local()
LOGGER = logging.getLogger(NAME)
LOGGER.propagate = False
LOGGER.setLevel(logging.INFO)
LOGGER.addHandler(logging.NullHandler())


def log(message: str) -> None:
    message = f"[{getattr(LOG_CONTEXT, 'name', 'app')}] {message}"
    if sys.stdout is not None:  # pythonw.exe has no console
        print(f"{time.strftime('%H:%M:%S')} [{NAME}]: {message}", flush=True)
    LOGGER.info(message)


def debug(message: str) -> None:
    if getattr(LOG_CONTEXT, "verbose", False):
        log(f"debug: {message}")


def fmt(addr) -> str:
    return f"{addr[0]}:{addr[1]}" if addr else "-"


def host_port(text: str, default_port: int = None):
    host, sep, port = text.rpartition(":")
    if not sep:
        if default_port is None:
            raise ValueError(f"expected HOST:PORT, got {text!r}")
        return text, default_port
    try:
        return host, int(port)
    except ValueError:
        raise ValueError(f"bad port in {text!r}") from None


def is_rtp(data: bytes) -> bool:
    return len(data) >= 12 and data[0] & 0xC0 == 0x80  # RTP version 2


def rtp_header(data: bytes):
    """(payload type, sequence number, ssrc) of an RTP packet."""
    return data[1] & 0x7F, int.from_bytes(data[2:4], "big"), int.from_bytes(data[8:12], "big")


def heartbeat() -> bytes:
    return HB_MAGIC + int(time.time() * 1000).to_bytes(8, "big")


def parse_ack(data: bytes) -> dict:
    text = data[len(ACK_MAGIC):].decode("ascii", "replace")
    return dict(field.split("=", 1) for field in text.split() if "=" in field)


class Counters:
    """Counts for one status period."""

    def __init__(self):
        self.heartbeats = self.heartbeat_errors = self.acks = 0
        self.rtp = self.rtp_bytes = self.lost = 0
        self.foreign = self.non_rtp = self.out_errors = 0
        self.foreign_from = None
        self.out_error = None


class Relay:
    def __init__(self, server, out, interval: float, bind_port: int = 0, stats_period: float = 5.0, forward=None):
        self.server_name = server  # (host, port) as given; resolved again if it fails
        self.server = None         # (ip, port)
        self.out = out
        self.interval = interval
        self.stats_period = stats_period
        self.forward = forward
        # Receives RTP and acks, sends heartbeats. Bound to all interfaces so heartbeats follow the route.
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            self.sock.bind(("0.0.0.0", bind_port))
            # Keep Windows ICMP errors on a separate socket from the heartbeat receiver.
            self.out_sock = None if forward is not None else socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        except BaseException:
            self.sock.close()
            raise
        self.codec = None
        self.public = None      # our address as the device sees it
        self.started = time.monotonic()
        self.last_ack = None    # monotonic times
        self.answering_since = None  # first acknowledgement after start or after a "no answer" warning
        # The address the device actually sends from. It differs from self.server when the device has several
        # addresses: it answers from the one its routing picks, not from the one our heartbeats go to.
        self.device_ip = None
        self.last_rtp = None
        self.packets = 0        # RTP packets relayed in total
        self.lost_total = 0
        self.payload_type = self.ssrc = self.seq = None
        self.warned_no_ack = self.warned_no_rtp = False
        self.out_error_logged = False
        self.period = Counters()
        self.next_heartbeat = 0.0
        self.next_stats = self.started + stats_period if stats_period > 0 else None

    # --- device ---

    def resolve(self) -> bool:
        try:
            self.server = (socket.gethostbyname(self.server_name[0]), self.server_name[1])
            if self.server[0] != self.server_name[0]:
                log(f"{self.server_name[0]} resolved to {self.server[0]}")
            return True
        except OSError as e:
            log(f"WARNING: cannot resolve {self.server_name[0]}: {e}")
            return False

    def send_heartbeat(self, stop_event=None) -> None:
        if self.server is None and not self.resolve():
            return
        if stop_event is not None and stop_event.is_set():
            return
        try:
            self.sock.sendto(heartbeat(), self.server)
            self.period.heartbeats += 1
            debug(f"heartbeat to {fmt(self.server)}")
        except OSError as e:  # e.g. no route while an interface goes down; the next one may pass
            self.period.heartbeat_errors += 1
            log(f"WARNING: heartbeat to {fmt(self.server)} failed: {e}")

    def on_ack(self, data: bytes) -> None:
        self.period.acks += 1
        self.last_ack = time.monotonic()
        fields = parse_ack(data)
        codec, public = fields.get("codec"), fields.get("you")
        debug(f"acknowledgement: {data[len(ACK_MAGIC):].decode('ascii', 'replace').strip()}")
        if self.warned_no_ack:
            log("the device answers again")
            self.warned_no_ack = False
            self.answering_since = None
        if self.answering_since is None:
            self.answering_since = self.last_ack
        if self.codec is None:
            log(f"connected to {fmt(self.server)}: codec={codec}, the device sees us as {public}")
            log(f"in QGroundControl use video source \"{QGC_SOURCE.get(codec, codec)}\" on port {self.out[1]}")
        elif public != self.public:
            log(f"the device now sees us as {public} (was {self.public}): our network or NAT mapping changed")
        if self.codec is not None and codec != self.codec:
            log(f"WARNING: codec changed to {codec} (was {self.codec}); "
                f"in QGroundControl use \"{QGC_SOURCE.get(codec, codec)}\"")
        self.codec, self.public = codec, public

    # --- video ---

    def track_rtp(self, data: bytes) -> None:
        payload_type, seq, ssrc = rtp_header(data)
        if self.ssrc is None:
            log(f"RTP stream: ssrc={ssrc:#010x} payload-type={payload_type} first packet {len(data)} bytes")
        elif ssrc != self.ssrc:
            log(f"RTP stream restarted: ssrc={ssrc:#010x} (was {self.ssrc:#010x}), e.g. the device pipeline restarted")
        elif payload_type != self.payload_type:
            log(f"WARNING: RTP payload type changed to {payload_type} (was {self.payload_type})")
        late = False  # a reordered or duplicate packet: older than the newest one seen
        if ssrc == self.ssrc and self.seq is not None:
            gap = (seq - self.seq - 1) & 0xFFFF
            late = (self.seq - seq) & 0xFFFF <= MAX_SEQ_GAP
            if 0 < gap <= MAX_SEQ_GAP:
                self.period.lost += gap
                self.lost_total += gap
                debug(f"lost {gap} RTP packet(s) before seq={seq}")
            elif gap > MAX_SEQ_GAP and not late:
                log(f"RTP sequence jumped from {self.seq} to {seq}")
        if not late:
            self.seq = seq
        self.payload_type, self.ssrc = payload_type, ssrc

    def on_rtp(self, data: bytes) -> None:
        now = time.monotonic()
        if self.last_rtp is None:
            log(f"receiving video; configured output {fmt(self.out)}")
        elif now - self.last_rtp > GAP_LOG_S:
            log(f"video resumed after a {now - self.last_rtp:.1f}s gap")
        if self.warned_no_rtp:
            self.warned_no_rtp = False
        self.last_rtp = now
        self.track_rtp(data)
        self.packets += 1
        self.period.rtp += 1
        self.period.rtp_bytes += len(data)
        try:
            if self.forward is not None:
                if not self.forward(data):
                    self.out_error_logged = False
                    return
            else:
                self.out_sock.sendto(data, self.out)
            if self.out_error_logged:
                log(f"relaying to {fmt(self.out)} works again")
                self.out_error_logged = False
        except OSError as e:  # local port closed (Windows reports it on later sends); drop the packet
            self.period.out_errors += 1
            self.period.out_error = e
            if not self.out_error_logged:
                log(f"WARNING: cannot send to {fmt(self.out)}: {e}. Is the video player listening on it?")
                self.out_error_logged = True

    def handle(self, data: bytes, addr) -> None:
        if data.startswith(ACK_MAGIC):
            # An acknowledgement identifies the device by its content, so accept it from any address,
            # and accept video from the address it came from.
            if addr[0] != (self.device_ip or self.server[0]):
                if addr[0] != self.server[0]:
                    log(f"WARNING: the device answers from {addr[0]}, not from {self.server[0]} that heartbeats go "
                        f"to: it has several addresses. Video from {addr[0]} is accepted. Through a NAT this fails "
                        f"(the NAT lets in only packets from {self.server[0]}): then use {addr[0]} as the address")
                else:
                    log(f"the device answers from {addr[0]} again")
                self.device_ip = addr[0]
            self.on_ack(data)
            return
        if addr[0] not in (self.server[0], self.device_ip):
            self.period.foreign += 1
            self.period.foreign_from = addr
            debug(f"ignored {len(data)} bytes from {fmt(addr)}: not the device {self.device_ip or self.server[0]}")
            return
        if is_rtp(data):
            self.on_rtp(data)
        else:
            self.period.non_rtp += 1
            debug(f"ignored {len(data)} bytes from {fmt(addr)}: neither RTP nor an acknowledgement")

    # --- status ---

    def check_health(self, now: float) -> None:
        since_ack = now - (self.last_ack if self.last_ack is not None else self.started)
        if since_ack > NO_ACK_WARN_S and not self.warned_no_ack:
            log(f"WARNING: no answer from the device {fmt(self.server or self.server_name)} for {since_ack:.0f}s. "
                "Check the address and port, the network or VPN, and that f4-rtsp.service runs on the device")
            self.warned_no_ack = True
        # Only while acks are current: when the device stops answering, the "no answer" warning is the one to give.
        answering = self.last_ack is not None and now - self.last_ack <= 2 * self.interval + 0.5
        if self.answering_since is not None and answering and not self.warned_no_ack:
            since_rtp = now - max(self.last_rtp or 0.0, self.answering_since)
            if since_rtp > NO_RTP_WARN_S and not self.warned_no_rtp:
                log(f"WARNING: the device answers but sends no video for {since_rtp:.0f}s. Check that a launcher "
                    "streams to the republisher on the device (VID_OUT_TYPE=4) and the f4-rtsp log. The device "
                    "sends video only from the next keyframe: a long GOP (VID_OUT_UPD_GOP) delays the start")
                self.warned_no_rtp = True

    def log_status(self, now: float) -> None:
        c, seconds = self.period, self.stats_period
        line = (f"status: rtp={c.rtp} ({c.rtp / seconds:.0f} pkt/s, {c.rtp_bytes * 8 / seconds / 1000:.0f} kbit/s) "
                f"lost={c.lost} acks={c.acks} heartbeats={c.heartbeats}")
        if c.heartbeat_errors:
            line += f" heartbeat-errors={c.heartbeat_errors}"
        if c.foreign:
            line += f" ignored-other-senders={c.foreign} (latest {fmt(c.foreign_from)})"
        if c.non_rtp:
            line += f" ignored-non-rtp={c.non_rtp}"
        if c.out_errors:
            line += f" send-errors={c.out_errors} ({c.out_error})"
        log(line + f"; total received={self.packets} lost={self.lost_total}")
        self.period = Counters()

    # --- loop ---

    def step(self, stop_event=None) -> None:
        """Send a heartbeat and a status line when due, then wait for one packet until the next of them."""
        if stop_event is not None and stop_event.is_set():
            return
        now = time.monotonic()
        if now >= self.next_heartbeat:
            self.send_heartbeat(stop_event)
            self.next_heartbeat = now + self.interval
        self.check_health(now)
        if self.next_stats is not None and now >= self.next_stats:
            self.log_status(now)
            self.next_stats = now + self.stats_period
        deadline = min(self.next_heartbeat, self.next_stats or self.next_heartbeat)
        timeout = max(0.01, deadline - time.monotonic())
        if stop_event is not None:
            timeout = min(timeout, 0.1)
            if stop_event.is_set():
                return
        self.sock.settimeout(timeout)
        try:
            data, addr = self.sock.recvfrom(MAX_DATAGRAM)
        except socket.timeout:
            return
        except ConnectionResetError:
            # Windows: an ICMP "port unreachable" for an earlier heartbeat (device service not running).
            debug("the device port is closed (connection reset)")
            return
        except OSError as e:
            log(f"WARNING: receive failed: {e}")
            time.sleep(0.1)
            return
        if self.server is not None and (stop_event is None or not stop_event.is_set()):
            self.handle(data, addr)

    def close(self) -> None:
        self.sock.close()
        if self.out_sock is not None:
            self.out_sock.close()

# --- Configuration and exclusive output ---

APP_DIR = Path(os.environ.get("LOCALAPPDATA", str(Path.home()))) / "QGCVideoRelay"
CONFIG_PATH = APP_DIR / "config.json"


def parse_address(text, default_port=DEFAULT_SERVER_PORT):
    host, port = host_port(text.strip(), default_port)
    if not host or any(c.isspace() or c in ":/\\" for c in host):
        raise ValueError("Enter an IPv4 address or hostname (optionally HOST:PORT).")
    if not 1 <= port <= 65535:
        raise ValueError("Port must be between 1 and 65535.")
    return host, port


@dataclass(frozen=True)
class LinkConfig:
    id: str
    name: str
    address: str
    interval: float = 1.0
    bind_port: int = 0
    stats_period: float = 5.0
    verbose: bool = False

    def validate(self):
        if not isinstance(self.id, str) or not self.id or not isinstance(self.name, str) or not self.name.strip():
            raise ValueError("Link ID and name must not be empty.")
        parse_address(self.address)
        if not math.isfinite(self.interval) or self.interval <= 0:
            raise ValueError("Heartbeat interval must be positive and finite.")
        if type(self.bind_port) is not int or not 0 <= self.bind_port <= 65535:
            raise ValueError("Local receive port must be 0–65535 (0 = automatic).")
        if not math.isfinite(self.stats_period) or self.stats_period < 0:
            raise ValueError("Statistics period must be non-negative and finite.")
        if type(self.verbose) is not bool:
            raise ValueError("Verbose must be a boolean.")
        return self


def validate_links(links):
    ids, addresses, ports = set(), set(), set()
    for link in links:
        link.validate()
        host, port = parse_address(link.address)
        address = (host.lower(), port)
        if link.id in ids or address in addresses:
            raise ValueError("Link IDs and remote endpoints must be unique.")
        if link.bind_port and link.bind_port in ports:
            raise ValueError("Fixed local receive ports must be unique across links.")
        ids.add(link.id)
        addresses.add(address)
        ports.add(link.bind_port)


def load_config(path=CONFIG_PATH):
    if not path.exists():
        return DEFAULT_OUT, []
    data = json.loads(path.read_text(encoding="utf-8"))
    if data["version"] != 1:
        raise ValueError("Unsupported configuration version.")
    output = data["output"]
    parse_address(output, None)
    links = [LinkConfig(**item) for item in data["links"]]
    validate_links(links)
    return output, links


def save_config(output, links, path=CONFIG_PATH):
    parse_address(output, None)
    validate_links(links)
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_suffix(".tmp")
    temp.write_text(json.dumps({"version": 1, "output": output,
                                "links": [asdict(link) for link in links]}, indent=2) + "\n", encoding="utf-8")
    temp.replace(path)


class ExclusiveOutput:
    """One socket and one selected link. Selection and sending share a lock."""
    def __init__(self):
        self._lock = threading.Lock()
        self._active = None
        self._destination = None
        self._socket = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self._socket.setblocking(False)

    def select(self, link_id, destination=None):
        with self._lock:
            self._active = link_id
            self._destination = destination

    def deselect(self, link_id):
        with self._lock:
            if self._active == link_id:
                self._active = None
                self._destination = None

    def send(self, link_id, data):
        with self._lock:
            if link_id != self._active or self._destination is None:
                return False
            self._socket.sendto(data, self._destination)
            return True

    def close(self):
        with self._lock:
            self._active = None
            self._destination = None
            self._socket.close()


def relay_status(relay):
    now = time.monotonic()
    if relay.out_error_logged:
        return "Output error"
    if relay.last_rtp is not None and now - relay.last_rtp <= NO_RTP_WARN_S:
        return f"Video ({relay.codec.upper() if relay.codec else 'RTP'})"
    if relay.warned_no_ack:
        return "No reply"
    if relay.last_ack is not None and now - relay.last_ack <= 2 * relay.interval + 0.5:
        return "Connected / no video"
    return "Waiting for device"


def run_session(config, output, gate, stop, events):
    LOG_CONTEXT.name = config.name
    LOG_CONTEXT.verbose = config.verbose
    relay = None
    try:
        server = parse_address(config.address)
        relay = Relay(server, output, config.interval, config.bind_port,
                      config.stats_period, forward=lambda data: gate.send(config.id, data))
        log(f"Started {fmt(server)} on local port {relay.sock.getsockname()[1]}")
        previous = None
        next_status = 0.0
        while not stop.is_set():
            relay.step(stop)
            now = time.monotonic()
            if now >= next_status:
                status = relay_status(relay)
                if status != previous:
                    events.put((config.id, "status", status))
                    previous = status
                next_status = now + 0.2
    except Exception as exc:
        LOGGER.exception("Link %s stopped unexpectedly", config.name)
        events.put((config.id, "error", str(exc)))
    finally:
        gate.deselect(config.id)
        if relay is not None:
            relay.close()
            log(f"Stopped; received {relay.packets} packets, lost {relay.lost_total}")
        events.put((config.id, "done", None))


# --- GUI ---

def gui_main():
    import tkinter as tk
    from tkinter import ttk, messagebox

    root = tk.Tk()
    root.title("QGC Video Relay")
    root.minsize(630, 290)
    try:
        APP_DIR.mkdir(parents=True, exist_ok=True)
        handler = RotatingFileHandler(APP_DIR / "relay.log", maxBytes=1_000_000,
                                      backupCount=2, encoding="utf-8")
        handler.setFormatter(logging.Formatter("%(asctime)s [%(name)s]: %(message)s"))
        LOGGER.addHandler(handler)
    except OSError:
        pass
    try:
        output, links = load_config()
    except (OSError, ValueError, TypeError, KeyError, AttributeError) as exc:
        messagebox.showerror("Configuration error", f"Cannot load {CONFIG_PATH}:\n{exc}\n\nThe file has not been changed.", parent=root)
        root.destroy()
        return 1
    gate = ExclusiveOutput()
    events = queue.Queue()
    running = {}  # ID -> (worker, stop event)
    statuses = {}
    errors = {}
    active = None
    frame = ttk.Frame(root, padding=12)
    frame.pack(fill="both", expand=True)
    summary = tk.StringVar()
    ttk.Label(frame, textvariable=summary).pack(anchor="w", pady=(0, 8))
    table_frame = ttk.Frame(frame)
    table_frame.pack(fill="both", expand=True)
    tree = ttk.Treeview(table_frame, columns=("name", "address", "status", "output"), show="headings", selectmode="browse", height=5)
    for key, title, width in [("name", "Link", 115), ("address", "Device address", 155), ("status", "Connection", 160), ("output", "QGC output", 90)]:
        tree.heading(key, text=title)
        tree.column(key, width=width, minwidth=70, anchor="w")
    tree.pack(side="left", fill="both", expand=True)
    scrollbar = ttk.Scrollbar(table_frame, orient="vertical", command=tree.yview)
    scrollbar.pack(side="right", fill="y")
    tree.configure(yscrollcommand=scrollbar.set)
    controls = ttk.Frame(frame)
    controls.pack(fill="x", pady=(8, 0))
    config_controls = ttk.Frame(frame)
    config_controls.pack(fill="x", pady=(6, 0))

    def get_link(link_id):
        return next((link for link in links if link.id == link_id), None)

    def selected():
        items = tree.selection()
        return get_link(items[0]) if items else None

    def refresh():
        wanted = {link.id for link in links}
        for item in tree.get_children():
            if item not in wanted:
                tree.delete(item)
        for link in links:
            status = statuses.get(link.id, "Stopped")
            dest = "ACTIVE" if link.id == active else ("Standby" if link.id in running and not running[link.id][1].is_set() else "—")
            values = (link.name, link.address, status, dest)
            if tree.exists(link.id):
                tree.item(link.id, values=values)
            else:
                tree.insert("", "end", iid=link.id, values=values)
        active_link = get_link(active)
        summary.set(f"Output: {output}   |   Active: {active_link.name if active_link else 'None'}")
        link = selected()
        alive = bool(link and link.id in running)
        stopping = alive and running[link.id][1].is_set()
        for button, enabled in [(start_button, link and not alive), (stop_button, alive and not stopping),
                                (use_button, alive and not stopping and link.id != active),
                                (clear_button, active is not None), (edit_button, link and not alive),
                                (remove_button, link and not alive),
                                (start_all_button, any(l.id not in running for l in links)),
                                (stop_all_button, any(not s.is_set() for _, s in running.values())),
                                (settings_button, not running)]:
            button.configure(state="normal" if enabled else "disabled")

    def persist(new_output, new_links):
        nonlocal output, links
        try:
            save_config(new_output, new_links)
        except (OSError, ValueError, TypeError) as exc:
            messagebox.showerror("Cannot save settings", str(exc), parent=root)
            return False
        output, links = new_output, new_links
        refresh()
        return True

    def link_dialog(old=None):
        dialog = tk.Toplevel(root)
        dialog.title("Edit link" if old else "Add link")
        dialog.transient(root)
        dialog.resizable(False, False)
        body = ttk.Frame(dialog, padding=14)
        body.pack(fill="both", expand=True)
        values = [old.name if old else f"Link {len(links)+1}", old.address if old else "",
                  str(old.interval if old else 1.0), str(old.bind_port if old else 0), str(old.stats_period if old else 5.0)]
        fields = [tk.StringVar(value=v) for v in values]
        entries = []
        for i, label in enumerate(["Link name", "Device (HOST[:PORT])", "Heartbeat interval (s)", "Local receive port (0 = auto)", "Statistics period (s, 0 = off)"]):
            ttk.Label(body, text=label).grid(row=i, column=0, sticky="w", padx=(0, 10), pady=4)
            entry = ttk.Entry(body, textvariable=fields[i], width=26)
            entry.grid(row=i, column=1, sticky="ew", pady=4)
            entries.append(entry)
        verbose = tk.BooleanVar(value=old.verbose if old else False)
        ttk.Checkbutton(body, text="Verbose diagnostics", variable=verbose).grid(row=5, column=0, columnspan=2, sticky="w", pady=6)
        def save():
            try:
                name, address, interval, port, stats = [f.get().strip() for f in fields]
                config = LinkConfig(old.id if old else uuid.uuid4().hex, name, address, float(interval), int(port), float(stats), verbose.get()).validate()
                new_links = [config if l.id == config.id else l for l in links] if old else links + [config]
                validate_links(new_links)
            except ValueError as exc:
                messagebox.showerror("Invalid settings", str(exc), parent=dialog)
                return
            if persist(output, new_links):
                tree.selection_set(config.id)
                tree.focus(config.id)
                refresh()
                dialog.destroy()
        ttk.Button(body, text="Cancel", command=dialog.destroy).grid(row=6, column=0, sticky="e", padx=4, pady=(8, 0))
        ttk.Button(body, text="Save", command=save).grid(row=6, column=1, sticky="e", pady=(8, 0))
        dialog.bind("<Escape>", lambda _: dialog.destroy())
        dialog.bind("<Return>", lambda _: save())
        dialog.grab_set()
        entries[1].focus_set()

    def settings():
        dialog = tk.Toplevel(root)
        dialog.title("Output settings")
        dialog.transient(root)
        dialog.resizable(False, False)
        body = ttk.Frame(dialog, padding=14)
        body.pack()
        value = tk.StringVar(value=output)
        ttk.Label(body, text="RTP destination (HOST:PORT)").pack(anchor="w")
        entry = ttk.Entry(body, textvariable=value, width=35)
        entry.pack(fill="x", pady=6)
        ttk.Label(body, text="Default: 127.0.0.1:5600\nOnly the active link is forwarded to this destination.").pack(anchor="w")
        def save():
            try:
                parse_address(value.get(), None)
            except ValueError as exc:
                messagebox.showerror("Invalid output", str(exc), parent=dialog)
                return
            if persist(value.get().strip(), links):
                dialog.destroy()
        ttk.Button(body, text="Save", command=save).pack(anchor="e", pady=(8, 0))
        dialog.bind("<Return>", lambda _: save())
        dialog.bind("<Escape>", lambda _: dialog.destroy())
        dialog.grab_set()
        entry.focus_set()

    def start(link):
        if not link or link.id in running:
            return
        stop = threading.Event()
        dest = parse_address(output, None)
        worker = threading.Thread(target=run_session, args=(link, dest, gate, stop, events), daemon=True)
        running[link.id] = (worker, stop)
        errors.pop(link.id, None)
        statuses[link.id] = "Starting"
        worker.start()
        refresh()

    def clear_output():
        nonlocal active
        gate.select(None)
        active = None
        refresh()

    def stop(link):
        if link and link.id in running:
            if active == link.id:
                clear_output()
            running[link.id][1].set()
            statuses[link.id] = "Stopping"
            refresh()

    def use_selected():
        nonlocal active
        link = selected()
        if link and link.id in running and not running[link.id][1].is_set():
            # Resolve the shared output once per selection rather than on every packet.
            # Local numeric IPv4 (the default) avoids a blocking DNS lookup entirely.
            try:
                host, port = parse_address(output, None)
                dest = (socket.gethostbyname(host), port)
            except OSError as exc:
                messagebox.showerror("Invalid output", str(exc), parent=root)
                return
            gate.select(link.id, dest)
            active = link.id
            log(f"Active output: {link.name} -> {fmt(dest)}")
            refresh()

    def remove():
        link = selected()
        if link and link.id not in running and messagebox.askyesno("Remove link", f"Remove {link.name}?", parent=root):
            persist(output, [l for l in links if l.id != link.id])

    def poll():
        nonlocal active
        changed = False
        while True:
            try:
                link_id, kind, value = events.get_nowait()
            except queue.Empty:
                break
            if kind == "status" and link_id in running and not running[link_id][1].is_set():
                statuses[link_id] = value
            elif kind == "error":
                errors[link_id] = value
            elif kind == "done":
                running.pop(link_id, None)
                if active == link_id:
                    gate.deselect(link_id)
                    active = None
                statuses[link_id] = "Error: " + errors[link_id] if link_id in errors else "Stopped"
            changed = True
        if changed:
            refresh()
        root.after(100, poll)

    def close():
        gate.select(None)
        for _, stop_event in running.values():
            stop_event.set()
        gate.close()
        root.destroy()

    def button(parent, text, command, side="left"):
        widget = ttk.Button(parent, text=text, command=command)
        widget.pack(side=side, padx=(0, 5) if side == "left" else (5, 0))
        return widget

    start_button = button(controls, "Start", lambda: start(selected()))
    stop_button = button(controls, "Stop", lambda: stop(selected()))
    use_button = button(controls, "Use for QGC", use_selected)
    clear_button = button(controls, "Clear output", clear_output)
    stop_all_button = button(controls, "Stop all", lambda: [stop(l) for l in links], "right")
    start_all_button = button(controls, "Start all", lambda: [start(l) for l in links], "right")
    button(config_controls, "Add link…", link_dialog)
    edit_button = button(config_controls, "Edit link…", lambda: link_dialog(selected()))
    remove_button = button(config_controls, "Remove", remove)
    settings_button = button(config_controls, "Output settings…", settings, "right")
    tree.bind("<<TreeviewSelect>>", lambda _: refresh())
    root.protocol("WM_DELETE_WINDOW", close)
    refresh()
    root.after(100, poll)
    root.mainloop()
    return 0


if __name__ == "__main__":
    sys.exit(gui_main())
