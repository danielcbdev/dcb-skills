// browser.mjs STEPS OUT
//
// Runs the JSON list of steps in the file STEPS in a new headless browser and writes images and
// log.jsonl to the folder OUT. The browser is an installed one of the Chromium family, driven by
// the DevTools protocol without packages. It reaches 127.0.0.1 and nothing else, and neither its
// process nor its profile survives the call. Table of steps: USAGE, below.
//
// Stdout: step.<i>=ok or step.<i>=error <text>; eval.<i>=<JSON>; text.<i>=<line> for each visible
// line; console=<text> for each page error. A step inside a record has the number <i>.<j>, and only
// its values are printed. Stderr: notes on what a step met without failing.
// Exit: 0 done; 1 a step failed, and the ones after it did not run; 2 usage; 3 no Node 22 or no
// browser. DCB_TEST_BROWSER names the browser when it is not in its usual place.
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const USAGE = `usage: browser.mjs STEPS OUT
STEPS is a file with a JSON list. Each item is one of:
  {"open": "http://127.0.0.1:<port>/"}
  {"size": [1440, 900], "touch": true}          touch is optional: behaves as a phone
  {"reduced": true}  {"scripts": false}         scripts counts from the next load
  {"scroll": 900, "ms": 400}                    wheel, up to that position of the page
  {"click": "<css>", "times": 1, "every": 100}  pointer, or a tap after "touch"
  {"key": "Tab"}  {"back": true}  {"reload": true}  {"wait": 500}
  {"text": true}  {"eval": "<expression>"}
  {"shot": "<name>", "full": true}              full is optional: the whole page
  {"record": "<name>", "steps": [], "ms": 1000}`;
const STEPS = ['open', 'size', 'reduced', 'scripts', 'scroll', 'click', 'key', 'back', 'reload', 'wait', 'text', 'eval', 'shot', 'record'];
const OPTIONS = { size: ['touch'], scroll: ['ms'], click: ['times', 'every'], shot: ['full'], record: ['steps', 'ms'] };
const KEYS = {
  Tab: [9], Enter: [13, '\r'], Escape: [27], Space: [32, ' ', ' '], Backspace: [8], Delete: [46],
  ArrowLeft: [37], ArrowUp: [38], ArrowRight: [39], ArrowDown: [40],
  PageUp: [33], PageDown: [34], End: [35], Home: [36],
};
const SIGNALS = { SIGHUP: 129, SIGINT: 130, SIGTERM: 143 };
const LOAD_MS = 15000;
const ANSWER_MS = 30000;
const SHEET_FRAMES = 30;

const sleep = (ms) => new Promise((done) => setTimeout(done, ms));
const oneLine = (text) => String(text).replace(/\s+/g, ' ').trim();
const say = (line) => process.stdout.write(`${line}\n`);

class Stop extends Error {
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}

function check(condition, message) {
  if (!condition) throw new Error(message);
}

async function until(condition, ms) {
  const end = Date.now() + ms;
  while (!condition()) {
    if (Date.now() > end) return false;
    await sleep(10);
  }
  return true;
}

// --- The browser process -------------------------------------------------------------------------

const PLACES = {
  darwin: ['Google Chrome', 'Chromium', 'Microsoft Edge', 'Brave Browser']
    .map((name) => `/Applications/${name}.app/Contents/MacOS/${name}`),
  linux: ['google-chrome', 'google-chrome-stable', 'chromium', 'chromium-browser', 'microsoft-edge', 'brave-browser'],
  win32: [process.env.ProgramFiles, process.env['ProgramFiles(x86)']].filter(Boolean)
    .flatMap((dir) => [`${dir}\\Google\\Chrome\\Application\\chrome.exe`, `${dir}\\Microsoft\\Edge\\Application\\msedge.exe`]),
};

// A path as it is, or a name looked up in PATH.
function program(name) {
  const files = /[\\/]/.test(name)
    ? [name]
    : (process.env.PATH ?? '').split(path.delimiter).filter(Boolean).map((dir) => path.join(dir, name));
  return files.find((file) => fs.statSync(file, { throwIfNoEntry: false })?.isFile());
}

function findBrowser() {
  const named = process.env.DCB_TEST_BROWSER;
  const places = named ? [named] : PLACES[process.platform] ?? PLACES.linux;
  const found = places.map(program).find(Boolean);
  if (found) return found;
  throw new Stop(3, named
    ? `DCB_TEST_BROWSER names no program: ${named}`
    : `no browser found (${places.join(', ')}). Set DCB_TEST_BROWSER to a Chromium-family browser`);
}

const browser = { child: null, folder: null, stopping: null };

// Where the folder of this call goes. The browser keeps a Unix socket in it, whose path has at most
// 107 bytes on Linux, 64 of them for names under this one. macOS starts with a longer path.
function temporary() {
  const usual = os.tmpdir();
  return process.platform === 'linux' && Buffer.byteLength(usual) > 42 ? '/tmp' : usual;
}

async function startBrowser() {
  const file = findBrowser();
  // Profile and temporary files in one folder: the browser does not delete all of its own files.
  browser.folder = fs.mkdtempSync(path.join(temporary(), 'dcb-browser-'));
  const profile = path.join(browser.folder, 'profile');
  let errors = '';
  // Its own process group, so that nothing of it is left behind.
  browser.child = spawn(file, [
    '--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`,
    '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1', '--no-proxy-server',
    '--disable-background-networking', '--disable-component-update', '--disable-sync', '--disable-extensions',
    '--no-first-run', '--no-default-browser-check', '--use-mock-keychain', '--password-store=basic',
    '--enable-unsafe-swiftshader', '--force-color-profile=srgb', '--hide-scrollbars', '--mute-audio',
    '--window-size=1440,900', ...(process.getuid?.() === 0 ? ['--no-sandbox'] : []), 'about:blank',
  ], {
    stdio: ['ignore', 'ignore', 'pipe'],
    detached: process.platform !== 'win32',
    // On macOS Chromium reads only the second one.
    env: { ...process.env, TMPDIR: browser.folder, MAC_CHROMIUM_TMPDIR: browser.folder },
  });
  let ended = false;
  browser.child.on('error', (error) => { ended = true; errors += error.message; });
  browser.child.on('exit', () => { ended = true; });
  browser.child.stderr.on('data', (data) => { errors = (errors + data).slice(-2000); });
  const portFile = path.join(profile, 'DevToolsActivePort');
  const port = () => fs.existsSync(portFile) && /^(\d+)\n./.exec(fs.readFileSync(portFile, 'utf8'))?.[1];
  await until(() => ended || port(), ANSWER_MS);
  if (ended || !port()) throw new Stop(3, `the browser did not start: ${file}\n${errors}`);
  return `127.0.0.1:${port()}`;
}

function groupAlive() {
  try {
    process.kill(-browser.child.pid, 0);
    return true;
  } catch {
    return false;
  }
}

// Ends the browser and deletes its folder, once, whoever asks.
function stopBrowser() {
  browser.stopping ??= (async () => {
    const { child, folder } = browser;
    if (child?.pid) {
      const windows = process.platform === 'win32';
      const alive = windows ? () => child.exitCode === null && !child.signalCode : groupAlive;
      child.kill('SIGTERM');
      if (!(await until(() => !alive(), 3000))) {
        if (windows) child.kill('SIGKILL');
        else process.kill(-child.pid, 'SIGKILL');
        await until(() => !alive(), 3000);
      }
    }
    if (folder) fs.rmSync(folder, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 });
  })();
  return browser.stopping;
}

// --- The DevTools protocol -----------------------------------------------------------------------

async function connect(address, onEvent = () => {}) {
  const socket = new WebSocket(address);
  const waiting = new Map();
  let last = 0;
  await new Promise((done, fail) => {
    socket.onopen = done;
    socket.onerror = () => fail(new Error('cannot talk to the browser'));
  });
  const settle = (id) => {
    const call = waiting.get(id);
    waiting.delete(id);
    clearTimeout(call.timer);
    return call;
  };
  socket.onmessage = ({ data }) => {
    const { id, method, params, result, error } = JSON.parse(data);
    if (!id) onEvent(method, params);
    else if (!waiting.has(id)) return;
    else if (error) settle(id).fail(new Error(error.message));
    else settle(id).done(result);
  };
  socket.onclose = () => [...waiting.keys()].forEach((id) => settle(id).fail(new Error('the browser closed')));
  const send = (method, params = {}) => new Promise((done, fail) => {
    last += 1;
    const id = last;
    const late = `no answer in ${ANSWER_MS / 1000} s (${method}): the page is busy, or a promise never ends`;
    waiting.set(id, { done, fail, timer: setTimeout(() => settle(id).fail(new Error(late)), ANSWER_MS) });
    socket.send(JSON.stringify({ id, method, params }));
  });
  return { send, close: () => socket.close() };
}

// --- Functions that run inside the page ----------------------------------------------------------

// The text a person can see: nothing hidden, not even by opacity; one line for each block.
function visibleText() {
  const up = (from, inner) => {
    let element = from;
    while (element.parentElement && inner.test(getComputedStyle(element).display)) element = element.parentElement;
    return element;
  };
  const lines = [''];
  let line;
  let box;
  const nodes = document.createTreeWalker(document.body ?? document, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT);
  for (let node = nodes.nextNode(); node; node = nodes.nextNode()) {
    if (node.nodeName === 'BR') lines.push('');
    if (node.nodeType !== Node.TEXT_NODE) continue;
    const parent = node.parentElement;
    if (!parent.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
    const newBox = up(parent, /^(inline|contents)$/);
    const newLine = up(parent, /^(inline.*|contents|table-cell)$/);
    if (newLine !== line) lines.push('');
    else if (newBox !== box) lines[lines.length - 1] += ' ';
    line = newLine;
    box = newBox;
    lines[lines.length - 1] += node.data;
  }
  return lines.map((text) => text.replace(/\s+/g, ' ').trim()).filter(Boolean);
}

function locate(selector) {
  const element = document.querySelector(selector);
  if (!element) return null;
  const { left, top, width, height } = element.getBoundingClientRect();
  const x = left + width / 2;
  const y = top + height / 2;
  const inside = x >= 0 && y >= 0 && x < innerWidth && y < innerHeight;
  const hit = inside ? document.elementFromPoint(x, y) : null;
  const name = hit && `<${hit.localName}${hit.id && `#${hit.id}`}${[...hit.classList].map((c) => `.${c}`).join('')}>`;
  return { x, y, inside, shown: width > 0 && height > 0, cover: hit && !element.contains(hit) ? name : null };
}

function scrollState() {
  const { scrollHeight } = document.scrollingElement ?? document.documentElement;
  return { y: scrollY, max: Math.max(0, scrollHeight - innerHeight), width: innerWidth, height: innerHeight };
}

// --- The page under test. Each step is a method with its name ------------------------------------

class Page {
  constructor(host, out) {
    this.host = host;
    this.out = out;
    this.touch = false;
    this.scriptsOff = false;
    this.scheduled = false;
    this.loading = false;
    this.frames = null;
    this.notes = [];
    this.names = new Set();
  }

  async start() {
    let target;
    const end = Date.now() + ANSWER_MS;
    while (!target && Date.now() < end) {
      const targets = await (await fetch(`http://${this.host}/json`)).json();
      target = targets.find(({ type }) => type === 'page');
      if (!target) await sleep(20);
    }
    check(target, 'the browser has no page');
    this.main = target.id;
    ({ send: this.send } = await connect(target.webSocketDebuggerUrl, (method, params) => this.event(method, params)));
    for (const domain of ['Page', 'Runtime', 'Log']) await this.send(`${domain}.enable`);
    await this.send('Browser.setDownloadBehavior', { behavior: 'deny' });
    await this.send('Emulation.setFocusEmulationEnabled', { enabled: true });
    await this.size({ size: [1440, 900] });
    await this.reduced({ reduced: false }); // the setting of the machine does not count
  }

  event(method, params) {
    if (params.frameId === this.main) {
      if (method === 'Page.frameScheduledNavigation' && params.delay < 1) this.scheduled = true;
      if (method === 'Page.frameClearedScheduledNavigation') this.scheduled = false;
      if (method === 'Page.frameStartedLoading') this.loading = true;
      if (method === 'Page.frameStoppedLoading') this.loading = false;
    }
    if (method === 'Page.screencastFrame') {
      this.frames?.push({ at: params.metadata.timestamp, data: params.data });
      this.send('Page.screencastFrameAck', { sessionId: params.sessionId }).catch(() => {});
    } else if (method === 'Page.javascriptDialogOpening') {
      this.error(`the page opened a dialog: ${params.message}`);
      this.send('Page.handleJavaScriptDialog', { accept: true }).catch(() => {});
    } else if (method === 'Runtime.exceptionThrown') {
      const { exception, text, url = '', lineNumber } = params.exceptionDetails;
      this.error(`${exception?.description ?? text} (${url}:${lineNumber + 1})`);
    } else if (method === 'Runtime.consoleAPICalled' && params.type === 'error') {
      this.error(params.args.map((arg) => arg.value ?? arg.description ?? arg.type).join(' '));
    } else if (method === 'Log.entryAdded' && params.entry.level === 'error') {
      const { text, url = '' } = params.entry;
      // The browser asks for the icon by itself.
      if (!url.endsWith('/favicon.ico')) this.error(`${text} ${url}`);
    }
  }

  error(text) {
    say(`console=${oneLine(text)}`);
    this.log({ console: oneLine(text) });
  }

  log(entry) {
    fs.appendFileSync(path.join(this.out, 'log.jsonl'), `${JSON.stringify({ time: new Date().toISOString(), ...entry })}\n`);
  }

  async settle() {
    const ready = await until(() => !this.loading && !this.scheduled, LOAD_MS);
    check(ready, `the page did not finish loading in ${LOAD_MS / 1000} s`);
  }

  // Starts a load and waits for its end.
  async load(method, params) {
    this.loading = true;
    const { errorText } = await this.send(method, params);
    if (errorText) this.loading = false;
    check(!errorText, `${errorText}: is the server of this address running?`);
    await this.settle();
  }

  async value(expression) {
    const { result, exceptionDetails } = await this.send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
    if (exceptionDetails) {
      const { exception, text } = exceptionDetails;
      throw new Error(exception?.description ?? exception?.value ?? text);
    }
    return result.unserializableValue ?? result.value ?? null;
  }

  inPage(run, ...args) {
    return this.value(`(${run})(...${JSON.stringify(args)})`);
  }

  // Runs one step and writes its line in the log. Throws when it fails.
  async run(step, id) {
    const outer = this.notes;
    this.notes = [];
    const entry = { step: id, do: step };
    try {
      const names = Object.keys(step ?? {});
      const kinds = names.filter((name) => STEPS.includes(name));
      check(kinds.length === 1, `not a step: ${JSON.stringify(step)}. Use one of: ${STEPS.join(', ')}`);
      const [kind] = kinds;
      const options = OPTIONS[kind] ?? [];
      const extra = names.find((name) => name !== kind && !options.includes(name));
      check(!extra, `"${kind}" does not take "${extra}", only: ${options.join(', ') || 'nothing more'}`);
      await this.settle();
      Object.assign(entry, await this[kind](step, id));
      entry.result = 'ok';
    } catch (error) {
      entry.result = `error ${oneLine(error.message)}`;
      throw error;
    } finally {
      this.notes.forEach((text) => process.stderr.write(`note: step ${id}: ${text}\n`));
      this.log(this.notes.length > 0 ? { ...entry, notes: this.notes } : entry);
      this.notes = outer;
    }
  }

  async open({ open }) {
    check(/^http:\/\/127\.0\.0\.1:\d+([/?#]|$)/.test(open), `only http://127.0.0.1:<port>/ can be opened, not ${open}`);
    await this.send('Emulation.setScriptExecutionDisabled', { value: this.scriptsOff });
    await this.load('Page.navigate', { url: open });
  }

  async reload({ reload }) {
    check(reload === true, '"reload" takes true');
    await this.send('Emulation.setScriptExecutionDisabled', { value: this.scriptsOff });
    await this.load('Page.reload');
  }

  async back({ back }) {
    check(back === true, '"back" takes true');
    const { currentIndex, entries } = await this.send('Page.getNavigationHistory');
    // The first entry is the empty page every call starts from.
    check(currentIndex > 1, 'there is no page to go back to: "open" one and follow a link before "back"');
    await this.load('Page.navigateToHistoryEntry', { entryId: entries[currentIndex - 1].id });
  }

  async size({ size, touch = false }) {
    const good = Array.isArray(size) && size.length === 2 && size.every((n) => Number.isInteger(n) && n > 0 && n <= 10000);
    check(good, '"size" takes [width, height] in pixels');
    check(typeof touch === 'boolean', '"touch" takes true or false');
    const [width, height] = size;
    this.touch = touch;
    await this.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: touch });
    await this.send('Emulation.setTouchEmulationEnabled', { enabled: touch, maxTouchPoints: touch ? 5 : 1 });
  }

  async reduced({ reduced }) {
    check(typeof reduced === 'boolean', '"reduced" takes true or false');
    const value = reduced ? 'reduce' : 'no-preference';
    await this.send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-reduced-motion', value }] });
  }

  async scripts({ scripts }) {
    check(typeof scripts === 'boolean', '"scripts" takes true or false');
    this.scriptsOff = !scripts;
  }

  async wheel(deltaY, { width, height }) {
    const middle = { x: Math.floor(width / 2), y: Math.floor(height / 2) };
    await this.send('Input.dispatchMouseEvent', { type: 'mouseWheel', ...middle, deltaX: 0, deltaY });
  }

  // Where the page is once it stops moving.
  async rest() {
    let state = await this.inPage(scrollState);
    for (let same = 0; same < 3;) {
      await sleep(30);
      const next = await this.inPage(scrollState);
      same = next.y === state.y ? same + 1 : 0;
      state = next;
    }
    return state;
  }

  async scroll({ scroll, ms = 400 }) {
    check(Number.isFinite(scroll) && scroll >= 0, '"scroll" takes a position in pixels from the top of the page');
    check(Number.isFinite(ms) && ms >= 0, '"ms" takes a number of milliseconds');
    const from = await this.inPage(scrollState);
    const way = Math.min(scroll, from.max) - from.y;
    const start = Date.now();
    let sent = 0;
    for (let part = 0; part < 1 && Math.abs(way) >= 1;) {
      part = ms === 0 ? 1 : Math.min(1, (Date.now() - start) / ms);
      const delta = Math.round(way * part) - sent;
      if (delta !== 0) await this.wheel(delta, from);
      sent += delta;
      if (part < 1) await sleep(12);
    }
    // What is left: the page may snap, or may have become longer meanwhile.
    let now = await this.rest();
    const left = () => Math.min(scroll, now.max) - now.y;
    for (let tries = 0, before = null; tries < 5 && Math.abs(left()) > 1 && now.y !== before; tries += 1) {
      before = now.y;
      await this.wheel(Math.round(left()), now);
      now = await this.rest();
    }
    check(Math.abs(left()) <= 1 || now.y !== from.y,
      `the wheel did not move the page: it is at ${now.y} and its end is at ${now.max}. Something under the pointer takes the wheel`);
    if (Math.abs(scroll - now.y) > 1) this.notes.push(`the page is at ${now.y}, not at ${scroll}; its end is at ${now.max}`);
    return { y: now.y };
  }

  async click({ click, times = 1, every = 100 }) {
    check(typeof click === 'string' && click !== '', '"click" takes a CSS selector');
    check(Number.isInteger(times) && times > 0, '"times" takes a whole number');
    check(Number.isFinite(every) && every >= 0, '"every" takes a number of milliseconds');
    let place = await this.inPage(locate, click);
    check(place, `no element matches ${click}`);
    check(place.shown, `${click} has no size on the screen: it is hidden, or not open yet`);
    if (!place.inside) {
      const { y, height } = await this.inPage(scrollState);
      await this.scroll({ scroll: Math.max(0, Math.round(y + place.y - height / 2)), ms: 200 });
      place = await this.inPage(locate, click);
      check(place?.inside, `${click} is outside the window and the wheel does not bring it in`);
    }
    if (place.cover) this.notes.push(`${place.cover} is over the center of ${click} and gets the click`);
    // Like a person who clicks fast, all the clicks go to the place where the first one went.
    const { x, y } = place;
    const start = Date.now();
    for (let n = 1; n <= times; n += 1) {
      await sleep(Math.max(0, start + (n - 1) * every - Date.now()));
      if (this.touch) {
        await this.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] });
        await this.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
      } else {
        const mouse = { x, y, button: 'left', clickCount: every < 500 ? n : 1 };
        await this.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
        await this.send('Input.dispatchMouseEvent', { ...mouse, type: 'mousePressed' });
        await this.send('Input.dispatchMouseEvent', { ...mouse, type: 'mouseReleased' });
      }
    }
  }

  async key({ key }) {
    const [, shift, name = ''] = /^(Shift\+)?(.+)$/.exec(key) ?? [];
    const letter = name.length === 1;
    check(letter || Object.hasOwn(KEYS, name),
      `unknown key ${JSON.stringify(key)}. Use one character or: ${Object.keys(KEYS).join(', ')}, with "Shift+" before it if needed`);
    const [code, text, value = name] = letter ? [name.toUpperCase().charCodeAt(0), name] : KEYS[name];
    const event = { key: value, code: letter ? undefined : name, windowsVirtualKeyCode: code, modifiers: shift ? 8 : 0 };
    await this.send('Input.dispatchKeyEvent', { ...event, type: text ? 'keyDown' : 'rawKeyDown', text });
    await this.send('Input.dispatchKeyEvent', { ...event, type: 'keyUp' });
  }

  async wait({ wait }) {
    check(Number.isFinite(wait) && wait >= 0, '"wait" takes a number of milliseconds');
    await sleep(wait);
  }

  async text(step, id) {
    const value = await this.inPage(visibleText);
    value.forEach((line) => say(`text.${id}=${line}`));
    return { value };
  }

  async eval({ eval: expression }, id) {
    check(typeof expression === 'string', '"eval" takes an expression as text');
    const value = await this.value(expression);
    say(`eval.${id}=${JSON.stringify(value)}`);
    return { value };
  }

  // The path of an image. A name is used once in a run, so no image replaces another one.
  file(name) {
    check(typeof name === 'string' && /^[a-z0-9-]+$/.test(name), `a name has only a-z, 0-9 and "-", not ${JSON.stringify(name)}`);
    check(!this.names.has(name), `the name "${name}" was already used in this run`);
    this.names.add(name);
    return path.join(this.out, name);
  }

  async shot({ shot, full = false }) {
    const file = this.file(shot);
    let clip;
    if (full) {
      const { cssContentSize: { width, height } } = await this.send('Page.getLayoutMetrics');
      clip = { x: 0, y: 0, width, height, scale: Math.min(1, 16000 / height) };
    }
    const { data } = await this.send('Page.captureScreenshot', { format: 'jpeg', quality: 80, captureBeyondViewport: full, clip });
    fs.writeFileSync(`${file}.jpg`, data, 'base64');
  }

  async record({ record, steps = [], ms = 0 }, id) {
    const file = this.file(record);
    check(Array.isArray(steps) && steps.every((step) => !step?.record), '"steps" takes a list of steps, without another "record"');
    check(Number.isFinite(ms) && ms >= 0, '"ms" takes a number of milliseconds');
    // Frames of an earlier run with this name do not mix with the new ones.
    const old = new RegExp(`^${record}-(\\d{3,}|sheet)\\.jpg$`);
    fs.readdirSync(this.out).filter((name) => old.test(name)).forEach((name) => fs.unlinkSync(path.join(this.out, name)));

    this.frames = [];
    await this.send('Page.startScreencast', { format: 'jpeg', quality: 80 });
    await until(() => this.frames.length > 0, 1000);
    const start = Date.now() / 1000;
    let failure;
    try {
      for (const [i, step] of steps.entries()) {
        await this.run(step, `${id}.${i + 1}`).catch((error) => {
          throw new Error(`in its step ${i + 1}: ${error.message}`);
        });
      }
      await sleep(ms);
    } catch (error) {
      failure = error;
    }
    await this.send('Page.stopScreencast');
    const seen = this.frames;
    this.frames = null;
    if (seen.length === 0) seen.push({ at: start, ...(await this.send('Page.captureScreenshot', { format: 'jpeg', quality: 80 })) });
    // Of what came before the steps only the last frame counts: the state they start from.
    const kept = seen.slice(Math.max(0, seen.findLastIndex(({ at }) => at <= start)));
    const digits = Math.max(3, String(kept.length - 1).length);
    const frames = kept.map(({ at, data }, i) => (
      { number: String(i).padStart(digits, '0'), ms: Math.max(0, Math.round((at - start) * 1000)), data }));
    frames.forEach(({ number, data }) => fs.writeFileSync(`${file}-${number}.jpg`, data, 'base64'));
    fs.writeFileSync(`${file}-sheet.jpg`, await this.sheet(frames), 'base64');
    if (failure) throw failure;
    return { frames: frames.length, last: `${frames.at(-1).ms} ms` };
  }

  // Up to 30 frames in one image, evenly spread, each with its number and its time. It is drawn in
  // another tab in the background, so the page under test is not disturbed.
  async sheet(frames) {
    const count = Math.min(SHEET_FRAMES, frames.length);
    const chosen = Array.from({ length: count }, (_, i) => frames[Math.round((i * (frames.length - 1)) / Math.max(1, count - 1))]);
    const { width, height } = await this.inPage(scrollState);
    // The number of columns that brings the sheet nearest to the shape of a screen.
    const shape = (columns) => Math.abs(Math.log((columns * width) / (Math.ceil(count / columns) * height) / 1.4));
    const columns = chosen.map((_, i) => i + 1).reduce((best, n) => (shape(n) < shape(best) ? n : best));
    const cell = Math.min(width, Math.floor(2000 / columns) - 8);
    const css = `body{margin:4px;display:grid;grid-template-columns:repeat(${columns},${cell}px);gap:8px;background:#fff}`
      + `figure{margin:0}img{display:block;width:100%;aspect-ratio:${width}/${height};object-fit:contain;background:#888}`
      + 'figcaption{font:bold 20px/26px sans-serif;color:#000;white-space:nowrap}';
    const html = chosen.map(({ number, ms, data }) => (
      `<figure><figcaption>${number} · ${ms} ms</figcaption><img src="data:image/jpeg;base64,${data}"></figure>`)).join('');
    const { targetId } = await this.send('Target.createTarget', { url: 'about:blank', background: true });
    const { send, close } = await connect(`ws://${this.host}/devtools/page/${targetId}`);
    try {
      const { result } = await send('Runtime.evaluate', {
        expression: `document.head.innerHTML = ${JSON.stringify(`<style>${css}</style>`)};
          document.body.innerHTML = ${JSON.stringify(html)};
          Promise.all([...document.images].map((image) => image.complete || new Promise((done, fail) => {
            image.onload = done;
            image.onerror = fail;
          }))).then(() => document.body.offsetHeight + 8)`,
        awaitPromise: true,
        returnByValue: true,
      });
      check(result.value > 0, 'the sheet could not be drawn');
      await send('Emulation.setDeviceMetricsOverride', {
        width: columns * (cell + 8), height: result.value, deviceScaleFactor: 1, mobile: false,
      });
      return (await send('Page.captureScreenshot', { format: 'jpeg', quality: 85 })).data;
    } finally {
      close();
      await this.send('Target.closeTarget', { targetId }).catch(() => {});
    }
  }
}

// --- The command ---------------------------------------------------------------------------------

function readSteps(args) {
  if (args.length !== 2) throw new Stop(2, `STEPS and OUT are needed\n${USAGE}`);
  let steps;
  try {
    steps = JSON.parse(fs.readFileSync(args[0], 'utf8'));
  } catch (error) {
    throw new Stop(2, `cannot read STEPS as JSON: ${error.message}\n${USAGE}`);
  }
  if (!Array.isArray(steps)) throw new Stop(2, `STEPS must hold a JSON list\n${USAGE}`);
  try {
    fs.mkdirSync(args[1], { recursive: true });
  } catch (error) {
    throw new Stop(2, `cannot create OUT: ${error.message}`);
  }
  return steps;
}

async function main(args) {
  const steps = readSteps(args);
  if (Number(process.versions.node.split('.')[0]) < 22) throw new Stop(3, `Node 22 or later is needed, this is ${process.version}`);
  const page = new Page(await startBrowser(), args[1]);
  await page.start();
  for (const [i, step] of steps.entries()) {
    try {
      await page.run(step, String(i + 1));
    } catch (error) {
      say(`step.${i + 1}=error ${oneLine(error.message)}`);
      return 1;
    }
    say(`step.${i + 1}=ok`);
  }
  return 0;
}

for (const [signal, code] of Object.entries(SIGNALS)) {
  process.on(signal, () => stopBrowser().finally(() => process.exit(code)));
}
// A reader that stops early, such as head, must not end the run before the browser is closed.
process.stdout.on('error', () => {});

try {
  process.exitCode = await main(process.argv.slice(2));
} catch (error) {
  process.stderr.write(`browser: ${error.message}\n`);
  process.exitCode = error instanceof Stop ? error.code : 1;
}
await stopBrowser();
