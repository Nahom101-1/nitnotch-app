// Links that change per release live here, in one place.
const CONFIG = {
  // A stable name on the latest GitHub release (scripts/release.sh uploads it)
  download: "https://github.com/Nahom101-1/nitnotch/releases/latest/download/NitNotch.dmg",
  // Polar checkout link; empty hides the Buy button
  buy: "",
  source: "https://github.com/Nahom101-1/nitnotch",
  version: "1.0",
};

for (const link of document.querySelectorAll("[data-link]")) {
  const url = CONFIG[link.dataset.link];
  if (url) link.href = url;
  else if (link.dataset.link === "buy") link.hidden = true;
}
for (const el of document.querySelectorAll("[data-version]")) el.textContent = CONFIG.version;

// The hero: a closed notch with a song playing, the cursor opens it, the song
// changes and the colours follow, then it tucks itself away again.
const screen = document.querySelector(".screen");
const notch = screen.querySelector(".notch");
const cursor = screen.querySelector(".cursor");
const title = screen.querySelector(".title");
const artist = screen.querySelector(".artist");
const lyric = screen.querySelector(".lyric");
const wing = screen.querySelector(".lyric-wing");
const progress = screen.querySelector(".progress i");

const songs = [
  { title: "Velvet Hours", artist: "The Lanterns", colors: ["#ff4f7b", "#9b6bff"],
    lines: ["we drove all night with the windows down", "so the city could hear us sing", "and the radio sang it back"] },
  { title: "Paper Moons", artist: "Saltwater Radio", colors: ["#3fb6ff", "#5fd38d"],
    lines: ["paper moons above the bay", "hold the light another day", "till the tide carries it away"] },
  { title: "Golden Static", artist: "Juniper Hall", colors: ["#ffb347", "#ff4f7b"],
    lines: ["golden static on the line", "your voice arriving right on time", "every word a little sign"] },
];

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const reduced = matchMedia("(prefers-reduced-motion: reduce)").matches;

function play(song) {
  screen.style.setProperty("--cover-a", song.colors[0]);
  screen.style.setProperty("--cover-b", song.colors[1]);
  title.textContent = song.title;
  artist.textContent = song.artist;
  lyric.textContent = song.lines[0];
  wing.textContent = song.lines[1];
}

function moveCursor(left, top) {
  cursor.style.left = left;
  cursor.style.top = top;
}

async function sing(song, ms) {
  const step = ms / song.lines.length;
  for (const line of song.lines) {
    lyric.style.opacity = 0;
    await wait(200);
    lyric.textContent = line;
    lyric.style.opacity = 1;
    await wait(step - 200);
  }
}

async function loop() {
  let index = 0;
  for (;;) {
    const song = songs[index % songs.length];
    const next = songs[(index + 1) % songs.length];
    play(song);
    notch.dataset.state = "closed";
    progress.style.width = "18%";
    moveCursor("72%", "72%");

    await wait(1200);
    screen.classList.add("lyrics-on");
    await wait(2600);
    screen.classList.remove("lyrics-on");

    moveCursor("50%", "1.5%");
    await wait(1000);
    notch.dataset.state = "open";
    progress.style.width = "46%";
    await sing(song, 3600);

    play(next);
    progress.style.width = "4%";
    await wait(300);
    progress.style.width = "28%";
    await sing(next, 3600);

    moveCursor("30%", "78%");
    await wait(500);
    notch.dataset.state = "closed";
    await wait(1600);
    index += 2;
  }
}

if (reduced) {
  play(songs[0]);
  notch.dataset.state = "open";
  cursor.hidden = true;
} else {
  loop();
}
