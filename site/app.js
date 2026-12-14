// Links that change per release live here, in one place.
const CONFIG = {
  // The newest release's DMG, from the public releases repo
  download: "https://github.com/Nahom101-1/nitnotch-releases/releases/latest/download/NitNotch.dmg",
  // Polar checkout link; empty hides the Buy button
  buy: "",
  version: "0.9.4",
};

for (const link of document.querySelectorAll("[data-download]")) link.href = CONFIG.download;
const buyLink = document.querySelector("[data-buy]");
if (CONFIG.buy) {
  buyLink.href = CONFIG.buy;
  buyLink.hidden = false;
}
for (const version of document.querySelectorAll("[data-version]")) version.textContent = CONFIG.version;

const demo = document.querySelector(".demo");
const display = document.querySelector("#hero-display");
const sleeve = document.querySelector("#sleeve");
const sleeveNotch = sleeve.querySelector(".selector-notch");
const previewTracks = [...document.querySelectorAll(".showcase-player")].map((preview) => ({
  title: preview.querySelector(".showcase-title"),
  artist: preview.querySelector(".showcase-artist"),
}));
const handoff = document.querySelector(".notch-handoff");
const handoffTitle = handoff.querySelector("strong");
const handoffMeter = handoff.querySelector(".handoff-wave i");
const handoffPlay = handoff.querySelector("button");
const player = document.querySelector("#player");
const audio = document.querySelector("#demo-audio");
const camera = demo.querySelector(".camera");
const fullCover = player.querySelector(".player-cover");
const compactCover = camera.querySelector(".compact-cover");
const peekTitle = camera.querySelector(".peek-track strong");
const peekArtist = camera.querySelector(".peek-track span");
const peekProgress = camera.querySelector(".peek-progress i");
const transport = player.querySelector(".transport");
const sleeveTransport = document.querySelector("#play-excerpt");
const displayExamples = document.querySelector(".display-examples");
const displayScreens = [...displayExamples.querySelectorAll(".display-screen")];
const compactMeters = [...document.querySelectorAll(".compact-meter")];
const displayTransport = document.querySelector("#display-play");
const playerArtist = document.querySelector("#player-artist");
const lyricsToggle = player.querySelector(".lyrics-toggle");
const lyric = document.querySelector(".screen-lyric");
const reading = player.querySelector(".player-reading");
const readingLines = [...reading.children];
const footerLyric = player.querySelector(".footer-lyric");
const trackLink = player.querySelector(".track-link");
const elapsed = document.querySelector("#elapsed");
const duration = document.querySelector("#duration");
const seek = document.querySelector("#seek");
const wave = document.querySelector("#waveform").getContext("2d");
const status = player.querySelector(".player-status");
const title = document.querySelector("#player-title");
const trackButtons = [...document.querySelectorAll("[data-track]")];
const edgePlayer = document.querySelector(".edge-player");
const edgeToggle = edgePlayer.querySelector(".edge-toggle");
const edgeControls = edgePlayer.querySelector(".edge-controls");
const edgeName = edgePlayer.querySelector(".edge-name");
const edgeLyric = edgePlayer.querySelector(".edge-lyric");
const edgeTransport = edgePlayer.querySelector(".edge-transport");
const saveLyric = document.querySelector(".save-lyric");
const trayCard = document.querySelector(".tray-card");
const saveResult = document.querySelector(".save-result");

const tracks = [
  {
    key: "velvet",
    file: "swansong.mp3",
    source: "https://commons.wikimedia.org/wiki/File:Josh_Woodward_-_Breadcrumbs_-_01_-_Swansong.ogg",
    title: "Swansong",
    artist: "Josh Woodward",
    duration: 22,
    cues: [[1.2, "I never thought I'd see the day"], [4.8, "I thought that I had finally moved along"], [14, "This is not where I belong"]],
  },
  {
    key: "tide",
    file: "let-it-in.mp3",
    source: "https://commons.wikimedia.org/wiki/File:Josh_Woodward_-_Ashes_-_01_-_Let_It_In.ogg",
    title: "Let It In",
    artist: "Josh Woodward",
    duration: 22,
    cues: [[1.3, "It starts with an itch and a tingle"], [9.2, "My legs won’t let me stand"]],
  },
  {
    key: "green",
    file: "good-to-go.mp3",
    source: "https://commons.wikimedia.org/wiki/File:Josh_Woodward_-_The_Simple_Life,_Part_2_-_07_-_Good_To_Go.ogg",
    title: "Good to Go",
    artist: "Josh Woodward",
    duration: 22,
    cues: [[1.1, "I’m here knocking at your door"], [5.76, "It’s two in the morning"], [15.18, "So let’s go out and raise some hell"]],
  },
];
let trackIndex = 0;
let queuedSeek;
let playbackRequest = 0;
// Match the installed app's current hover preference and its 100 ms leave grace.
const hoverOpenDelay = 1000;
const hoverLeaveGrace = 100;
let hoverTimer;
let openedFromHover = false;
let coverFlight;
let playbackFrame;
let playerVisible = true;
let edgeUsed = false;
let edgePinned = false;
let waveformInk = getComputedStyle(display).getPropertyValue("--track-progress").trim();

// Match the tapered, layered line in the app’s WaveformScrubber.
function buildWaveform(title, artist) {
  const mask = 0xffffffffffffffffn;
  let seed = 0xcbf29ce484222325n;
  for (const byte of new TextEncoder().encode(title + artist)) {
    seed = (seed ^ BigInt(byte)) * 0x100000001b3n & mask;
  }
  function unit() {
    seed = (seed + 0x9e3779b97f4a7c15n) & mask;
    let word = ((seed ^ (seed >> 30n)) * 0xbf58476d1ce4e5b9n) & mask;
    word = ((word ^ (word >> 27n)) * 0x94d049bb133111ebn) & mask;
    return Number((word ^ (word >> 31n)) >> 11n) / 2 ** 53;
  }
  const harmonics = Array.from({ length: 3 }, (_, index) => ({
    amplitude: .18 + unit() * .22 / (index + 1),
    frequency: 5 + unit() * 6 * (index + 1),
    phase: unit() * 2 * Math.PI,
  }));
  const { width, height } = wave.canvas;
  const steps = Math.max(2, Math.floor(width / 2));
  return Array.from({ length: steps + 1 }, (_, step) => {
    const fraction = step / steps;
    const angle = fraction * Math.PI;
    const signal = harmonics.reduce((sum, { amplitude, frequency, phase }) =>
      sum + amplitude * Math.sin(angle * frequency + phase), 0);
    const y = height / 2 * (1 - signal * Math.sqrt(Math.sin(angle)));
    return `${step === 0 ? "M" : "L"}${(fraction * width).toFixed(2)} ${y.toFixed(2)}`;
  }).join(" ");
}

let waveformPath;

function syncWaveformShape() {
  const { title, artist } = tracks[trackIndex];
  const shape = buildWaveform(title, artist);
  waveformPath = new Path2D(shape);
  const { width, height } = wave.canvas;
  const line = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${height}" preserveAspectRatio="none"><path d="${shape}" fill="none" stroke="white" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
  const image = `url("data:image/svg+xml,${encodeURIComponent(line)}")`;
  sleeve.style.setProperty("--wave-image", image);
  displayExamples.style.setProperty("--wave-image", image);
}

function drawWaveform(progress) {
  if (!waveformPath) return;
  const { width, height } = wave.canvas;
  wave.clearRect(0, 0, width, height);
  wave.lineCap = "round";
  wave.lineJoin = "round";
  wave.strokeStyle = "#a3899a";
  wave.lineWidth = 1.4;
  wave.stroke(waveformPath);
  wave.save();
  wave.beginPath();
  wave.rect(0, 0, width * progress, height);
  wave.clip();
  wave.strokeStyle = waveformInk;
  wave.lineWidth = 2;
  wave.stroke(waveformPath);
  wave.restore();
}

syncWaveformShape();

function syncPosition(position = queuedSeek ?? audio.currentTime) {
  const length = Number.isFinite(audio.duration) ? audio.duration : tracks[trackIndex].duration;
  const shownLength = Math.round(length);
  const seconds = Math.min(shownLength, Math.floor(position));
  const time = (value) => `${Math.floor(value / 60)}:${String(value % 60).padStart(2, "0")}`;
  elapsed.textContent = time(seconds);
  elapsed.dateTime = `PT${seconds}S`;
  const remaining = shownLength - seconds;
  duration.textContent = `−${time(remaining)}`;
  duration.dateTime = `PT${remaining}S`;
  seek.max = length;
  seek.value = position;
  const progress = Math.min(position / length, 1);
  drawWaveform(progress);
  const fill = `inset(0 ${(1 - progress) * 100}% 0 0)`;
  sleeve.style.setProperty("--display-fill", fill);
  handoffMeter.style.clipPath = fill;
  displayExamples.style.setProperty("--display-fill", fill);
  seek.setAttribute("aria-valuetext", `${time(seconds)} of ${time(shownLength)}`);
  const { cues } = tracks[trackIndex];
  const preview = audio.paused && position === 0;
  const line = (preview ? cues[0]?.[1] : cues.findLast(([at]) => position >= at)?.[1]) ?? "";
  const lyricChanged = lyric.textContent !== line;
  if (lyricChanged) lyric.textContent = line;
  const lyricsIndex = Math.max(0, cues.findLastIndex(([at, text]) => at <= position && text));
  const surrounding = [
    cues[lyricsIndex - 1]?.[1] ?? "",
    cues[lyricsIndex]?.[1] || tracks[trackIndex].title,
    cues[lyricsIndex + 1]?.[1] || tracks[trackIndex].nextLyric || "",
  ];
  readingLines.forEach((node, index) => {
    if (node.textContent !== surrounding[index]) node.textContent = surrounding[index];
  });
  if (footerLyric.textContent !== line) footerLyric.textContent = line;
  if (edgeLyric.textContent !== line) edgeLyric.textContent = line;
  saveLyric.disabled = !line;
  if (lyricChanged && line && !audio.paused && !reducedMedia.matches) {
    const emphasis = demo.hasAttribute("data-reading") ? readingLines[1] : footerLyric;
    const lineOnScreen = edgePlayer.hidden ? emphasis : edgeLyric;
    lineOnScreen.animate([{ opacity: .58 }, { opacity: 1 }], { duration: 220, easing: "ease-out" });
  }
  syncLyricVisibility();
}

function syncLyricVisibility() {
  peekProgress.style.transform = `scaleX(${Math.min(audio.currentTime / (audio.duration || tracks[trackIndex].duration), 1)})`;
  const visible = !demo.hasAttribute("data-reading") && Boolean(lyric.textContent) && (demo.dataset.open === "true" || demo.dataset.playing === "true");
  lyric.setAttribute("aria-hidden", String(!visible));
}

function animatePlayback() {
  const length = audio.duration || tracks[trackIndex].duration;
  const progress = Math.min(1, audio.currentTime / length);
  if (demo.dataset.open === "true") drawWaveform(progress);
  else if (demo.hasAttribute("data-peek")) peekProgress.style.transform = `scaleX(${progress})`;
  playbackFrame = requestAnimationFrame(animatePlayback);
}

// Sample the same eight-second motion as PulseBars.swift.
const pulseFrames = Array.from({ length: 5 }, (_, bar) =>
  Array.from({ length: 97 }, (_, step) => {
    const time = step / 12;
    const beat = Math.max(0, Math.sin(time * 2 * Math.PI)) ** 4;
    const wobble = .5 + .5 * Math.sin(time * (5.3 + bar * 1.7) + bar * 2.1) * Math.cos(time * (2.9 + bar * .8));
    return { transform: `scaleY(${.25 + .5 * wobble + .25 * beat})` };
  })
);
let pulseAnimations = [];

function syncPulseMotion() {
  const running = !audio.paused && !audio.ended && !document.hidden && !reducedMedia.matches;
  if (running && !pulseAnimations.length) {
    pulseAnimations = compactMeters.flatMap(meter =>
      [...meter.children].map((bar, index) => bar.animate(pulseFrames[index], {
        duration: 8000,
        iterations: Infinity,
      }))
    );
  } else if (!running && pulseAnimations.length) {
    pulseAnimations.forEach(animation => animation.cancel());
    pulseAnimations = [];
  }
}

function syncPlaybackMotion() {
  syncPulseMotion();
  cancelAnimationFrame(playbackFrame);
  if (!audio.paused && !audio.ended && playerVisible && !document.hidden && !reducedMedia.matches) {
    playbackFrame = requestAnimationFrame(animatePlayback);
  }
}

function syncPlayback() {
  const playing = !audio.paused && !audio.ended;
  if (playing) demo.removeAttribute("data-intro");
  edgeUsed ||= playing;
  demo.dataset.playing = String(playing);
  transport.setAttribute("aria-label", playing ? "Pause demo audio" : "Play demo audio");
  handoffPlay.setAttribute("aria-label", transport.getAttribute("aria-label"));
  handoff.dataset.playing = String(playing);
  sleeveTransport.textContent = playing ? "Pause excerpt" : "Play excerpt";
  displayTransport.textContent = playing ? "Pause demo" : "Play demo";
  displayExamples.toggleAttribute("data-playing", playing);
  edgePlayer.toggleAttribute("data-playing", playing);
  edgeTransport.setAttribute("aria-label", playing ? "Pause current excerpt" : "Play current excerpt");
  syncPosition();
  syncPlaybackMotion();
  queueHeader();
}

function publishTrack() {
  if (!("mediaSession" in navigator) || typeof MediaMetadata === "undefined") return;
  const { key, title, artist } = tracks[trackIndex];
  navigator.mediaSession.metadata = new MediaMetadata({
    title, artist, artwork: [{ src: `img/demo-covers/${key}.webp`, sizes: "420x420", type: "image/webp" }],
  });
}
async function playAudio() {
  const request = ++playbackRequest;
  status.hidden = true;
  if (audio.ended) audio.currentTime = 0;
  try {
    await audio.play();
    if (request === playbackRequest) publishTrack();
  } catch (error) {
    if (request !== playbackRequest || error.name === "AbortError") return;
    status.textContent = "Demo audio could not start. Try playing it again.";
    status.hidden = false;
    syncPlayback();
  }
}

function selectTrack(index, { autoplay = !audio.paused && !audio.ended } = {}) {
  if (index === trackIndex) return;
  playbackRequest++;
  audio.pause();
  queuedSeek = undefined;
  status.hidden = true;
  trackIndex = index;
  const { key, file, title: trackTitle, artist, cues, source } = tracks[index];
  trackLink.href = source;
  audio.src = `audio/${file}`;
  display.dataset.theme = key;
  sleeve.dataset.theme = key;
  displayExamples.dataset.theme = key;
  edgePlayer.dataset.theme = key;
  edgeName.textContent = trackTitle;
  waveformInk = getComputedStyle(display).getPropertyValue("--track-progress").trim();
  title.textContent = trackTitle;
  peekTitle.textContent = trackTitle;
  peekArtist.textContent = artist;
  playerArtist.textContent = artist;
  syncWaveformShape();
  for (const preview of previewTracks) {
    preview.title.textContent = trackTitle;
    preview.artist.textContent = artist;
  }
  lyricsToggle.disabled = cues.length === 0;
  if (!cues.length) setReading(false);
  trackButtons.forEach((button) => button.setAttribute("aria-pressed", String(button.dataset.track === key)));
  syncPosition(0);
  if (autoplay) playAudio();
}

function setReading(show) {
  demo.toggleAttribute("data-reading", show);
  reading.setAttribute("aria-hidden", String(!show));
  const label = show ? "Player" : "Lyrics";
  lyricsToggle.setAttribute("aria-label", label);
  lyricsToggle.title = label;
  syncLyricVisibility();
}

function moveCover(from, opening) {
  const artwork = fullCover.getBoundingClientRect();
  if (!artwork.width || !from.width) return;
  const compact = compactCover.getBoundingClientRect();
  const styles = getComputedStyle(demo);
  const phase = opening ? "open" : "close";
  const timing = styles.getPropertyValue(`--native-${phase}-spring`).trim();
  const duration = parseFloat(styles.getPropertyValue(`--native-${phase}-time`));
  const destination = opening ? artwork : {
    x: compact.x + (camera.offsetWidth - Math.max(demo.offsetWidth * .45, camera.offsetWidth)) / 2,
    y: compact.y,
    width: compact.width,
  };
  const relative = (frame) =>
    `translate(${frame.x - artwork.x}px, ${frame.y - artwork.y}px) scale(${frame.width / artwork.width})`;

  demo.setAttribute("data-cover-flight", "");
  const flight = fullCover.animate(
    [{ transform: relative(from) }, { transform: relative(destination) }],
    { duration, easing: timing },
  );
  coverFlight = flight;
  flight.finished.then(() => {
    if (coverFlight !== flight) return;
    coverFlight = undefined;
    demo.removeAttribute("data-cover-flight");
  }, () => {});
}

function setOpen(open, instant = false, fromHover = false) {
  clearTimeout(hoverTimer);
  if (!open) demo.removeAttribute("data-intro");
  const wasOpen = demo.dataset.open === "true";
  const animateCover = open !== wasOpen && !instant && !reducedMedia.matches &&
    fullCover.animate && demo.dataset.playing === "true";
  const coverStart = animateCover && (wasOpen || coverFlight ? fullCover : compactCover).getBoundingClientRect();
  coverFlight?.cancel();
  coverFlight = undefined;
  demo.removeAttribute("data-cover-flight");
  openedFromHover = open && fromHover;
  demo.removeAttribute("data-peek");
  demo.toggleAttribute("data-instant", instant);
  demo.dataset.open = String(open);
  player.inert = !open;
  camera.setAttribute("aria-expanded", String(open));
  camera.setAttribute("aria-label", open ? "Close notch player" : "Open notch player");
  if (open) setReading(fromHover && !audio.paused && tracks[trackIndex].cues.length > 0);
  else syncLyricVisibility();
  if (coverStart) moveCover(coverStart, open);
}

camera.addEventListener("click", (event) => setOpen(demo.dataset.open !== "true", event.detail === 0));
demo.addEventListener("keydown", (event) => {
  if (event.key !== "Escape" || demo.dataset.open !== "true") return;
  camera.focus();
  setOpen(false, true);
});
demo.addEventListener("pointerenter", (event) => {
  if (event.pointerType !== "mouse") return;
  clearTimeout(hoverTimer);
  if (demo.dataset.open !== "false") return;
  demo.removeAttribute("data-instant");
  demo.setAttribute("data-peek", "");
  hoverTimer = setTimeout(() => setOpen(true, false, true), hoverOpenDelay);
});
demo.addEventListener("pointerleave", (event) => {
  if (event.pointerType !== "mouse" || demo.hasAttribute("data-intro")) return;
  clearTimeout(hoverTimer);
  hoverTimer = setTimeout(() => {
    const keyboardFocus = player.querySelector(":focus-visible") ||
      (!openedFromHover && camera.matches(":focus-visible"));
    if (demo.dataset.open === "true" && openedFromHover && !keyboardFocus) setOpen(false);
    else demo.removeAttribute("data-peek");
  }, hoverLeaveGrace);
});

function toggleAudio() {
  if (audio.paused || audio.ended) playAudio();
  else {
    playbackRequest++;
    audio.pause();
  }
}
transport.addEventListener("click", toggleAudio);
sleeveTransport.addEventListener("click", toggleAudio);
displayTransport.addEventListener("click", toggleAudio);
player.querySelector(".music-tab").addEventListener("click", () => setReading(false));
for (const link of player.querySelectorAll(".notch-toolbar a")) {
  link.addEventListener("click", () => setOpen(false));
}
player.querySelector(".previous").addEventListener("click", () => selectTrack((trackIndex - 1 + tracks.length) % tracks.length));
player.querySelector(".next").addEventListener("click", () => selectTrack((trackIndex + 1) % tracks.length));
lyricsToggle.addEventListener("click", () => setReading(!demo.hasAttribute("data-reading")));
seek.addEventListener("input", () => {
  const position = Number(seek.value);
  if (audio.readyState) audio.currentTime = position;
  else queuedSeek = position;
  syncPosition(position);
});
trackButtons.forEach((button) => button.addEventListener("click", () => {
  selectTrack(tracks.findIndex(({ key }) => key === button.dataset.track));
}));
audio.addEventListener("loadedmetadata", () => {
  if (queuedSeek !== undefined) {
    audio.currentTime = Math.min(queuedSeek, audio.duration);
    queuedSeek = undefined;
  }
  syncPosition();
});
audio.addEventListener("timeupdate", () => syncPosition());
for (const event of ["play", "playing", "pause"]) audio.addEventListener(event, syncPlayback);
audio.addEventListener("ended", () => {
  if (audio.ended) selectTrack((trackIndex + 1) % tracks.length, { autoplay: true });
});

const extras = document.querySelector(".extras");
const steps = [...extras.querySelectorAll("[data-utility]")];
const stage = extras.querySelector(".extras-stage");
const reducedMedia = matchMedia("(prefers-reduced-motion: reduce)");
const phoneLayout = matchMedia("(max-width: 620px)");
const visibleClips = new Set();
const intersectingClips = new Set();
let manualClip;
const featureClips = [];
const clipStarts = new WeakMap();
const clipObserver = "IntersectionObserver" in window ? new IntersectionObserver((entries) => {
  for (const { target, isIntersecting, intersectionRatio } of entries) {
    if (isIntersecting) intersectingClips.add(target);
    else intersectingClips.delete(target);
    if (isIntersecting && intersectionRatio >= .35) visibleClips.add(target);
    else visibleClips.delete(target);
  }
  updateClips();
}, { threshold: [0, .35] }) : null;

function nearestInlineClip() {
  const guide = window.innerHeight * .45;
  let nearest;
  let distance = Infinity;
  for (const figure of visibleClips) {
    if (figure.closest(".extras-stage")) continue;
    if (phoneLayout.matches && !figure.closest("[data-phone-active]")) continue;
    const rect = figure.getBoundingClientRect();
    const gap = Math.abs(rect.top + rect.height / 2 - guide);
    if (gap < distance) {
      nearest = figure;
      distance = gap;
    }
  }
  return nearest;
}

function playFeatureClip(clip, restart) {
  if (!clip.hasAttribute("src")) clip.src = clip.dataset.src;
  else if (restart || clip.ended) clip.currentTime = 0;
  clip.play().catch(() => {});
}

function updateClips() {
  const desktop = extras.hasAttribute("data-scroll-active");
  const inline = desktop || reducedMedia.matches || document.hidden ? null : nearestInlineClip();
  if (manualClip) {
    const manualFigure = manualClip.parentElement;
    const panel = manualClip.closest(".extras-stage > div");
    if (document.hidden || !intersectingClips.has(manualFigure) ||
        (phoneLayout.matches && !manualFigure.closest("[data-phone-active]")) ||
        (desktop ? !panel?.classList.contains("is-active") : panel)) {
      manualFigure.removeAttribute("data-manual");
      manualClip = undefined;
    }
  }
  for (const clip of featureClips) {
    const figure = clip.parentElement;
    const panel = clip.closest(".extras-stage > div");
    const selected = panel ? desktop && panel.classList.contains("is-active") : figure === inline;
    const active = manualClip ? manualClip === clip :
      selected && !reducedMedia.matches && visibleClips.has(figure) && !document.hidden;
    if (active === clip.hasAttribute("data-active")) continue;
    clip.toggleAttribute("data-active", active);
    clearTimeout(clipStarts.get(clip));
    if (active && clip !== manualClip) {
      delete figure.dataset.frame;
      clipStarts.set(clip, setTimeout(() => playFeatureClip(clip, true), 160));
    } else if (!active) {
      clip.pause();
    }
  }
}

function observeClips(root) {
  if (!clipObserver) return;
  for (const clip of root.querySelectorAll("video[data-src]")) {
    const figure = clip.parentElement;
    const cue = figure.querySelector(".clip-cue");
    const button = cue.querySelector("button");
    const fill = cue.querySelector(".clip-progress i");
    const name = steps.find(step => step.dataset.utility === figure.closest("[data-utility]").dataset.utility)
      .querySelector("h3").textContent;
    cue.hidden = false;
    featureClips.push(clip);
    clip.muted = true;

    function renderCue() {
      const state = clip.ended ? "Replay" : clip.paused ? "Play" : "Pause";
      cue.dataset.state = state.toLowerCase();
      figure.toggleAttribute("data-clip-playing", state === "Pause");
      button.setAttribute("aria-label", `${state} ${name} clip`);
      fill.style.transform = `scaleX(${clip.duration ? clip.currentTime / clip.duration : 0})`;
    }
    for (const event of ["playing", "pause", "ended", "timeupdate", "emptied"]) {
      clip.addEventListener(event, renderCue);
    }
    clip.addEventListener("playing", () => {
      if (clip.hasAttribute("data-active")) figure.dataset.frame = "";
      else clip.pause();
    });
    button.addEventListener("click", () => {
      manualClip?.parentElement.removeAttribute("data-manual");
      manualClip = clip;
      figure.setAttribute("data-manual", "");
      clearTimeout(clipStarts.get(clip));
      updateClips();
      if (clip.paused || clip.ended) playFeatureClip(clip, false);
      else clip.pause();
    });
    renderCue();
    clipObserver.observe(figure);
  }
}

observeClips(extras);
let clipScrollFrame;
window.addEventListener("scroll", () => {
  if (clipScrollFrame || extras.hasAttribute("data-scroll-active") || visibleClips.size < 2) return;
  clipScrollFrame = requestAnimationFrame(() => {
    clipScrollFrame = undefined;
    updateClips();
  });
}, { passive: true });
function syncPageMotion() {
  if (reducedMedia.matches && coverFlight) {
    coverFlight.cancel();
    coverFlight = undefined;
    demo.removeAttribute("data-cover-flight");
  }
  updateClips();
  syncPlaybackMotion();
}
if ("IntersectionObserver" in window) {
  new IntersectionObserver(([entry]) => {
    playerVisible = entry.isIntersecting;
    syncPlaybackMotion();
  }).observe(display);
}
reducedMedia.addEventListener("change", syncPageMotion);
document.addEventListener("visibilitychange", syncPageMotion);
const desktopStory = matchMedia("(min-width: 920px) and (min-height: 620px) and (prefers-reduced-motion: no-preference)");
let storyObserver;
let guide;
let activeUtility;

function selectUtility(index) {
  if (index === activeUtility) return;
  activeUtility = index;
  steps.forEach((step, i) => step.classList.toggle("is-active", i === index));
  const previewHadFocus = stage.contains(document.activeElement);
  [...stage.children].forEach((panel, i) => {
    panel.classList.toggle("is-active", i === index);
    panel.inert = i !== index;
  });
  if (previewHadFocus) stage.children[index]?.querySelector("button").focus({ preventScroll: true });
  updateClips();
}

function positionUtility() {
  const current = steps.findIndex((step) => step.getBoundingClientRect().bottom > guide);
  selectUtility(current === -1 ? steps.length - 1 : current);
}

function setUtilityStory() {
  storyObserver?.disconnect();
  if (!desktopStory.matches || !("IntersectionObserver" in window)) {
    delete extras.dataset.scrollActive;
    updateClips();
    return;
  }
  if (!stage.childElementCount) {
    for (const step of steps) {
      const panel = document.createElement("div");
      panel.dataset.utility = step.dataset.utility;
      panel.inert = true;
      const figure = step.querySelector("figure").cloneNode(true);
      figure.querySelector("img").alt = "";
      delete figure.dataset.frame;
      const clip = figure.querySelector("video");
      clip?.removeAttribute("data-active");
      clip?.removeAttribute("src");
      panel.append(figure);
      stage.append(panel);
    }
    observeClips(stage);
  }
  extras.dataset.scrollActive = "";
  guide = Math.round(window.innerHeight * .41);
  // A narrow band at the preview's center also catches reverse scroll and large wheel steps.
  const marginBottom = window.innerHeight - guide - 4;
  storyObserver = new IntersectionObserver(positionUtility, {
    rootMargin: `-${guide}px 0px -${marginBottom}px 0px`,
  });
  steps.forEach((step) => storyObserver.observe(step));
  updateClips();
}

desktopStory.addEventListener("change", setUtilityStory);
window.addEventListener("resize", setUtilityStory);
setUtilityStory();

function revealSupportLink() {
  const previousSections = { "#more": "extras", "#gatekeeper": "help" };
  const alias = previousSections[location.hash];
  const target = document.getElementById(alias ?? location.hash.slice(1));
  if (target?.matches(".help details, .music-credits")) target.open = true;
  if (alias) target.scrollIntoView();
}

const hero = display.closest(".hero");
const music = sleeve.closest(".music");
const sleeveScreen = sleeve.querySelector(".selector-preview");
const displayRows = [...displayExamples.querySelectorAll("figure")];
let sceneFrame;
let handoffOrigin;

const clamp = value => Math.max(0, Math.min(1, value));
function easeScene(value) {
  const t = clamp(value);
  return t * t * (3 - 2 * t);
}

function mixScene(from, to, progress) {
  return from + (to - from) * progress;
}

function renderScenes() {
  sceneFrame = undefined;
  if (reducedMedia.matches) {
    handoff.hidden = true;
    handoffOrigin = undefined;
    hero.removeAttribute("data-sequence");
    music.removeAttribute("data-sequence");
    return;
  }

  const viewport = window.innerHeight;
  const desktopDisplays = !phoneLayout.matches;
  const playerBounds = player.getBoundingClientRect();
  const to = sleeveNotch.getBoundingClientRect();
  const deckArrival = phoneLayout.matches
    ? easeScene((viewport * .94 - sleeveScreen.getBoundingClientRect().top) / (viewport * .24))
    : 1;
  const toolsArrival = easeScene((viewport * .98 - extras.getBoundingClientRect().top) / (viewport * .38));
  const displayArrivals = displayRows.map((row, index) => {
    const stagger = desktopDisplays ? index * 28 : 0;
    return easeScene((viewport * .98 - row.getBoundingClientRect().top - stagger) / (viewport * .34));
  });
  const start = Math.max(16, scrollY + playerBounds.top - viewport * .19);
  const end = scrollY + to.top - viewport * .73;
  const progress = end > start ? clamp((scrollY - start) / (end - start)) : Number(scrollY > start);
  const moving = !phoneLayout.matches && progress > 0 && progress < 1;
  if (moving) handoffOrigin ??= demo.dataset.open === "true" ? player : camera;
  else handoffOrigin = undefined;
  const from = handoffOrigin === camera ? camera.getBoundingClientRect() : playerBounds;
  const release = easeScene(progress / .08);

  hero.toggleAttribute("data-sequence", moving);
  music.toggleAttribute("data-sequence", moving);
  hero.style.setProperty("--scene-zoom", easeScene(progress / .77));
  music.style.setProperty("--scene-light", Math.sin((phoneLayout.matches ? deckArrival : progress) * Math.PI));
  sleeveScreen.style.setProperty("--deck-arrival", deckArrival);
  music.style.setProperty("--music-entry", easeScene(progress / .72));
  music.style.setProperty("--tools-entry", toolsArrival);
  if (music.dataset.theme !== display.dataset.theme) music.dataset.theme = display.dataset.theme;
  extras.style.setProperty("--arrival", toolsArrival);
  displayRows.forEach((row, index) => row.style.setProperty("--display-arrival", displayArrivals[index]));
  handoff.hidden = !moving;
  hero.style.setProperty("--notch-screen", moving ? 1 - release : 1);
  sleeveNotch.style.setProperty("--notch-dock", moving ? easeScene((progress - .91) / .09) : 1);
  if (!moving) return;

  const middle = .49;
  const outward = progress <= middle;
  const t = outward
    ? easeScene((progress - .08) / (middle - .08))
    : easeScene((progress - middle) / (1 - middle));
  const phone = window.innerWidth < 981;
  const minWidth = Math.min(window.innerWidth - 44, phone ? 340 : 464);
  const middleWidth = Math.max(from.width, minWidth);
  const mobileSeam = phone
    ? Math.min(hero.getBoundingClientRect().bottom + 10, to.top - 108, viewport * .62)
    : 0;
  const mid = {
    left: (phone ? window.innerWidth / 2 : to.left + to.width / 2) - middleWidth / 2,
    top: phone ? Math.max(viewport * .39, mobileSeam) : viewport * .46,
    width: middleWidth,
    height: phone ? 102 : 128,
  };
  const first = outward ? from : mid;
  const last = outward ? mid : to;
  const left = mixScene(first.left, last.left, t);
  const top = mixScene(first.top, last.top, t);
  handoff.style.transform = `translate3d(${left}px,${top}px,0)`;
  handoff.style.width = `${mixScene(first.width, last.width, t)}px`;
  handoff.style.height = `${mixScene(first.height, last.height, t)}px`;
  handoff.style.setProperty("--handoff-radius", `${22 * Math.sin(Math.PI * progress)}px`);
  handoff.style.setProperty("--handoff-alpha", release * (1 - easeScene((progress - .91) / .09)));
  handoff.style.setProperty("--handoff-detail", easeScene(progress / .22) * (1 - easeScene((progress - .67) / .23)));
  handoff.style.setProperty("--handoff-art", `${mixScene(outward ? Math.min(70, from.height * .45) : 68, outward ? 68 : 36, t)}px`);
  if (handoff.dataset.theme !== display.dataset.theme) {
    handoff.dataset.theme = display.dataset.theme;
    handoffTitle.textContent = tracks[trackIndex].title;
  }
}

function queueScenes() {
  if (!sceneFrame) sceneFrame = requestAnimationFrame(renderScenes);
}

handoffPlay.addEventListener("click", toggleAudio);
window.addEventListener("scroll", queueScenes, { passive: true });
window.addEventListener("resize", queueScenes);
window.addEventListener("pageshow", queueScenes);
reducedMedia.addEventListener("change", queueScenes);
if ("MutationObserver" in window) {
  const sceneState = new MutationObserver(queueScenes);
  sceneState.observe(demo, { attributes: true, attributeFilter: ["data-open", "data-cover-flight"] });
  sceneState.observe(display, { attributes: true, attributeFilter: ["data-theme"] });
}
document.fonts?.ready.then(queueScenes);
queueScenes();

const siteHeader = document.querySelector(".site-header");
const chapterLinks = [...siteHeader.querySelectorAll("nav a")];
const navSections = chapterLinks.map(link => document.querySelector(link.hash));
const pageClose = document.querySelector(".page-close");
let headerFrame;

function setEdgeOpen(open) {
  edgeToggle.setAttribute("aria-expanded", String(open));
  edgeToggle.setAttribute("aria-label", open ? "Collapse now playing" : "Expand now playing");
  edgeControls.hidden = !open;
}

edgeToggle.addEventListener("click", () => {
  edgePinned = edgeControls.hidden;
  setEdgeOpen(edgePinned);
});
edgePlayer.addEventListener("pointerenter", event => {
  if (event.pointerType === "mouse") setEdgeOpen(true);
});
edgePlayer.addEventListener("pointerleave", () => {
  if (!edgePinned && !edgeControls.contains(document.activeElement)) setEdgeOpen(false);
});
edgePlayer.addEventListener("focusout", event => {
  if (!edgePlayer.contains(event.relatedTarget) && !edgePinned) setEdgeOpen(false);
  queueHeader();
});
edgePlayer.addEventListener("keydown", event => {
  if (event.key !== "Escape") return;
  edgePinned = false;
  edgeToggle.focus();
  setEdgeOpen(false);
});
edgeTransport.addEventListener("click", toggleAudio);
edgePlayer.querySelector(".previous").addEventListener("click", () => selectTrack((trackIndex - 1 + tracks.length) % tracks.length));
edgePlayer.querySelector(".next").addEventListener("click", () => selectTrack((trackIndex + 1) % tracks.length));

for (const screen of displayScreens) {
  const notch = screen.querySelector(".display-hardware");
  const button = screen.querySelector(".display-preview");
  let hoverTimer;

  notch.addEventListener("pointerenter", (event) => {
    if (event.pointerType !== "mouse") return;
    clearTimeout(hoverTimer);
    hoverTimer = setTimeout(() => screen.setAttribute("data-hover-open", ""), hoverOpenDelay);
  });

  notch.addEventListener("pointerleave", () => {
    clearTimeout(hoverTimer);
    hoverTimer = setTimeout(() => screen.removeAttribute("data-hover-open"), hoverLeaveGrace);
  });

  button.addEventListener("click", () => {
    clearTimeout(hoverTimer);
    const open = button.getAttribute("aria-pressed") === "false";
    for (const example of displayScreens) {
      example.removeAttribute("data-hover-open");
      example.querySelector(".display-preview").setAttribute("aria-pressed", String(example === screen && open));
    }
  });
}

saveLyric.addEventListener("click", () => {
  const line = lyric.textContent;
  if (!line) return;
  const { key, title, artist } = tracks[trackIndex];
  trayCard.dataset.theme = key;
  trayCard.querySelector("blockquote").textContent = line;
  trayCard.querySelector("small").textContent = `${title} — ${artist}`;
  trayCard.hidden = false;
  if (phoneLayout.matches) toolRail.show(trayCard.closest(".utility"));
  const from = saveLyric.getBoundingClientRect();
  const to = trayCard.getBoundingClientRect();
  const visible = to.top >= siteHeader.offsetHeight && to.bottom <= window.innerHeight;
  if (!visible) trayCard.scrollIntoView({ block: "center", behavior: "instant" });
  trayCard.focus({ preventScroll: true });
  saveResult.textContent = "Saved to Tray.";
  if (!reducedMedia.matches) {
    trayCard.getAnimations().forEach(animation => animation.cancel());
    trayCard.animate([
      { opacity: .25, transform: visible ? `translate(${from.left - to.left}px, ${from.top - to.top}px) scale(.72)` : "translateY(-8px) scale(.96)" },
      { opacity: 1, transform: "none" },
    ], { duration: 330, easing: "cubic-bezier(.22,1,.36,1)" });
  }
});

function updateHeader() {
  headerFrame = undefined;
  const current = navSections.findLastIndex(section => section.getBoundingClientRect().top <= window.innerHeight * .3);
  const pastMusic = sleeve.getBoundingClientRect().bottom <= siteHeader.offsetHeight + 22;
  const beforeFooter = pageClose.getBoundingClientRect().top > window.innerHeight * .48;
  const showEdge = edgePlayer.contains(document.activeElement) || (edgeUsed && pastMusic && beforeFooter);
  if (!showEdge && !edgePlayer.hidden) {
    edgePinned = false;
    setEdgeOpen(false);
  }
  edgePlayer.hidden = !showEdge;
  siteHeader.toggleAttribute("data-scrolled", window.scrollY > 56);
  chapterLinks.forEach((link, index) => {
    if (index === current) link.setAttribute("aria-current", "location");
    else link.removeAttribute("aria-current");
  });
}

function queueHeader() {
  if (headerFrame === undefined) headerFrame = requestAnimationFrame(updateHeader);
}
window.addEventListener("scroll", queueHeader, { passive: true });
window.addEventListener("resize", queueHeader);
updateHeader();

document.documentElement.classList.add("js");
const toolRail = setupPhoneRail(document.querySelector("#tool-examples"), document.querySelector("#tool-selectors"), updateClips);
setupPhoneRail(displayExamples, document.querySelector("#display-selectors"));

function setupPhoneRail(rail, selectors, onChange) {
  const panels = [...rail.children];
  const controls = [...selectors.querySelectorAll("button")];
  let frame;
  let active;

  function setCurrent(current) {
    if (current === active) return;
    active = current;
    panels.forEach((panel, index) => {
      const selected = index === current;
      panel.toggleAttribute("data-phone-active", selected);
      if (!selected && panel.contains(document.activeElement)) controls[current].focus({ preventScroll: true });
      panel.inert = !selected;
      controls[index].setAttribute("aria-pressed", String(selected));
    });
    onChange?.();
  }

  function readScroll() {
    frame = undefined;
    if (!phoneLayout.matches) return;
    const left = rail.getBoundingClientRect().left;
    const index = panels.findIndex(panel => panel.getBoundingClientRect().right > left + rail.clientWidth / 2);
    if (index >= 0) setCurrent(index);
  }

  function show(panel, smooth = false) {
    if (!phoneLayout.matches) return;
    rail.scrollTo({
      left: rail.scrollLeft + panel.getBoundingClientRect().left - rail.getBoundingClientRect().left,
      behavior: smooth && !reducedMedia.matches ? "smooth" : "instant",
    });
    if (!smooth || reducedMedia.matches) setCurrent(panels.indexOf(panel));
  }

  function resize() {
    if (phoneLayout.matches) readScroll();
    else {
      active = undefined;
      panels.forEach(panel => {
        panel.removeAttribute("data-phone-active");
        panel.inert = false;
      });
    }
  }

  controls.forEach((control, index) => {
    const panel = panels[index];
    panel.id ||= `${rail.id}-${index + 1}`;
    control.setAttribute("aria-controls", panel.id);
    control.addEventListener("click", event => show(panel, event.detail > 0));
  });
  rail.addEventListener("scroll", () => {
    if (frame === undefined) frame = requestAnimationFrame(readScroll);
  }, { passive: true });
  phoneLayout.addEventListener("change", resize);
  resize();
  return { show };
}

function revealChapterLink() {
  revealSupportLink();
  const target = document.getElementById(location.hash.slice(1));
  if (target?.matches(".extras-items > .utility")) toolRail.show(target);
}

window.addEventListener("hashchange", revealChapterLink);
revealChapterLink();
edgeName.textContent = tracks[trackIndex].title;
syncPosition(0);
