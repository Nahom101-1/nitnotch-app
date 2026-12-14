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
    const button = document.querySelector(".appearance");
    let activeTransition;
    const reflect = (scheme) => {
      root.dataset.scheme = scheme;
      button.setAttribute("aria-pressed", String(scheme === "dark"));
    };
    reflect(preferredScheme());
    button.hidden = false;
    system.addEventListener("change", () => {
      if (!preference) reflect(preferredScheme());
    });

    button.addEventListener("click", (event) => {
      const scheme = root.dataset.scheme === "dark" ? "light" : "dark";
      preference = scheme;
      try { localStorage.setItem(key, scheme); } catch {}
      activeTransition?.skipTransition();
      if (reducedMotion.matches || !document.startViewTransition || event.detail === 0) {
        reflect(scheme);
        return;
      }

      // The new scheme spreads from the button
      const bounds = button.getBoundingClientRect();
      const x = bounds.left + bounds.width / 2;
      const y = bounds.top + bounds.height / 2;
      const radius = Math.hypot(Math.max(x, innerWidth - x), Math.max(y, innerHeight - y));
      const transition = document.startViewTransition(() => reflect(scheme));
      activeTransition = transition;
      transition.ready.then(() => root.animate([
        { clipPath: `circle(0px at ${x}px ${y}px)` },
        { clipPath: `circle(${radius}px at ${x}px ${y}px)` },
      ], {
        pseudoElement: "::view-transition-new(root)",
        duration: 420,
        easing: "cubic-bezier(.22, 1, .36, 1)",
        fill: "both",
      }), () => {});
      transition.finished.catch(() => {}).finally(() => {
        if (activeTransition === transition) activeTransition = undefined;
      });
    });
  });
})();
