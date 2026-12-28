// Runs before the game, in the relay's world. A game says that it is ready as soon as its code
// has run. What it loads after that would show like a website that is still opening, so this
// tells the app when there is something to see. It only looks and changes nothing in the page.
(() => {
  const native = webkit.messageHandlers.onvo;
  // Milliseconds. For so long nothing may load and no frame may be late.
  const calm = 300;
  const late = 150;
  // A loading screen that is still there gets more time than a game that never comes to rest.
  const longest = { loader: 15000, other: 5000 };
  const loaders = new Set(['load', 'loading', 'loader', 'preload', 'preloading', 'preloader']);
  // How pages mark a loading screen that is over, or that now shows an error.
  const over = new Set(['loaded', 'done', 'complete', 'off', 'hide', 'hidden', 'out', 'error', 'failed', 'fatal']);

  function isLoader(element) {
    const names = `${element.id} ${element.getAttribute('class') ?? ''}`;
    const words = names.replace(/([a-z])([A-Z])/g, '$1 $2').toLowerCase().split(/[^a-z]+/);
    if (!words.some((word) => loaders.has(word)) || words.some((word) => over.has(word))) return false;
    // In the middle of the screen, or all over it. A small one in a corner is part of the game.
    const box = element.getBoundingClientRect();
    const [x, y] = [innerWidth / 2, innerHeight / 2];
    if (box.left >= x || box.right <= x || box.top >= y || box.bottom <= y) return false;
    // One that fades out has done its work.
    if (Number(getComputedStyle(element).opacity) < 0.9) return false;
    return element.checkVisibility?.({ opacityProperty: true, visibilityProperty: true }) ?? true;
  }
  const hasLoader = () => Array.from(document.querySelectorAll('[id*="load" i], [class*="load" i]')).some(isLoader);

  let isWatching = false;
  // The relay calls this when the game says that it is ready.
  globalThis.onvoStart = () => {
    if (isWatching) return;
    isWatching = true;
    const began = performance.now();
    let before = began,
      since = began;
    // A page that nobody sees gets no frames.
    const wait = () => (document.hidden ? setTimeout(look, 100) : requestAnimationFrame(look));
    function look() {
      const now = performance.now();
      const isLate = !document.hidden && now - before > late;
      before = now;
      const isLoading = hasLoader();
      const isBusy = document.readyState !== 'complete' || document.fonts.status === 'loading';
      if (isLoading || isBusy || isLate) since = now;
      if (now - since < calm && now - began < (isLoading ? longest.loader : longest.other)) return wait();
      native.postMessage({ state: 'shown' });
    }
    wait();
  };
})();
