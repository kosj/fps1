// 브라우저(크롬)로 녹음용 웹 빌드를 열고, 스피커로 나가는 소리를 통째로 받아 상황마다 잘라 저장한다.
//   node web_capture.mjs <주소> <저장할 폴더> [CDP 포트]
// AudioContext의 destination 앞에 받아 적는 노드를 끼운다. 게임이 건 필터와 압축기를 모두 지난 소리다.
// 저장: <상황>.f32(스테레오 32비트 실수), rate.txt(표본 빠르기), <상황>.json(capture_scenes.gd의 facts).
import { spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const [url, out, port = '9747'] = process.argv.slice(2);
const LIMIT = 25 * 60 * 1000;
mkdirSync(out, { recursive: true });
const profile = mkdtempSync(join(tmpdir(), 'capture-'));
const chrome = spawn(process.env.CHROME ?? 'google-chrome', ['--headless=new',
  `--remote-debugging-port=${port}`, '--use-gl=angle', '--use-angle=swiftshader',
  '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--no-sandbox',
  '--autoplay-policy=no-user-gesture-required', `--user-data-dir=${profile}`, 'about:blank'],
{ stdio: 'ignore' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const quit = (code) => { chrome.kill(); rmSync(profile, { recursive: true, force: true, maxRetries: 5 }); process.exit(code); };

let page;
for (let i = 0; i < 400 && !page; i++) {
  await sleep(300);
  try {
    page = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === 'page');
  } catch { /* 아직 뜨는 중 */ }
}
if (!page) { console.error('the browser did not start'); quit(1); }
const socket = new WebSocket(page.webSocketDebuggerUrl);
await new Promise((r) => { socket.onopen = r; });
let id = 0;
const waiting = new Map();
const logs = [];
socket.onmessage = (message) => {
  const got = JSON.parse(message.data);
  if (waiting.has(got.id)) { waiting.get(got.id)(got.result ?? got.error); waiting.delete(got.id); }
  if (got.method === 'Runtime.consoleAPICalled') logs.push(got.params.args.map((a) => a.value ?? a.description ?? '').join(' '));
  if (got.method === 'Runtime.exceptionThrown') logs.push('EXCEPTION ' + (got.params.exceptionDetails.exception?.description ?? ''));
};
const send = (method, params = {}) => new Promise((r) => { waiting.set(++id, r); socket.send(JSON.stringify({ id, method, params })); });
const run = async (expression) => (await send('Runtime.evaluate', { expression, returnByValue: true })).result?.value;
await send('Runtime.enable');
await send('Page.enable');
await send('Page.addScriptToEvaluateOnNewDocument', { source: `(() => {
  const real = Object.getOwnPropertyDescriptor(BaseAudioContext.prototype, 'destination');
  const join = AudioNode.prototype.connect, taps = new WeakMap();
  const tap = window.captureTap = { parts: [], marks: [], done: false, error: '' };
  const worklet = 'registerProcessor("tap", class extends AudioWorkletProcessor {' +
    'constructor() { super(); this.b = new Float32Array(8192); this.n = 0; this.at = 0; }' +
    'process(i) { if (this.n === 0) { this.at = currentFrame; }' +
    'const a = i[0][0], b = i[0][1] || a; for (let k = 0; k < 128; k++) {' +
    'this.b[this.n++] = a ? a[k] : 0; this.b[this.n++] = b ? b[k] : 0; }' +
    'if (this.n >= 8192) { this.port.postMessage([this.at, this.b.slice()]); this.n = 0; } return true; } })';
  Object.defineProperty(BaseAudioContext.prototype, 'destination', { configurable: true, get() {
    const end = real.get.call(this);
    if (!(this instanceof AudioContext)) return end;
    if (taps.has(this)) return taps.get(this);
    const gain = this.createGain();
    taps.set(this, gain); join.call(gain, end); tap.context = this;
    this.audioWorklet.addModule(URL.createObjectURL(new Blob([worklet], { type: 'text/javascript' }))).then(() => {
      const node = new AudioWorkletNode(this, 'tap', { numberOfOutputs: 0, channelCount: 2, channelCountMode: 'explicit' });
      node.port.onmessage = (m) => { tap.parts.push(m.data); };
      join.call(gain, node);
    }).catch((e) => { tap.error = String(e); });
    return gain;
  } });
  // 지금 상황이 시작한 뒤로 흐른 녹음의 시간(초).
  window.captureClock = () => tap.context.currentTime - tap.marks.at(-1)[2] / tap.context.sampleRate;
  window.captureMark = (kind, title) => {
    if (kind === 'done') tap.done = true;
    else tap.marks.push([kind, title, Math.round(tap.context.currentTime * tap.context.sampleRate)]);
  };
})()` });
await send('Page.navigate', { url });

// 오래 걸리는 녹음이라 받은 만큼씩 꺼내 온다. 4096표본이 한 조각이고, 조각마다 붙은 번호로 제자리에 놓는다.
const PIECE = 4096;
const chunks = [];
const started = Date.now();
let done = false;
while (!done && Date.now() - started < LIMIT) {
  await sleep(4000);
  done = await run('captureTap.done');
  const part = await run(`(() => { const p = captureTap.parts.splice(0); const f = new Float32Array(p.length * 8192);
    p.forEach((x, i) => f.set(x[1], i * 8192)); const u = new Uint8Array(f.buffer); let s = '';
    for (let k = 0; k < u.length; k += 32768) s += String.fromCharCode.apply(null, u.subarray(k, k + 32768));
    return { at: p.map((x) => x[0]), sound: btoa(s) }; })()`);
  const bytes = Buffer.from(part?.sound ?? '', 'base64');
  part?.at.forEach((at, i) => chunks.push([at, bytes.subarray(i * PIECE * 8, (i + 1) * PIECE * 8)]));
}
// 표본 하나는 두 귀 × 4바이트.
const sound = Buffer.alloc(((chunks.at(-1)?.[0] ?? 0) + PIECE) * 8);
for (const [at, piece] of chunks) piece.copy(sound, at * 8);
const info = JSON.parse(await run(`JSON.stringify({ rate: captureTap.context?.sampleRate ?? 0, error: captureTap.error,
  marks: captureTap.marks, facts: window.captureFacts ?? {}, filters: !!window.fps1Audio })`));
const from = {};
let saved = 0;
for (const [kind, title, frame] of info.marks) {
  if (kind === 'begin') { from[title] = frame; continue; }
  writeFileSync(join(out, `${title}.f32`), sound.subarray(from[title] * 8, frame * 8));
  saved++;
}
for (const [title, facts] of Object.entries(info.facts)) writeFileSync(join(out, `${title}.json`), JSON.stringify(facts));
writeFileSync(join(out, 'rate.txt'), String(info.rate));
console.log(`captured ${saved} scenes at ${info.rate} Hz, game filters ${info.filters ? 'on' : 'MISSING'}${info.error ? ', ' + info.error : ''}`);
for (const line of [...new Set(logs.filter((l) => /ERROR|EXCEPTION/.test(l)))].slice(0, 20)) console.log(line.slice(0, 300));
socket.close();
quit(done && saved > 0 ? 0 : 1);
