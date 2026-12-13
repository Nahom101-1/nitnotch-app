// Links that change per release live here, in one place.
const CONFIG = {
  // Served next to this page by the release workflow (Cloudflare Pages)
  download: "downloads/NitNotch.dmg",
  // Polar checkout link; empty hides the Buy button
  buy: "",
  // The complete source of the current release (GPL)
  source: "downloads/NitNotch-source.zip",
  version: "1.0.0",
};

for (const link of document.querySelectorAll("[data-link]")) {
  const url = CONFIG[link.dataset.link];
  if (url) link.href = url;
  else if (link.dataset.link === "buy") link.hidden = true;
}
for (const el of document.querySelectorAll("[data-version]")) el.textContent = CONFIG.version;

// The hero: NitNotch's real views. A song plays in the closed notch, the cursor opens it
// into the player, then a meeting, an agent and a timer each have their moment.
const screen = document.querySelector(".screen");
const cursor = screen.querySelector(".cursor");
const shots = Object.fromEntries([...screen.querySelectorAll(".shot")].map((el) => [el.dataset.shot, el]));
const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const reduced = matchMedia("(prefers-reduced-motion: reduce)").matches;

function show(name) {
  for (const [key, el] of Object.entries(shots)) el.classList.toggle("on", key === name);
  screen.classList.toggle("is-open", name === "open");
}

function moveCursor(left, top) {
  cursor.style.left = left;
  cursor.style.top = top;
}

async function loop() {
  for (;;) {
    show("music");
    moveCursor("72%", "72%");
    await wait(2200);
    moveCursor("50%", "1.5%");
    await wait(900);
    show("open");
    await wait(4200);
    moveCursor("30%", "78%");
    await wait(400);
    show("music");
    await wait(1800);
    show("meeting");
    await wait(2800);
    show("agent");
    await wait(2800);
    show("timer");
    await wait(2400);
  }
}

if (reduced) {
  show("open");
  cursor.hidden = true;
} else {
  loop();
}

// Sections ease in as they scroll into view
const io = new IntersectionObserver((entries) => {
  for (const entry of entries) {
    if (!entry.isIntersecting) continue;
    entry.target.classList.add("in");
    io.unobserve(entry.target);
  }
}, { threshold: 0.15 });
if (!reduced) {
  for (const el of document.querySelectorAll(".band > *:not(.kicker)")) {
    el.classList.add("reveal");
    io.observe(el);
  }
}

// The colours section cycles through three covers
const covers = [...document.querySelectorAll(".stack img")];
let cover = covers.length - 1;
if (!reduced && covers.length) {
  setInterval(() => {
    covers[cover].classList.remove("on");
    cover = (cover + 1) % covers.length;
    covers[cover].classList.add("on");
  }, 3000);
}

