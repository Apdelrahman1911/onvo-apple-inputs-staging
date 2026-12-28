// Runs in the page before the game. Behind another app iOS gives a page no frames and one timer
// per second, so a host's world would stand still for everybody in the room. While the player is
// in a room, the app sends beats there instead, and the game gets its frames and timers from them.
(() => {
  // A game that counts its steps gets those it missed since the last beat, but never a flood.
  const mostRepeats = 4;
  const now = performance.now.bind(performance);
  const native = {
    frame: window.requestAnimationFrame.bind(window),
    cancelFrame: window.cancelAnimationFrame.bind(window),
    timeout: window.setTimeout.bind(window),
    interval: window.setInterval.bind(window),
    clear: window.clearTimeout.bind(window),
  };
  const report = window.reportError.bind(window);
  const read = (name) => Object.getOwnPropertyDescriptor(Document.prototype, name).get.bind(document);
  const isHidden = read('hidden');
  const state = read('visibilityState');

  let isKept = false;
  let isBeating = false;

  // MARK: Frames and timers

  const frames = new Map();
  const timers = new Map();

  window.requestAnimationFrame = (callback) => {
    if (typeof callback !== 'function') return native.frame(callback);
    const id = native.frame((time) => {
      frames.delete(id);
      callback(time);
    });
    frames.set(id, callback);
    return id;
  };
  window.cancelAnimationFrame = (id) => {
    frames.delete(id);
    native.cancelFrame(id);
  };

  const timer = (start, repeats) =>
    function (callback, delay, ...values) {
      if (typeof callback !== 'function') return start(callback, delay, ...values);
      const pause = Math.max(Number(delay) || 0, repeats ? 4 : 0);
      const entry = { pause, repeats, due: now() + pause, run: () => Reflect.apply(callback, window, values) };
      const id = start(() => {
        // A beat was faster.
        if (isBeating && repeats && now() < entry.due) return;
        if (repeats) entry.due = now() + pause;
        else timers.delete(id);
        entry.run();
      }, delay);
      timers.set(id, entry);
      return id;
    };
  window.setTimeout = timer(native.timeout, false);
  window.setInterval = timer(native.interval, true);
  window.clearTimeout = window.clearInterval = (id) => {
    timers.delete(Number(id));
    native.clear(id);
  };

  // One callback that throws does not keep the others from running, as in the browser.
  function attempt(work) {
    try {
      work();
    } catch (error) {
      report(error);
    }
  }

  function beat() {
    if (!isKept || !isHidden()) return;
    if (!isBeating) {
      isBeating = true;
      stopDrawing();
    }
    const time = now();
    for (const [id, entry] of [...timers].sort(([, a], [, b]) => a.due - b.due)) {
      if (!entry.repeats) {
        if (entry.due > time || !timers.delete(id)) continue;
        native.clear(id);
        attempt(entry.run);
        continue;
      }
      for (let count = 0; count < mostRepeats && entry.due <= time && timers.has(id); count++) {
        entry.due += entry.pause;
        attempt(entry.run);
      }
      if (entry.due <= time) entry.due = time + entry.pause;
    }
    for (const [id, callback] of [...frames]) {
      // An earlier one may have called it off.
      if (!frames.delete(id)) continue;
      native.cancelFrame(id);
      attempt(() => callback(time));
    }
  }

  function rest() {
    if (!isBeating) return;
    isBeating = false;
    draw();
  }

  // MARK: Pictures

  // iOS takes the graphics away from an app that draws in the background, and nobody sees it.
  const drawing = [
    'drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced', 'drawRangeElements',
    'clear', 'clearBufferfv', 'clearBufferiv', 'clearBufferuiv', 'clearBufferfi', 'blitFramebuffer',
    'copyTexImage2D', 'copyTexSubImage2D', 'copyTexSubImage3D', 'generateMipmap', 'readPixels', 'flush', 'finish',
  ];
  let undo = [];
  function stopDrawing() {
    const owners = [
      [window.WebGLRenderingContext, drawing],
      [window.WebGL2RenderingContext, drawing],
      [window.GPUQueue, ['submit']],
    ];
    for (const [owner, names] of owners) {
      for (const name of names) {
        const method = owner && Object.getOwnPropertyDescriptor(owner.prototype, name);
        if (!method?.configurable) continue;
        Object.defineProperty(owner.prototype, name, { ...method, value() {} });
        undo.push(() => Object.defineProperty(owner.prototype, name, method));
      }
    }
  }
  function draw() {
    for (const step of undo) step();
    undo = [];
  }

  // MARK: What the game hears

  // Games pause when their page is hidden. In a room they hear `focus(false)` instead, which
  // lets go of the controls and leaves the world running.
  Object.defineProperty(document, 'hidden', { configurable: true, get: () => !isKept && isHidden() });
  Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => (isKept ? 'visible' : state()) });
  addEventListener(
    'visibilitychange',
    (event) => {
      if (!event.isTrusted) return;
      if (!isHidden()) rest();
      if (isKept) event.stopImmediatePropagation();
    },
    true,
  );

  // The app's end is in a world of its own. Events are what the two share.
  function keep(kept) {
    if (kept === isKept) return;
    isKept = kept;
    if (!kept) rest();
    if (isHidden()) document.dispatchEvent(new Event('visibilitychange', { bubbles: true }));
  }
  document.addEventListener('onvo:keep', () => keep(true));
  document.addEventListener('onvo:release', () => keep(false));
  document.addEventListener('onvo:beat', beat);
})();
