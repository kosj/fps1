// 웹 빌드가 다른 브라우저 엔진에서도 뜨고 소리가 나는지 본다: Chromium, Firefox, WebKit(사파리의 엔진).
// phone_check.mjs는 크롬만 다루므로, 여기서는 세 엔진을 같은 방법으로 다루는 Playwright를 쓴다.
//
//   npm install --no-save playwright && npx playwright install --with-deps firefox webkit
//   python3 tests/web/pages_server.py build/site 8125 &
//   node tests/web/engine_check.mjs http://127.0.0.1:8125/fps1/ build/live [chromium|firefox|webkit]...
//
// 확인하는 것: WebGL2가 있고, 맵을 받아 봇 경기가 시작되고(콘솔의 "map: "), 오류가 없고(브라우저가 버린 그리기도
// 오류다. 데스크톱에는 없는 규칙이라 웹에서만 해 그림자가 통째로 사라진 적이 있다), 화면에 무언가 그려지고,
// 소리의 길(game/audio/mixer.gd가 브라우저의 필터를 끼운 것)이 이어져 있고, 스피커로 소리가 나간다.
// 엔진이 설치되지 않았거나 그 엔진에 WebGL2가 없으면(그래픽 없는 기계의 WebKit이 그럴 수 있다) SKIP이라고 적고
// 넘어간다. REQUIRE=firefox,webkit을 주면 그 엔진은 건너뛰지 못한다.
// CHROME=/경로/chrome은 설치된 크롬을 쓴다. PLAYWRIGHT=/경로/node_modules/playwright-core는 다른 데 둔 것을 쓴다.
import { writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';

const [base, out, ...asked] = process.argv.slice(2);
const names = asked.length ? asked : ['chromium', 'firefox', 'webkit'];
const required = (process.env.REQUIRE ?? '').split(',').filter(Boolean);
const patience = Number(process.env.WAIT ?? 240000);
const map = process.env.MAP ?? 'harbor';
// 작은 화면: 그래픽 카드가 없는 기계는 그림을 CPU로 칠한다.
const SIZE = { width: 422, height: 238 };

function load() {
  const require = createRequire(resolve('package.json'));
  for (const place of [process.env.PLAYWRIGHT, 'playwright', 'playwright-core']) {
    try { if (place) return require(place); } catch {}
  }
  return null;
}

// 페이지보다 먼저 돈다: 이어진 노드를 모두 적고, 스피커로 가는 소리를 옆에서 잰다.
// 게임의 mixer.gd는 이 위에 자기 connect를 덮는다. 그래서 게임이 끼운 필터도 여기에 적힌다.
// 엔진은 새 버스를 Master에 이었다가 끊고 제 갈 곳에 다시 잇는다: 끊은 것은 지운다.
function listen() {
  const joins = (window.audioJoins = []);
  const connect = AudioNode.prototype.connect;
  AudioNode.prototype.connect = function (to, ...rest) {
    joins.push([this, to]);
    if (to instanceof AudioDestinationNode && !(this instanceof AnalyserNode)) {
      window.audioTap ??= to.context.createAnalyser();
      connect.call(this, window.audioTap);
    }
    return connect.call(this, to, ...rest);
  };
  const disconnect = AudioNode.prototype.disconnect;
  AudioNode.prototype.disconnect = function (...what) {
    const to = what[0] instanceof AudioNode ? what[0] : null;
    for (let at = joins.length - 1; at >= 0; at--) {
      if (joins[at][0] === this && (!to || joins[at][1] === to)) joins.splice(at, 1);
    }
    return disconnect.apply(this, what);
  };
}

// 버스의 길: Field → 저역 통과 → Effects, 그리고 Master로 가는 것은 모두 압축기 → 이득 → Master 하나로 모인다.
function readRoute() {
  const joins = window.audioJoins;
  const from = (node) => joins.filter((join) => join[0] === node).map((join) => join[1]);
  const into = (node) => joins.filter((join) => join[1] === node).map((join) => join[0]);
  const all = (kind) => [...new Set(joins.flat().filter((node) => node instanceof kind))];
  const low = all(BiquadFilterNode);
  const squash = all(DynamicsCompressorNode);
  const problems = [];
  if (!window.fps1Audio) problems.push('the game did not set up its filters');
  if (low.length !== 1) problems.push(`${low.length} low-pass filters`);
  if (squash.length !== 1) problems.push(`${squash.length} compressors`);
  if (problems.length) return { problems };
  if (into(low[0]).length !== 1 || from(low[0]).length !== 1) problems.push('the low-pass is not in one line');
  // Effects, Voice, Music가 압축기로 들어가고, 하나의 이득을 거쳐 Master로 나간다.
  if (into(squash[0]).length !== 3) problems.push(`${into(squash[0]).length} buses into the compressor, not 3`);
  const back = from(squash[0]);
  const master = back.length === 1 ? from(back[0]) : [];
  if (master.length !== 1) problems.push('the compressor does not lead to one bus');
  else if (into(master[0]).some((node) => node !== back[0] && !(node instanceof AudioBufferSourceNode)
    && into(node).length && from(node).length && into(squash[0]).includes(node))) {
    problems.push('a bus reaches the master around the compressor');
  }
  // 저역 통과가 끝까지 이어지는지: Field의 소리가 압축기에 닿아야 한다.
  let reach = new Set([low[0]]);
  for (let step = 0; step < 12; step++) for (const node of [...reach]) for (const to of from(node)) reach.add(to);
  if (!reach.has(squash[0])) problems.push('the world does not reach the compressor');
  if (![...reach].some((node) => node instanceof AudioDestinationNode)) problems.push('the world does not reach the speakers');
  return { problems, state: low[0].context.state, rate: low[0].context.sampleRate };
}

// 스피커로 나가는 소리의 가장 큰 값.
function readLevel() {
  if (!window.audioTap) return 0;
  const wave = new Float32Array(window.audioTap.fftSize);
  window.audioTap.getFloatTimeDomainData(wave);
  return wave.reduce((most, value) => Math.max(most, Math.abs(value)), 0);
}

const sleep = (ms) => new Promise((done) => setTimeout(done, ms));

async function check(playwright, name) {
  // HEADED=1: 창을 띄운다(xvfb-run 아래에서). 화면 없는 Firefox에는 WebGL2가 없고, 화면 없는 WebKit의 창은 초점을 얻지 못한다.
  const options = { headless: process.env.HEADED !== '1' };
  if (name === 'chromium') {
    options.args = ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'];
    if (process.env.CHROME) options.executablePath = process.env.CHROME;
  }
  // 그래픽 카드가 없는 기계에서도 소프트웨어로 WebGL을 그린다.
  if (name === 'firefox') options.firefoxUserPrefs = { 'webgl.force-enabled': true, 'webgl.disabled': false,
    'webgl.disable-fail-if-major-performance-caveat': true, 'media.autoplay.default': 0 };
  let browser;
  try { browser = await playwright[name].launch(options); } catch (error) {
    return { skip: `not installed or does not start (${String(error).split('\n')[0]})` };
  }
  const logs = [];
  try {
    const page = await browser.newPage({ viewport: SIZE });
    // 그림을 CPU로 칠하는 기계에서는 한 장을 찍는 데도 오래 걸린다.
    page.setDefaultTimeout(patience);
    page.on('console', (line) => logs.push(line.text()));
    page.on('pageerror', (error) => logs.push('EXCEPTION ' + error));
    await page.addInitScript(listen);
    const gl = await page.evaluate(() => {
      const made = document.createElement('canvas').getContext('webgl2');
      return made ? made.getParameter(made.VERSION) : '';
    });
    if (!gl) return { skip: 'this engine has no WebGL2 on this machine' };
    await page.goto(`${base}?map=${map}&bots=5`);
    const said = (text) => logs.some((line) => line.includes(text));
    const until = Date.now() + patience;
    while (!said('mode: ') && Date.now() < until) await sleep(1000);
    if (!said('map: ') || !said('mode: ')) return { fail: 'the match did not start', logs };
    // 브라우저는 사람이 누르기 전에는 소리를 내지 않는다.
    let loudest = 0;
    while (Date.now() < until && loudest < 0.001) {
      await page.mouse.click(SIZE.width / 2, SIZE.height / 2);
      await sleep(500);
      loudest = Math.max(loudest, await page.evaluate(readLevel));
    }
    // 사파리는 소리를 스스로 끊기도 한다("interrupted": 전화, 다른 탭, 초점 없는 창). 엔진은 다음 누름에서 다시 켠다.
    let route = await page.evaluate(readRoute);
    const again = Date.now() + 30000;
    while (route.state !== 'running' && Date.now() < again) {
      await page.mouse.click(SIZE.width / 2, SIZE.height / 2);
      await sleep(250);
      route = await page.evaluate(readRoute);
    }
    const picture = await page.screenshot({ path: `${out}/engine_${name}.png` });
    // 화면 없는 WebKit의 창은 초점을 얻지 못해 마우스 잠금을 거절한다. 게임은 잠기지 않은 채로 이어지므로 오류로 세지 않는다.
    const errors = logs.filter((line) => /EXCEPTION|SCRIPT ERROR|asset pack .* is missing|Failed loading resource/.test(line)
      && !/Pointer lock requires the window to have focus/.test(line));
    // 버린 그리기: 크롬은 GL_INVALID_OPERATION, 사파리는 INVALID_OPERATION, 파이어폭스는 "WebGL warning: draw...".
    const dropped = logs.filter((line) => /INVALID_(OPERATION|FRAMEBUFFER|ENUM|VALUE)|WebGL warning: draw/.test(line));
    if (dropped.length) errors.push(`${dropped.length} drawing errors, first: ${dropped[0].slice(0, 200)}`);
    const problems = [...route.problems, ...errors];
    if (route.state !== 'running') problems.push(`the audio is ${route.state}`);
    if (loudest < 0.001) problems.push('no sound reaches the speakers');
    // 한 가지 색으로 찬 그림은 몇 kB밖에 되지 않는다.
    if (picture.length < 15000) problems.push(`the picture is blank (${picture.length} bytes)`);
    const facts = `${gl}, ${route.rate} Hz, peak ${loudest.toFixed(3)}, picture ${Math.round(picture.length / 1024)} kB`;
    return problems.length ? { fail: problems.join('; ') + ' | ' + facts, logs } : { facts };
  } finally {
    writeFileSync(`${out}/engine_${name}.log`, logs.join('\n'));
    await browser.close();
  }
}

const playwright = load();
let failed = false;
for (const name of names) {
  let result = playwright ? null : { skip: 'playwright is not installed' };
  try { result ??= await check(playwright, name); } catch (error) { result = { fail: String(error) }; }
  if (result.skip && required.includes(name)) result = { fail: result.skip };
  if (result.fail) {
    failed = true;
    console.log(`FAIL ${name}: ${result.fail}`);
    for (const line of (result.logs ?? []).slice(-15)) console.log('  ' + line.slice(0, 200));
  } else {
    console.log(result.skip ? `SKIP ${name}: ${result.skip}` : `ok   ${name}: ${result.facts}`);
  }
}
process.exit(failed ? 1 : 0);
