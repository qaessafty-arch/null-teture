"""HTTP server for the frontend plus a WebSocket channel for gesture events.

* HTTP (default port 8000) serves the project folder; "/" redirects to the app.
* WebSocket (default port 8765) broadcasts JSON events to every connected browser
  and accepts JSON messages from it ({"type": "config", ...}).

The tracking thread calls ``publish()``; it is thread-safe.
"""
from __future__ import annotations

import asyncio
import json
import logging
import threading
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Callable

import websockets

log = logging.getLogger(__name__)


class _Handler(SimpleHTTPRequestHandler):
    # Windows can map .js to text/plain via the registry, which breaks ES modules.
    extensions_map = {
        **SimpleHTTPRequestHandler.extensions_map,
        ".js": "text/javascript", ".mjs": "text/javascript", ".json": "application/json",
        ".css": "text/css", ".html": "text/html", ".svg": "image/svg+xml",
        ".wasm": "application/wasm",
    }

    def do_GET(self) -> None:
        if self.path.startswith("/frontend/flutter/"):
            # Redirect old subpath to root
            new_path = self.path[len("/frontend/flutter"):]
            self.send_response(302)
            self.send_header("Location", new_path if new_path else "/")
            self.end_headers()
            return
        if self.path in ("/", "/index.html"):
            root_dir = Path(self.directory)
            if not (root_dir / "index.html").exists() and (root_dir / "frontend" / "index.html").exists():
                self.send_response(302)
                self.send_header("Location", "/frontend/index.html")
                self.end_headers()
                return
        super().do_GET()

    def end_headers(self) -> None:
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def log_message(self, fmt: str, *args) -> None:  # keep the console readable
        log.debug("http: " + fmt, *args)


class AppServer:
    def __init__(self, root: Path, http_port: int, ws_port: int,
                 on_message: Callable[[dict], None] | None = None, allow_inject: bool = False) -> None:
        self.root, self.http_port, self.ws_port = root, http_port, ws_port
        self.on_message = on_message
        self.allow_inject = allow_inject
        self._clients: set = set()
        self._loop: asyncio.AbstractEventLoop | None = None
        self._queue: asyncio.Queue | None = None
        self._ready = threading.Event()
        self._sticky: dict[str, str] = {}      # last status/config message, replayed to new clients
        self._http: ThreadingHTTPServer | None = None
        self._stop: asyncio.Event | None = None

    # ------------------------------------------------------------- lifecycle
    def start(self) -> None:
        flutter_dir = self.root / "frontend" / "flutter"
        serve_dir = flutter_dir if (flutter_dir / "index.html").exists() else self.root
        handler = partial(_Handler, directory=str(serve_dir))
        self._http = ThreadingHTTPServer(("127.0.0.1", self.http_port), handler)
        threading.Thread(target=self._http.serve_forever, name="http", daemon=True).start()
        threading.Thread(target=self._run_ws, name="websocket", daemon=True).start()
        if not self._ready.wait(10):
            raise RuntimeError("WebSocket server did not start")
        log.info("App:       http://127.0.0.1:%d/", self.http_port)
        log.info("Gestures:  ws://127.0.0.1:%d/", self.ws_port)

    def stop(self) -> None:
        if self._http is not None:
            self._http.shutdown()
        if self._loop is not None and self._stop is not None:
            self._loop.call_soon_threadsafe(self._stop.set)

    def publish(self, event: dict) -> None:
        """Thread-safe: queue an event for every connected browser."""
        if self._loop is None or self._queue is None:
            return
        text = json.dumps(event, separators=(",", ":"))
        if event.get("type") in ("status", "config"):
            self._sticky[event["type"]] = text
        self._loop.call_soon_threadsafe(self._queue.put_nowait, text)

    @property
    def client_count(self) -> int:
        return len(self._clients)

    # ------------------------------------------------------------- internals
    def _run_ws(self) -> None:
        asyncio.run(self._main())

    async def _main(self) -> None:
        self._loop = asyncio.get_running_loop()
        self._queue = asyncio.Queue()
        self._stop = asyncio.Event()
        async with websockets.serve(self._handle, "127.0.0.1", self.ws_port, max_size=2 ** 20):
            self._ready.set()
            sender = asyncio.create_task(self._broadcast())
            await self._stop.wait()
            sender.cancel()

    async def _broadcast(self) -> None:
        while True:
            text = await self._queue.get()
            if self._clients:
                websockets.broadcast(self._clients, text)

    async def _handle(self, websocket) -> None:
        self._clients.add(websocket)
        try:
            for text in self._sticky.values():
                await websocket.send(text)
            async for raw in websocket:
                try:
                    message = json.loads(raw)
                except json.JSONDecodeError:
                    continue
                if not isinstance(message, dict):
                    continue
                if message.get("type") == "inject" and self.allow_inject:
                    for event in message.get("events", []):
                        if isinstance(event, dict):
                            self.publish(event)
                elif self.on_message is not None:
                    try:
                        self.on_message(message)
                    except Exception:
                        log.exception("Error handling message %s", message.get("type"))
        except websockets.ConnectionClosed:
            pass
        finally:
            self._clients.discard(websocket)
