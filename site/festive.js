// Christmas, from 1 December to 6 January: the notch as a little snow globe. Snow in three
// depths that moves aside for the pointer, glass-bulb garlands, a drawn sleigh with a
// golden trail, and a present to open. One requestAnimationFrame drives every scene, and
// only while one is on screen; reduced motion draws a still scene instead.
(() => {
  if (document.documentElement.dataset.season !== "christmas") return;

  const reduced = matchMedia("(prefers-reduced-motion: reduce)");
  const bulbColors = ["#ff4f7b", "#5fd38d", "#ffd27a", "#6fa8ff", "#ff7a45"];
  const random = (min, max) => min + Math.random() * (max - min);

  // Pre-drawn sprites, so each frame is only drawImage calls
  function sprite(size, paint) {
    const canvas = document.createElement("canvas");
    canvas.width = canvas.height = size;
    paint(canvas.getContext("2d"), size / 2);
    return canvas;
  }
  function radial(context, half, stops) {
    const gradient = context.createRadialGradient(half, half, 0, half, half, half);
    for (const [at, color] of stops) gradient.addColorStop(at, color);
    context.fillStyle = gradient;
    context.fillRect(0, 0, half * 2, half * 2);
  }
  const flakeSprite = sprite(32, (c, h) => radial(c, h, [[0, "#fff"], [.42, "rgba(255,255,255,.9)"], [1, "rgba(255,255,255,0)"]]));
  const bokehSprite = sprite(96, (c, h) => radial(c, h, [[0, "rgba(235,242,255,.5)"], [.55, "rgba(235,242,255,.38)"], [.78, "rgba(235,242,255,.14)"], [1, "rgba(235,242,255,0)"]]));
  const sparkSprite = sprite(48, (c, h) => {
    radial(c, h, [[0, "rgba(255,236,170,.95)"], [.25, "rgba(255,210,122,.55)"], [1, "rgba(255,210,122,0)"]]);
    c.strokeStyle = "rgba(255,250,230,.95)";
    c.lineCap = "round";
    c.lineWidth = 1.6;
    c.beginPath();
    c.moveTo(h, 5); c.lineTo(h, h * 2 - 5);
    c.moveTo(5, h); c.lineTo(h * 2 - 5, h);
    c.stroke();
  });

  const layers = {
    far: { radius: [.6, 1.3], speed: [12, 24], alpha: [.35, .6], sway: 6, image: flakeSprite, per: 9000 },
    mid: { radius: [1.4, 2.5], speed: [28, 46], alpha: [.6, .92], sway: 12, image: flakeSprite, per: 22000 },
    near: { radius: [7, 14], speed: [55, 85], alpha: [.12, .24], sway: 18, image: bokehSprite, per: 110000 },
  };

  const scenes = new Set();
  const flights = new Set();
  let frame;
  let last = 0;

  class SnowGlobe {
    constructor(host, canvas, { density = 1 } = {}) {
      this.host = host;
      this.canvas = canvas;
      this.context = canvas.getContext("2d");
      this.density = density;
      this.flakes = [];
      this.particles = [];
      this.visible = false;
      this.width = 0;
      this.height = 0;
      scenes.add(this);
      new ResizeObserver(() => this.resize()).observe(canvas);
      new IntersectionObserver(([entry]) => {
        this.visible = entry.isIntersecting;
        wake();
      }).observe(host);
      host.addEventListener("pointermove", (event) => {
        const bounds = canvas.getBoundingClientRect();
        this.pointer = { x: event.clientX - bounds.left, y: event.clientY - bounds.top };
      }, { passive: true });
      host.addEventListener("pointerleave", () => { this.pointer = undefined; });
    }

    get running() { return this.visible && !document.hidden && !reduced.matches; }

    resize() {
      const ratio = Math.min(2, devicePixelRatio || 1);
      const { clientWidth: width, clientHeight: height } = this.canvas;
      if (!width || !height) return;
      const grew = width * height > this.width * this.height * 1.2;
      this.width = width;
      this.height = height;
      this.canvas.width = Math.round(width * ratio);
      this.canvas.height = Math.round(height * ratio);
      this.context.setTransform(ratio, 0, 0, ratio, 0, 0);
      if (!this.flakes.length || grew) this.seed();
      this.draw(performance.now() / 1000);
    }

    seed() {
      this.flakes = [];
      const area = this.width * this.height * this.density;
      for (const [name, layer] of Object.entries(layers)) {
        const count = Math.max(name === "near" ? 3 : 8, Math.round(area / layer.per));
        for (let i = 0; i < count; i++) this.flakes.push(this.flake(layer, random(0, this.height)));
      }
    }

    flake(layer, y, extra = false) {
      return {
        layer, extra, y,
        x: random(0, this.width),
        radius: random(...layer.radius),
        speed: random(...layer.speed),
        alpha: random(...layer.alpha),
        phase: random(0, Math.PI * 2),
        wobble: random(.4, 1.1),
        vx: 0,
        vy: 0,
      };
    }

    // A flurry: extra flakes from above, gone once they've fallen through
    burst(count = 220) {
      for (let i = 0; i < count; i++) {
        const layer = i % 9 === 0 ? layers.near : i % 2 ? layers.mid : layers.far;
        this.flakes.push(this.flake(layer, random(-this.height * .9, -6), true));
      }
      if (reduced.matches) this.draw(0);
      wake();
    }

    spark(x, y) {
      this.particles.push({ kind: "spark", x: x + random(-4, 4), y: y + random(-4, 4), vx: random(6, 26), vy: random(-6, 14),
        life: 0, span: random(.9, 1.8), size: random(5, 11), phase: random(0, 6) });
    }

    confetti(x, y, count = 140) {
      for (let i = 0; i < count; i++) {
        const angle = random(-Math.PI * .92, -Math.PI * .08);
        const speed = random(160, 420);
        this.particles.push({ kind: "confetti", x, y, vx: Math.cos(angle) * speed, vy: Math.sin(angle) * speed,
          life: 0, span: random(1.8, 2.8), w: random(4, 8), h: random(7, 12), spin: random(-9, 9), turn: random(0, 6),
          flip: random(4, 11), color: bulbColors[i % bulbColors.length] });
      }
      wake();
    }

    step(dt, time) {
      const { width, height, pointer } = this;
      for (let i = this.flakes.length - 1; i >= 0; i--) {
        const f = this.flakes[i];
        if (pointer) {
          const dx = f.x - pointer.x;
          const dy = f.y - pointer.y;
          const distance = Math.hypot(dx, dy);
          if (distance < 120 && distance > .1) {
            const push = (1 - distance / 120) * 900 * (f.layer === layers.far ? .5 : 1);
            f.vx += dx / distance * push * dt;
            f.vy += dy / distance * push * dt * .6;
          }
        }
        f.vx *= 1 - Math.min(1, 2.6 * dt);
        f.vy *= 1 - Math.min(1, 2.6 * dt);
        f.x += (f.vx + Math.sin(time * f.wobble + f.phase) * f.layer.sway) * dt;
        f.y += (f.speed + f.vy) * dt;
        if (f.y - f.radius > height) {
          if (f.extra) { this.flakes.splice(i, 1); continue; }
          f.y = -f.radius;
          f.x = random(0, width);
        }
        if (f.x < -20) f.x += width + 40;
        else if (f.x > width + 20) f.x -= width + 40;
      }
      for (let i = this.particles.length - 1; i >= 0; i--) {
        const p = this.particles[i];
        p.life += dt;
        if (p.life > p.span || p.y > height + 30) { this.particles.splice(i, 1); continue; }
        if (p.kind === "confetti") {
          p.vy += 520 * dt;
          p.vx *= 1 - Math.min(1, 1.4 * dt);
          p.vy *= 1 - Math.min(1, .9 * dt);
          p.turn += p.spin * dt;
        } else {
          p.vy += 10 * dt;
        }
        p.x += p.vx * dt;
        p.y += p.vy * dt;
      }
    }

    draw(time) {
      const c = this.context;
      c.clearRect(0, 0, this.width, this.height);
      for (const f of this.flakes) {
        const size = f.radius * 2;
        c.globalAlpha = f.alpha;
        c.drawImage(f.layer.image, f.x - f.radius, f.y - f.radius, size, size);
      }
      c.globalCompositeOperation = "lighter";
      for (const p of this.particles) {
        if (p.kind !== "spark") continue;
        const fade = 1 - p.life / p.span;
        c.globalAlpha = fade * (.55 + .45 * Math.sin(time * 18 + p.phase));
        const size = p.size * (.6 + .4 * fade);
        c.drawImage(sparkSprite, p.x - size / 2, p.y - size / 2, size, size);
      }
      c.globalCompositeOperation = "source-over";
      for (const p of this.particles) {
        if (p.kind !== "confetti") continue;
        c.globalAlpha = Math.min(1, (p.span - p.life) * 2);
        c.save();
        c.translate(p.x, p.y);
        c.rotate(p.turn);
        c.fillStyle = p.color;
        c.fillRect(-p.w / 2, -p.h / 2, p.w, p.h * Math.abs(Math.cos(p.life * p.flip)));
        c.restore();
      }
      c.globalAlpha = 1;
    }

    get busy() { return this.particles.length > 0 || this.flakes.some(f => f.extra); }
  }

  function tick(now) {
    const dt = Math.min(.05, (now - last) / 1000);
    last = now;
    const time = now / 1000;
    for (const flight of flights) flight.step(now);
    for (const scene of scenes) {
      if (!scene.running) continue;
      scene.step(dt, time);
      scene.draw(time);
    }
    frame = [...scenes].some(scene => scene.running) || flights.size ? requestAnimationFrame(tick) : undefined;
  }
  function wake() {
    if (frame || reduced.matches) return;
    last = performance.now();
    frame = requestAnimationFrame(tick);
  }
  document.addEventListener("visibilitychange", wake);
  reduced.addEventListener("change", () => {
    for (const scene of scenes) scene.draw(0);
    wake();
  });

  // The sleigh: Santa, a sack and two reindeer (Rudolph leading), drawn as one silhouette
  const sleighMarkup = `<svg class="sleigh" viewBox="0 0 250 74" aria-hidden="true">
    <defs><g id="deer">
      <ellipse cx="38" cy="38" rx="17" ry="7.6"/>
      <path d="M23 36q-6-6-6-14l6-1q1 8 7 12z"/>
      <ellipse cx="16.5" cy="20" rx="7" ry="4.4" transform="rotate(-14 16.5 20)"/>
      <ellipse cx="10.5" cy="22.4" rx="3.6" ry="2.7"/>
      <path d="M21 16.4l5-3-.6 4.4z"/>
      <path class="antler" d="M18 15 16 6M16.4 9.4 12 5.4M17.2 11.6 21.4 5.4M21.4 15.4 24.4 7M23.4 10.4 27.6 6.6"/>
      <path class="leg leg-front" d="M27 42 19 49.5 15 48.5M31 43 26 53"/>
      <path class="leg leg-back" d="M48 42 58 48 62 46M52 42 60 52"/>
      <path d="M54.5 34.5l5-3.2-1.6 5.2z"/>
    </g></defs>
    <path class="rein" d="M27 33Q64 27 92 39L134 45M85 39Q112 36 134 45"/>
    <use href="#deer"/>
    <circle class="rudolph" cx="7.4" cy="22.6" r="2.4"/>
    <use href="#deer" x="58" y="5"/>
    <path class="runner" d="M215 63H142q-14 0-14-10 0-6 6-6 4 0 4 4M150 63v-8M198 63v-8"/>
    <path d="M139 55q-4-14 7-21h50q8-12 16-10-3 10-7 31z"/>
    <path class="trim" d="M142 45h61"/>
    <path class="sack" d="M178 35q-2-17 11-19 13 2 11 19z"/>
    <path class="suit" d="M157 35q-2-15 9-18 11 3 9 18z"/>
    <path class="suit" d="M160 25 147 31" />
    <circle class="face" cx="165.5" cy="14.2" r="5"/>
    <path class="beard" d="M160.4 15.4q5 9 10.2 0z"/>
    <path class="suit" d="M160.2 11.4q6-9.6 16.4-5.2l-5.4 5z"/>
    <circle class="face" cx="177.4" cy="6" r="2.1"/>
  </svg>`;

  let sleighCount = 0;
  function fly(scene, layer, { top = .3, arc = .18, duration = 7000 } = {}) {
    if (reduced.matches || !scene.visible) return;
    const id = `deer-${++sleighCount}`;
    layer.insertAdjacentHTML("beforeend", sleighMarkup.replaceAll("deer\"", `${id}"`));
    const sleigh = layer.lastElementChild;
    const start = performance.now();
    const sleighWidth = sleigh.getBoundingClientRect().width;
    const sleighHeight = sleighWidth * 74 / 250;
    const flight = {
      step(now) {
        const progress = (now - start) / duration;
        if (progress >= 1) {
          sleigh.remove();
          flights.delete(flight);
          return;
        }
        const { width, height } = scene;
        const x = width + 30 - (width + sleighWidth + 60) * progress;
        const y = height * top - Math.sin(Math.PI * progress) * height * arc;
        const tilt = 7 * Math.cos(Math.PI * progress);
        sleigh.style.transform = `translate3d(${x}px, ${y}px, 0) rotate(${tilt}deg)`;
        // The trail streams from the back of the sleigh
        scene.spark(x + sleighWidth * .9, y + sleighHeight * .74);
        if (Math.random() < .6) scene.spark(x + sleighWidth * .78, y + sleighHeight * .8);
      },
    };
    flights.add(flight);
    wake();
  }

  // Garlands: a wire hanging in swags, with glass bulbs that glow in a chase
  function bulb(x, y, angle, index, size) {
    const color = bulbColors[index % bulbColors.length];
    return `<i class="bulb" style="left:${x};top:${y}px;--r:${angle.toFixed(1)}deg;--c:${color};--i:${index};--bw:${size}px"></i>`;
  }

  function hangGarland(element, { swags, sag, per, size }) {
    const width = element.clientWidth;
    if (!width) return;
    const span = width / swags;
    let wire = "";
    let bulbs = "";
    let index = 0;
    for (let s = 0; s < swags; s++) {
      const left = s * span;
      wire += `M${left} 2Q${left + span / 2} ${2 + sag * 2} ${left + span} 2`;
      for (let k = 0; k < per; k++) {
        const t = (k + .5) / per;
        const x = left + span * t;
        const y = 2 + 4 * sag * t * (1 - t);
        const slope = Math.atan2(4 * sag * (1 - 2 * t), span) * 180 / Math.PI;
        bulbs += bulb(`${x}px`, y, slope * .6, index++, size);
      }
    }
    element.innerHTML = `<svg class="garland-wire" width="${width}" height="${sag + 8}" viewBox="0 0 ${width} ${sag + 8}"><path d="${wire}"/></svg>${bulbs}`;
  }

  // Under a notch the wire follows the notch's width, so it's laid out in percent
  function notchGarland(element, { per = 5, sag = 7, size = 5 } = {}) {
    let bulbs = "";
    let index = 0;
    for (let s = 0; s < 2; s++) {
      for (let k = 0; k < per; k++) {
        if (s === 1 && k === per - 1 && per > 4) continue;
        const t = (k + .5) / per;
        const y = 1 + 4 * sag * t * (1 - t);
        bulbs += bulb(`${s * 50 + t * 50}%`, y, 28 * (1 - 2 * t), index++, size);
      }
    }
    element.innerHTML = `<svg class="garland-wire" viewBox="0 0 100 ${sag + 6}" preserveAspectRatio="none"><path d="M0 1Q25 ${1 + sag * 2} 50 1Q75 ${1 + sag * 2} 100 1" vector-effect="non-scaling-stroke"/></svg>${bulbs}`;
  }

  const countdown = christmasCountdown();
  const treeMarkup = document.querySelector(".xmas-tree").outerHTML;

  // Hero: a winter night around the MacBook
  const hero = document.querySelector(".hero");
  hero.insertAdjacentHTML("afterbegin", `<div class="winter-sky" aria-hidden="true"><div class="winter-moon"></div><div class="winter-flight"></div><canvas class="winter-snow"></canvas></div>`);
  hero.insertAdjacentHTML("beforeend", `<div class="garland garland--hero" aria-hidden="true"></div>`);
  const heroScene = new SnowGlobe(hero, hero.querySelector(".winter-snow"));
  const heroFlight = hero.querySelector(".winter-flight");
  const heroGarland = hero.querySelector(".garland--hero");
  const layoutHeroGarland = () => {
    const width = heroGarland.clientWidth;
    const swags = Math.max(2, Math.round(width / 250));
    hangGarland(heroGarland, { swags, sag: width < 620 ? 20 : 30, per: width < 620 ? 4 : 5, size: width < 620 ? 8 : 10 });
  };
  new ResizeObserver(layoutHeroGarland).observe(heroGarland);

  // The hero's notch: lights under it, a tree and the days to Christmas in its wings
  camera.insertAdjacentHTML("beforeend", `<span class="xmas-wing">${treeMarkup}<span class="xmas-count">${countdown.wing}</span></span><span class="garland garland--notch"></span>`);
  notchGarland(camera.querySelector(".garland--notch"), { per: 5, sag: 6, size: 4.5 });

  // Music: the showcase notch gets lights too, which quicken while a carol plays
  const preview = document.querySelector(".selector-preview");
  const showcase = preview.querySelector(".selector-notch");
  preview.insertAdjacentHTML("beforeend", `<span class="garland garland--notch garland--showcase"></span>`);
  const showcaseGarland = preview.querySelector(".garland--showcase");
  notchGarland(showcaseGarland, { per: 4, sag: 9, size: 7 });
  const placeShowcase = () => {
    Object.assign(showcaseGarland.style, {
      left: `${showcase.offsetLeft + showcase.offsetWidth * .06}px`,
      width: `${showcase.offsetWidth * .88}px`,
      top: `${showcase.offsetTop + showcase.offsetHeight - 1}px`,
    });
  };
  new ResizeObserver(placeShowcase).observe(showcase);

  // Christmas strip: the same moments as the app, on demand
  const strip = document.querySelector(".xmas-stage");
  const stripScene = new SnowGlobe(strip, strip.querySelector(".winter-snow"), { density: 1.3 });
  const stripFlight = strip.querySelector(".winter-flight");
  strip.querySelector(".xmas-count").textContent = countdown.wing;
  notchGarland(strip.querySelector(".garland--notch"), { per: 5, sag: 8, size: 6.5 });
  const gift = strip.querySelector(".xmas-gift");
  let peekTimer;
  let giftTimer;

  function openPresent() {
    if (strip.dataset.gift) return;
    clearTimeout(peekTimer);
    clearTimeout(giftTimer);
    if (reduced.matches) {
      strip.dataset.gift = "open";
      strip.dataset.peek = "";
    } else {
      strip.dataset.gift = "wobble";
      giftTimer = setTimeout(() => {
        strip.dataset.gift = "open";
        const giftBounds = gift.getBoundingClientRect();
        const stage = strip.getBoundingClientRect();
        stripScene.confetti(giftBounds.left - stage.left + giftBounds.width / 2, giftBounds.top - stage.top + giftBounds.height * .3);
        strip.dataset.peek = "";
      }, 620);
    }
    peekTimer = setTimeout(() => delete strip.dataset.peek, 5200);
    giftTimer = setTimeout(() => delete strip.dataset.gift, 7000);
  }

  for (const button of document.querySelectorAll("[data-xmas]")) {
    button.addEventListener("click", () => {
      const action = button.dataset.xmas;
      if (action === "snow") stripScene.burst();
      else if (action === "sleigh") fly(stripScene, stripFlight, { top: .5, arc: .26, duration: 5200 });
      else openPresent();
    });
  }

  // Santa crosses the hero now and then, and the strip's sky once when it comes into view
  setTimeout(() => fly(heroScene, heroFlight), 2400);
  setInterval(() => fly(heroScene, heroFlight), 22000);
  let stripVisited = false;
  new IntersectionObserver(([entry]) => {
    if (!entry.isIntersecting || stripVisited) return;
    stripVisited = true;
    setTimeout(() => fly(stripScene, stripFlight, { top: .5, arc: .26, duration: 5200 }), 900);
  }, { threshold: .5 }).observe(strip);
})();
