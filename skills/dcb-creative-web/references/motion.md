# Motion

Start from the passage that the idea asks for and then find its family here, never the other way round. A family is not a look: the material, the edge and the speed of the movement come from the client. Techniques go from simple to complex. Take the first one that gives the effect.

In every passage:

- The picture depends on the position or on the state asked for, never on the path. Scroll up and it goes back. A reload and a turn of the phone leave the visitor at the same point of it.
- The states between two scenes are scenes too. Decide what is seen and read at a quarter, at half and at three quarters.
- The action comes at once. The animation follows it and never holds it.
- Reduced motion has no travel, growth or parallax: a change at once or a short fade, to a complete end state.

## Families

### A surface that takes over
Says that the state of everything changes. Born from something that spreads, covers, is wiped, dries or lights up.
- **Fits** one change that matters, between two scenes of different light. **Avoid** it as the joint of every section.
- **Techniques:** `clip-path` on the next scene; a mask with the edge of the real material; canvas or WebGL when the edge has to flow.
- **Phone:** the edge moves along the scroll. **Reduced motion:** a short fade. **Cost:** a mask over the whole screen is painted again in every frame. **Check:** text on both sides of the edge at half way; no strip of the old scene at the end.

### Entering through a detail
Goes from the whole to the inside. Born from a door, a lens, a cut, a window.
- **Fits** a change of scale or of place. **Avoid** it when the image has no pixels for the last size.
- **Techniques:** scale, with the origin on the opening; an opening that grows with `clip-path` over the next scene; video or 3D.
- **Phone:** a crop with the opening in the middle, and less scale. **Reduced motion:** a fade between the two framings. **Cost:** a large image and its memory. **Check:** the moment when one scene becomes the other has the same light and edges.

### An element that travels
Says that this is the same thing, seen again. Born from a product, a tool or a part that goes from hand to hand.
- **Fits** a thing with two roles, such as in a list and alone. **Avoid** a path over text that is being read.
- **Techniques:** a transform measured from one place to the other; the view transitions of the browser, with a cut where they do not exist; one canvas over both scenes.
- **Phone:** a shorter path. **Reduced motion:** it is already in the new place. **Cost:** low, one layer. **Check:** never two copies on the screen, and never none; the layer behind it comes and goes with the same number; where the focus goes.

### Assembling and taking apart
Shows how it is made and what it holds. Born from layers, parts, a recipe, a plan.
- **Fits** something whose value cannot be seen from outside. **Avoid** it when you would have to invent the parts.
- **Techniques:** one transform for each layer; an SVG drawn piece by piece; a sequence of images or a 3D model.
- **Phone:** fewer pieces, along the height. **Reduced motion:** the open view, still, with its labels. **Cost:** number of layers, weight of the sequence. **Check:** no gap when closed; each label stays with its part at every size.

### Following the scroll
The visitor drives the time. Born from a route, a day, a process with an order.
- **Fits** an order that matters. **Avoid** it before what the visitor came for, and when it is many screens long.
- **Techniques:** CSS scroll-driven animation, with the finished state where it does not exist; a sticky stage; a sequence of images on a canvas.
- **Phone:** a shorter stage, in `svh`, which the bar of the browser does not change. **Reduced motion:** the steps one below the other. **Cost:** one read and one write in each frame. **Check:** the same position reached from above, from below, by reload at every size and by link; the phone turned in the middle.

### Text
The voice of the place. Born from how it is written, stamped, sewn or printed there.
- **Fits** one short line. **Avoid** it in paragraphs, in contacts and in the names of actions.
- **Techniques:** opacity and transform by line or word; an axis of a variable font; a mask or an SVG path.
- **Phone:** the lines break elsewhere, so do not fix them. **Reduced motion:** the text is there from the start. **Cost:** many small elements. **Check:** a screen reader says one sentence; zoom of 200%.

### Small responses
Says "I heard you". Born from the feel of the material: weight, click, spring.
- **Fits** every control. **Avoid** it in what is not a control, because it promises an action.
- **Techniques:** a CSS transition on hover, focus and press; one interruptible number; a spring that follows the pointer.
- **Phone:** the answer is to the touch. **Reduced motion:** color or outline. **Cost:** almost none. **Check:** the keyboard gets the same answer; many fast clicks.

## Mechanics

What is easy to get wrong, without a look. Adapt the names to the project. They fit together: `byMotionSetting(() => safeStart(section, () => scrollStage(stage, draw)), () => {})`. `progress` and `sameElement` read the setting by themselves and stay outside: inside, a card would not open with reduced motion. A `draw` that only writes a custom property, such as `--p`, leaves the look in the CSS. Run `safeStart` before the first paint, or only on what is still below the window, or the finished page is seen for an instant. When a passage makes the page taller, `root` is `<html>`, and a line of script in `<head>`, not deferred, adds `moving` at once, except with reduced motion, and takes it off on `load` unless `safeStart` has run; the script tag of the page also takes it off with `onerror`. If the height comes later, the browser has already put a reloaded page back in its place, and the visitor lands in another part.

```js
// mechanic: one-progress
// draw(p) paints the whole passage from p alone, 0 to 1. A click only changes the target: go(1), go(0). go(1, 0) also starts over.
function progress(draw, ms = 600) {
  const calm = matchMedia('(prefers-reduced-motion: reduce)');
  let p = 0, target = 0, last = 0, frame = 0;
  const step = (now) => {
    const part = calm.matches ? 1 : Math.max(0, Math.min(now - last, 50)) / ms;
    last = now;
    p = p < target ? Math.min(target, p + part) : Math.max(target, p - part);
    draw(p);
    frame = p === target ? 0 : requestAnimationFrame(step);
  };
  draw(p);
  return (to, from = p) => {
    p = from;
    target = to;
    frame ||= requestAnimationFrame((now) => { last = now; step(now); });
  };
}
```

```js
// mechanic: scroll-stage
// stage: a tall block, such as 300vh, whose first child is sticky and as high as the window.
// overflow-x: hidden on an ancestor stops the sticky child. To cut what is outside, use overflow: clip.
function scrollStage(stage, draw) {
  let frame = 0, p = 0, way = 0;
  const read = () => {
    const before = way, top = () => stage.getBoundingClientRect().top;
    frame = 0;
    way = Math.max(1, stage.offsetHeight - stage.firstElementChild.offsetHeight);
    if (way !== before && p > 0 && p < 1) scrollBy({ top: top() + p * way, behavior: 'instant' }); // turned: same point of the new height
    draw(p = Math.min(1, Math.max(0, -top() / way)));
  };
  const ask = () => { frame ||= requestAnimationFrame(read); };
  const sizes = new ResizeObserver(ask); // also an image that arrives late, above the stage
  sizes.observe(document.body);
  addEventListener('scroll', ask, { passive: true });
  read();
  return () => { cancelAnimationFrame(frame); sizes.disconnect(); removeEventListener('scroll', ask); };
}
```

```js
// mechanic: same-element
// panel: one <dialog> for all the cards, child of <body>, with width, max-width and max-height of its own. fill(card) gives it the
// content and the proportions of that card. What is not the picture, such as a caption, is placed outside its box, or over it and only at the end.
// .away { display: block; position: fixed; inset: 0; margin: auto; z-index: 1; transform-origin: 0 0; }
function sameElement(cards, panel, fill, ms) { // <form method="dialog"> closes it at once, and only its picture goes back
  let card;
  const go = progress((p) => {
    if (!card) return;
    const k = 1 - p * p * (3 - 2 * p), away = panel.open || p > 0;
    panel.style.transform = 'none';
    const a = card.getBoundingClientRect(), b = panel.getBoundingClientRect(); // the page may change size
    panel.style.transform = `translate(${(a.left - b.left) * k}px, ${(a.top - b.top) * k}px) scale(${1 + (a.width / b.width - 1) * k})`;
    panel.classList.toggle('away', away);
    card.style.opacity = away ? 0 : ''; // with visibility it could not have the focus
  }, ms);
  cards.forEach((next) => next.addEventListener('click', () => {
    if (card) card.style.opacity = '';
    panel.inert = false;
    fill(next);
    panel.showModal();
    go(1, next === card ? undefined : 0); // another card starts from its own place
    card = next;
  }));
  panel.addEventListener('close', () => { if (!panel.open) { panel.inert = true; card.focus(); go(0); } });
}
```

```js
// mechanic: sleep
// tick(ms) runs once a frame, with the time since the last one, only while the box is in sight.
function whileSeen(box, tick) {
  let frame = 0, last = 0, seen = false;
  const step = (now) => {
    frame = requestAnimationFrame(step);
    tick(last ? Math.max(0, Math.min(now - last, 50)) : 0);
    last = now;
  };
  const decide = () => {
    cancelAnimationFrame(frame);
    last = 0;
    if (seen && !document.hidden) frame = requestAnimationFrame(step);
  };
  const sight = new IntersectionObserver((all) => { seen = all.at(-1).isIntersecting; decide(); });
  sight.observe(box);
  document.addEventListener('visibilitychange', decide);
  return () => { sight.disconnect(); document.removeEventListener('visibilitychange', decide); cancelAnimationFrame(frame); };
}
```

```js
// mechanic: reduced
// full() starts the moving version, calm() its own still one. Each returns a function that undoes it.
function byMotionSetting(full, calm) {
  const setting = matchMedia('(prefers-reduced-motion: reduce)');
  let undo;
  const choose = () => {
    undo?.();
    undo = setting.matches ? calm() : full();
  };
  choose();
  setting.addEventListener('change', choose);
}
```

```js
// mechanic: safe-start
// HTML and CSS alone show the finished page. What hides, stacks or stretches is written under .moving.
// start() is not async: load first, with the page finished, and call safeStart when everything is there.
function safeStart(root, start) {
  let stop;
  const end = () => { root.classList.remove('moving'); stop?.(); };
  root.started = true; root.classList.add('moving');
  try { stop = start(); } catch (error) { end(); console.error(error); }
  return end;
}
```
