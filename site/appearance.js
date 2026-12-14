(() => {
  const root = document.documentElement;
  const system = matchMedia("(prefers-color-scheme: dark)");
  const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
  const key = "nitnotch-appearance";
  let preference;
  try { preference = localStorage.getItem(key); } catch {}
  const preferredScheme = () => preference === "light" || preference === "dark"
    ? preference
    : system.matches ? "dark" : "light";
  root.dataset.scheme = preferredScheme();

  document.addEventListener("DOMContentLoaded", () => {
    const control = document.querySelector(".appearance");
    const fader = control.querySelector("input");
    let activeTransition;
    let pointerInput = false;
    const reflect = (scheme) => {
      root.dataset.scheme = scheme;
      fader.value = scheme === "dark" ? "1" : "0";
      fader.setAttribute("aria-valuetext", scheme === "dark" ? "Dark" : "Light");
    };
    reflect(preferredScheme());
    control.hidden = false;
    system.addEventListener("change", () => {
      if (!preference) reflect(preferredScheme());
    });

    fader.addEventListener("pointerdown", () => { pointerInput = true; });
    fader.addEventListener("keydown", () => { pointerInput = false; });
    fader.addEventListener("pointercancel", () => { pointerInput = false; });
    fader.addEventListener("change", () => {
      const scheme = fader.value === "1" ? "dark" : "light";
      const animate = pointerInput && !reducedMotion.matches && document.startViewTransition;
      pointerInput = false;
      preference = scheme;
      try { localStorage.setItem(key, scheme); } catch {}
      activeTransition?.skipTransition();
      if (!animate) {
        reflect(scheme);
        return;
      }

      const bounds = fader.getBoundingClientRect();
      const x = scheme === "dark" ? bounds.right - 7 : bounds.left + 7;
      const y = bounds.top + bounds.height / 2;
      const radius = Math.hypot(Math.max(x, innerWidth - x), Math.max(y, innerHeight - y));
      const transition = document.startViewTransition(() => reflect(scheme));
      activeTransition = transition;
      transition.ready.then(() => root.animate([
        { clipPath: `circle(0px at ${x}px ${y}px)` },
        { clipPath: `circle(${radius}px at ${x}px ${y}px)` },
      ], {
        pseudoElement: "::view-transition-new(root)",
        duration: 440,
        easing: "cubic-bezier(.22, 1, .36, 1)",
        fill: "both",
      }), () => {});
      transition.finished.catch(() => {}).finally(() => {
        if (activeTransition === transition) activeTransition = undefined;
      });
    });
  });
})();
