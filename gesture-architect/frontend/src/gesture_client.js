// WebSocket client for the Python hand-tracking backend. Reconnects automatically,
// so the app keeps working (mouse + keyboard) whether or not the backend is running.

export class GestureClient extends EventTarget {
  constructor(url) {
    super();
    this.url = url;
    this.status = 'connecting';
    this._delay = 500;
    this._ws = null;
  }

  connect() {
    this._setStatus('connecting');
    let ws;
    try {
      ws = new WebSocket(this.url);
    } catch {
      this._scheduleReconnect();
      return;
    }
    this._ws = ws;
    ws.onopen = () => {
      this._delay = 500;
      this._setStatus('connected');
    };
    ws.onmessage = (msg) => {
      let event;
      try {
        event = JSON.parse(msg.data);
      } catch {
        return;
      }
      if (event && typeof event.type === 'string') this.dispatchEvent(new CustomEvent('gesture', { detail: event }));
    };
    ws.onclose = () => {
      this._ws = null;
      this._setStatus('offline');
      this._scheduleReconnect();
    };
    ws.onerror = () => ws.close();
  }

  send(message) {
    if (this._ws && this._ws.readyState === WebSocket.OPEN) {
      this._ws.send(JSON.stringify(message));
      return true;
    }
    return false;
  }

  _scheduleReconnect() {
    setTimeout(() => this.connect(), this._delay);
    this._delay = Math.min(5000, this._delay * 1.6);
  }

  _setStatus(status) {
    if (status === this.status) return;
    this.status = status;
    this.dispatchEvent(new CustomEvent('status', { detail: status }));
  }
}
