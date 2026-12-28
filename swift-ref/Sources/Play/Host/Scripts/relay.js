// Runs before the game in a world of its own: the page sees neither these names nor the
// native handler. It owns the app's end of the game's message port.
(() => {
  const native = webkit.messageHandlers.onvo;
  // The largest honest message is a document of 128 KiB, counted as JSON, with a few fields around it.
  const longest = 256 * 1024;
  const perSecond = 400;
  // The app copies every message on its main thread.
  const lengthPerSecond = 4 * 1024 * 1024;
  const touchLasts = 2000;
  const panels = ['room', 'chat', 'profile'];
  let port,
    count = 0,
    length = 0,
    since = 0,
    touched = -Infinity;

  // `navigator.userActivation` says nothing here: WebKit counts every script the app runs in
  // the page as a gesture. Events that the game makes up are not trusted.
  for (const type of ['pointerup', 'touchend', 'keydown']) {
    const touch = (event) => event.isTrusted && (touched = performance.now());
    addEventListener(type, touch, { capture: true, passive: true });
  }

  // The photo and file picker, also inside a shadow tree. From iOS 18.4 on the app refuses it as well.
  addEventListener('click', (event) => event.composedPath()[0].type === 'file' && event.preventDefault(), true);

  // JSON would silently turn NaN into null and drop undefined. Storage refuses both.
  function isStorable(value, depth = 0) {
    if (depth > 32) return false;
    if (value === null || typeof value === 'boolean' || typeof value === 'string') return true;
    if (typeof value === 'number') return Number.isFinite(value);
    if (typeof value !== 'object') return false;
    // `from` also visits the holes of an array.
    if (Array.isArray(value)) return Array.from(value).every((item) => isStorable(item, depth + 1));
    const kind = Object.getPrototypeOf(value);
    return (kind === null || kind === Object.prototype) && Object.values(value).every((item) => isStorable(item, depth + 1));
  }

  function refuse(message, error) {
    if (Number.isSafeInteger(message?.id)) port.postMessage({ type: 'ack', id: message.id, error });
  }

  function receive({ data }) {
    const now = performance.now();
    if (now - since >= 1000) {
      since = now;
      count = length = 0;
    }
    if (++count > perSecond) return refuse(data, 'rate_limit');
    const isStorage = data?.type === 'storage';
    if (isStorage && data.payload?.op === 'set' && !isStorable(data.payload.value)) return refuse(data, 'validation_failed');
    let text;
    try {
      text = JSON.stringify(data);
    } catch {
      return refuse(data, 'validation_failed');
    }
    if (typeof text !== 'string') return;
    if (text.length > longest) return refuse(data, isStorage ? 'validation_failed' : 'too_large');
    length += text.length;
    if (length > lengthPerSecond) return refuse(data, 'rate_limit');
    native.postMessage({ text, gesture: now - touched < touchLasts });
    if (data.type === 'ready') onvoStart();
    // One touch opens one panel, so a closed one does not come right back.
    if (panels.includes(data.type)) touched = -Infinity;
  }

  addEventListener('load', function connect(event) {
    // The page can send events of this name too.
    if (!event.isTrusted) return;
    removeEventListener('load', connect);
    const channel = new MessageChannel();
    port = channel.port1;
    port.onmessage = receive;
    postMessage('onvo:init', '*', [channel.port2]);
    native.postMessage({ state: 'connected' });
  });

  // JSON.parse, unlike a literal, keeps a "__proto__" key from another player as plain data.
  globalThis.onvoRelay = {
    push(batch) {
      for (const message of JSON.parse(batch)) port.postMessage(message);
    },
    // For the script that keeps a room going behind other apps.
    tell(word) {
      document.dispatchEvent(new Event(`onvo:${word}`));
    },
  };

  // Touches belong to the game. `:where` has no weight, so any rule of the game wins.
  const style = new CSSStyleSheet();
  style.replaceSync(`
    :where(html) {
      -webkit-touch-callout: none;
      -webkit-user-select: none;
      user-select: none;
      -webkit-tap-highlight-color: transparent;
      touch-action: pan-x pan-y;
      overscroll-behavior: none;
    }
    :where(a, img) { -webkit-user-drag: none; }
    :where(input, textarea, [contenteditable]) { -webkit-user-select: text; user-select: text; }
  `);
  document.adoptedStyleSheets = [style];
})();
