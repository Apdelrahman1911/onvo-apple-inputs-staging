// Runs in the page before the game. It gives the game the answers it gets in the browser
// player's frame, where most of this is refused, and keeps system dialogs out of its reach.
(() => {
  // Games mix with the player's music and with room voice. The choice is made once, here,
  // because the app's audio session follows it.
  try {
    if (navigator.audioSession) navigator.audioSession.type = 'ambient';
  } catch {}

  // Peer connections are the one network path that neither the document policy nor
  // content rules cover. The others open dialogs of the system.
  const removed = [
    [window, ['RTCPeerConnection', 'webkitRTCPeerConnection', 'ApplePaySession', 'PaymentRequest']],
    [window, ['SpeechRecognition', 'webkitSpeechRecognition']],
    [Navigator.prototype, ['audioSession', 'geolocation', 'share', 'canShare']],
  ];
  for (const [owner, names] of removed) for (const name of names) delete owner[name];

  // iOS asks for the microphone before WebKit asks the app, so the app's own no comes too late.
  const refused = [
    [window.MediaDevices, ['getUserMedia', 'getDisplayMedia']],
    [window.Clipboard, ['read', 'readText']],
    [window.CredentialsContainer, ['get', 'create']],
  ];
  const refuse = () => Promise.reject(new DOMException('Not allowed in a game', 'NotAllowedError'));
  for (const [owner, names] of refused)
    for (const name of names) if (owner && name in owner.prototype) owner.prototype[name] = refuse;

  // The older way to the clipboard. Bound now, so that nothing the game replaces can matter.
  const bound = (method) => Function.prototype.call.bind(method);
  const execute = bound(Document.prototype.execCommand);
  const lowercase = bound(String.prototype.toLowerCase);
  const startsWith = bound(String.prototype.startsWith);
  Document.prototype.execCommand = function (command, ...rest) {
    const name = `${command}`;
    return !startsWith(lowercase(name), 'paste') && execute(this, name, ...rest);
  };

  // iOS only loads the description of a sound or video that does not play yet. A position set
  // then is lost, and with it every later one (webkit.org/b/261512, webkit.org/b/201216). It
  // happens with any address, so it is about time and not about where the files are. Such a
  // position waits here until the media can take it.
  const media = HTMLMediaElement.prototype;
  const position = Object.getOwnPropertyDescriptor(media, 'currentTime');
  const seeking = Object.getOwnPropertyDescriptor(media, 'seeking');
  const { fastSeek } = media;
  const waiting = new WeakMap();
  const seekLater = (element, time) => {
    const wait = waiting.get(element);
    if (wait) return (wait.time = time);
    const events = new AbortController();
    const { signal } = events;
    const end = () => {
      waiting.delete(element);
      events.abort();
    };
    waiting.set(element, { time, end });
    const seek = () => {
      const { time } = waiting.get(element);
      end();
      position.set.call(element, time);
    };
    element.addEventListener('canplay', seek, { signal, capture: true });
    element.addEventListener('emptied', end, { signal, capture: true });
    element.addEventListener('error', end, { signal, capture: true });
    // Going to where it already is makes WebKit load the rest and changes nothing else.
    // The game hears of the end of its own seek only.
    const hush = (event) => event.stopImmediatePropagation();
    element.addEventListener('seeked', hush, { signal, capture: true, once: true });
    position.set.call(element, position.get.call(element));
  };
  const isEarly = (element, time) =>
    Number.isFinite(time) && element.readyState === 1 && (waiting.has(element) || time !== position.get.call(element));
  Object.defineProperty(media, 'currentTime', {
    ...position,
    get() {
      return waiting.get(this)?.time ?? position.get.call(this);
    },
    set(value) {
      const time = Number(value);
      if (isEarly(this, time)) return void seekLater(this, Math.min(Math.max(time, 0), this.duration));
      waiting.get(this)?.end();
      position.set.call(this, value);
    },
  });
  Object.defineProperty(media, 'seeking', {
    ...seeking,
    get() {
      return waiting.has(this) || seeking.get.call(this);
    },
  });
  if (fastSeek)
    media.fastSeek = function (time) {
      if (isEarly(this, Number(time))) this.currentTime = time;
      else fastSeek.call(this, time);
    };
})();
