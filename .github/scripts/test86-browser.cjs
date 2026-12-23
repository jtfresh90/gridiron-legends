const { chromium, devices } = require('playwright');
const fs = require('node:fs');
const path = require('node:path');

const URL = 'https://jtfresh90.github.io/gridiron-legends/test86/';
const OUT = process.env.TEST_OUTPUT || 'test-results';
fs.mkdirSync(OUT, { recursive: true });

const report = {
  url: URL,
  startedAt: new Date().toISOString(),
  browser: 'Chromium headless / Playwright',
  profile: process.env.TEST_PROFILE || 'desktop',
  consoleErrors: [],
  pageErrors: [],
  failedRequests: [],
  badResponses: [],
  checkpoints: {},
  passed: false
};

function writeReport() {
  report.finishedAt = new Date().toISOString();
  fs.writeFileSync(path.join(OUT, 'test86-browser-report.json'), JSON.stringify(report, null, 2));
}

async function safeScreenshot(page, fileName) {
  try {
    await page.screenshot({ path: path.join(OUT, fileName), timeout: 5000, animations: 'disabled' });
    (report.screenshots || (report.screenshots = [])).push(fileName);
  } catch (error) {
    (report.screenshotWarnings || (report.screenshotWarnings = [])).push(fileName + ': ' + String(error.message || error));
  }
}

async function captureGameCanvas(page, fileName) {
  try {
    const dataUrl = await page.locator('#cv').evaluate(async canvas => {
      await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)));
      const gl = canvas.getContext('webgl2') || canvas.getContext('webgl');
      if (gl) gl.finish();
      return canvas.toDataURL('image/png');
    });
    if (!dataUrl.startsWith('data:image/png;base64,')) throw new Error('Canvas did not return a PNG data URL.');
    fs.writeFileSync(path.join(OUT, fileName), Buffer.from(dataUrl.split(',')[1], 'base64'));
    (report.screenshots || (report.screenshots = [])).push(fileName);
    return true;
  } catch (error) {
    (report.screenshotWarnings || (report.screenshotWarnings = [])).push(fileName + ': ' + String(error.message || error));
    return false;
  }
}

async function captureSidelineViews(page) {
  try {
    const views = await page.evaluate(() => {
      const d = V && typeof V._dbg === 'function' ? V._dbg() : null;
      if (!d || !d.T || !d.scn || !d.rnd || !d.cam) throw new Error('Game scene/camera diagnostics unavailable.');
      const T = d.T, scene = d.scn(), renderer = d.rnd(), originalCamera = d.cam;
      const canvas = renderer.domElement;
      const W = 53.3;
      const originalWidth = canvas.width, originalHeight = canvas.height;
      const L = 120;
      const positions = [];
      for (const [side,label] of [[-1,'away'],[1,'home']]) {
        for (const [z,segment] of [[-L*.25,'north'],[-L*.5,'mid'],[-L*.75,'south']]) {
          positions.push({
            name: label + '-sideline-' + segment,
            x: side*(W/2+14), y:5.5, z,
            tx: side*(W/2+4), ty:1.1, tz:z
          });
        }
      }
      const out = [];
      const oldTarget = renderer.getRenderTarget();
      const oldScissorTest = renderer.getScissorTest();
      try {
        renderer.setSize(960, 600, false);
        renderer.setRenderTarget(null);
        renderer.setScissorTest(false);
        renderer.setViewport(0, 0, 960, 600);
        for (const p of positions) {
          const camera = new T.PerspectiveCamera(55, 960 / 600, .1, 1200);
          camera.position.set(p.x, p.y, p.z);
          camera.lookAt(p.tx, p.ty, p.tz);
          camera.updateProjectionMatrix();
          renderer.render(scene, camera);
          const gl = canvas.getContext('webgl2') || canvas.getContext('webgl');
          if (gl) gl.finish();
          out.push({name:p.name, dataUrl:canvas.toDataURL('image/png')});
        }
      } finally {
        renderer.setRenderTarget(oldTarget);
        renderer.setSize(originalWidth, originalHeight, false);
        renderer.setViewport(0, 0, originalWidth, originalHeight);
        renderer.setScissorTest(oldScissorTest);
        renderer.render(scene, originalCamera);
      }
      return out;
    });
    for (const view of views) {
      if (!view.dataUrl.startsWith('data:image/png;base64,')) throw new Error('Invalid PNG for ' + view.name);
      const fileName = 'sideline-' + view.name + '.png';
      fs.writeFileSync(path.join(OUT, fileName), Buffer.from(view.dataUrl.split(',')[1], 'base64'));
      (report.screenshots || (report.screenshots = [])).push(fileName);
    }
    report.sidelineCameraViews = views.map(v => v.name);
    return true;
  } catch (error) {
    (report.screenshotWarnings || (report.screenshotWarnings = [])).push('sideline camera views: ' + String(error.message || error));
    return false;
  }
}

async function snapshot(page) {
  return page.evaluate(() => {
    const cv = document.querySelector('#cv');
    let game = null;
    try {
      game = eval("(() => {"
        + "const v = typeof V === 'undefined' ? null : V;"
        + "const g = typeof G === 'undefined' ? null : G;"
        + "const runningNow = typeof running === 'undefined' ? null : running;"
        + "const state = g && typeof g.state === 'function' ? g.state() : null;"
        + "const ents = state && Array.isArray(state.ents) ? state.ents : [];"
        + "const vi = v && typeof v.info === 'function' ? v.info() : null;"
        + "const dbg = v && typeof v._dbg === 'function' ? v._dbg() : null;"
        + "const ppl = dbg && typeof dbg.ppl === 'function' ? dbg.ppl() : null;"
        + "const coaches = dbg && typeof dbg.coaches === 'function' ? dbg.coaches() : [];"
        + "const CH = dbg && dbg.CH ? dbg.CH : null;"
        + "const hud = typeof window.__hud === 'function' ? window.__hud() : null;"
        + "const bodyMap = dbg && dbg.bodies ? dbg.bodies : null;"
        + "const pendingBodies = Array.isArray(window.__pendBodies) ? window.__pendBodies.length : null;"
        + "const visibleBodies = bodyMap && typeof bodyMap.values === 'function' ? [...bodyMap.values()].filter(b => b && b.root && b.root.visible).length : null;"
        + "const refs = state && Array.isArray(state.refs) ? state.refs : [];"
        + "const html = document.documentElement.innerHTML;"
        + "const qidx = html.indexOf('__pendBodies.length');"
        + "const queuePatchSnippet = qidx >= 0 ? html.slice(qidx, qidx + 180) : null;"
        + "const queuePatchLoaded = html.includes('while(window.__pendBodies.length&&_n<2&&(_n===0||budLeft()>1)){');"
        + "const refModels = refs.map(e => {const b=bodyMap && bodyMap.get('r'+e.rp.id);return {id:e.rp.id,rp:!!(b&&b.rp),skinned:!!(b&&b.skinned),cap:!!(b&&b.cap),capVisible:!!(b&&b.cap&&b.cap.visible),headTop:!!(b&&b.headTop),rootVisible:!!(b&&b.root&&b.root.visible)};});"
        + "return {rendererReady: v ? !!v.ok : null,"
        + "mocapReady: v ? !!v.mocapReady : null,"
        + "mocapStatus: v ? v.mocapStatus : null,"
        + "playerBodies: vi && typeof vi.bodies === 'number' ? vi.bodies : null,"
        + "pendingBodies, visibleBodies, refCount: refs.length, refModels, queuePatchLoaded, queuePatchSnippet,"
        + "presReady: v && typeof v.presReady === 'function' ? v.presReady() : null,"
        + "folkDone: vi ? vi.folkDone : null, folkStage: vi ? vi.folkStage : null, staff: vi ? vi.staff : null, detail: vi ? vi.detail : null,"
        + "phaseTime: state ? state.t : null, autoSnap: state ? state.auto : null, playIsKick: state && state.play ? !!state.play.isKick : null,"
        + "meterStage: hud ? hud.meter : null, meterHidden: hud ? hud.mtrH : null,"
        + "entitiesWithViews: ents.filter(e => !!e.view).length,"
        + "entitiesWithVisibleViews: ents.filter(e => !!(e.view && e.view.root && e.view.root.visible)).length,"
        + "preloadQueue: vi && typeof vi.preQ === 'number' ? vi.preQ : null,"
        + "sideStage: vi ? vi.sideStage : null, sideDone: vi ? vi.sideDone : null,"
        + "activeEntities: ents.length,"
        + "entitiesByTeam: ents.reduce((a,e) => {const k=String(e.team);a[k]=(a[k]||0)+1;return a;}, {}),"
        + "entityRoles: ents.reduce((a,e) => {const k=String(e.role);a[k]=(a[k]||0)+1;return a;}, {}),"
        + "sidelinePeople: ppl, fabSideline: window.__fab77 || null,"
        + "characterOpt: CH ? !!CH.opt : null, characterReady: CH ? !!CH.ready : null, mocapEnabled: v ? !!v.mocap : null,"
        + "coachModels: coaches.map(c => ({kind:c.kind,head:!!c.head,hat:!!c.hat,hatVisible:!!(c.hat&&c.hat.visible),headset:!!c.hs,headsetAttached:!!c.hsOn,rootVisible:!!(c.B&&c.B.root&&c.B.root.visible)})),"

        + "phase: state ? state.phase : null, gameOver: state ? !!state.over : null,"
        + "presentationStep: typeof PR !== 'undefined' && PR ? PR.i : null};"
        + "})()");
    } catch (e) {
      game = { inspectionError: String(e) };
    }
    return {
      title: document.title,
      url: location.href,
      readyState: document.readyState,
      bodyClasses: document.body.className,
      ingame: document.body.classList.contains('ingame'),
      appHidden: !!document.querySelector('#app')?.hidden,
      hudHidden: !!document.querySelector('#hud')?.hidden,
      presentationVisible: !!document.querySelector('#pres') && !document.querySelector('#pres').hidden,
      skipVisible: !!document.querySelector('#pskip') && !!document.querySelector('#pskip').getClientRects().length,
      toast: document.querySelector('#toast')?.textContent || '',
      canvas: cv ? {
        width: cv.width, height: cv.height,
        clientWidth: cv.clientWidth, clientHeight: cv.clientHeight,
        display: getComputedStyle(cv).display
      } : null,
      canvasCount: document.querySelectorAll('canvas').length,
      presentation: (() => {
        let h = null;
        try { h = typeof window.__hud === 'function' ? window.__hud() : null; } catch (e) {}
        return {
          caption: document.querySelector('.pcap span')?.textContent || '',
          step: h && h.PR ? h.PR : null,
          visible: !!document.querySelector('#pres') && !document.querySelector('#pres').hidden
        };
      })(),
      game
    };
  });
}

async function main() {
  let browser;
  let page;
  try {
    browser = await chromium.launch({
      headless: true,
      args: [
        '--no-sandbox',
        '--disable-dev-shm-usage',
        '--enable-webgl',
        '--ignore-gpu-blocklist',
        '--use-gl=angle',
        '--use-angle=swiftshader',
        '--enable-unsafe-swiftshader',
        '--autoplay-policy=no-user-gesture-required'
      ]
    });
    const mobileMode = process.env.TEST_PROFILE === 'mobile';
    const mobileDevice = devices['Pixel 7'] || devices['iPhone 13'];
    if (mobileMode && !mobileDevice) throw new Error('Playwright mobile device descriptor is unavailable.');
    const context = await browser.newContext(mobileMode
      ? { ...mobileDevice, ignoreHTTPSErrors: false }
      : { viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1, ignoreHTTPSErrors: false });
    page = await context.newPage();
    page.setDefaultTimeout(30000);
    page.on('console', msg => {
      if (msg.type() === 'error') report.consoleErrors.push(msg.text().slice(0, 2000));
    });
    page.on('pageerror', error => report.pageErrors.push(String(error).slice(0, 3000)));
    page.on('requestfailed', request => report.failedRequests.push({
      url: request.url(), failure: request.failure()?.errorText || 'unknown'
    }));
    page.on('response', response => {
      if (response.status() >= 400) report.badResponses.push({
        status: response.status(), url: response.url()
      });
    });
    page.on('crash', () => { report.browserPageCrashed = true; });

    const response = await page.goto(URL + '?cb=' + Date.now(), { waitUntil: 'domcontentloaded', timeout: 120000 });
    report.navigation = { status: response?.status() ?? null, finalUrl: page.url() };
    if (!response || !response.ok()) throw new Error('Pages navigation failed: HTTP ' + (response?.status() ?? 'no response'));

    await page.locator('button[data-a="go"][data-v="playnow"]').waitFor({ state: 'visible', timeout: 90000 });
    await safeScreenshot(page, '01-main-menu.png');
    report.checkpoints.mainMenu = await snapshot(page);

    await page.locator('button[data-a="go"][data-v="playnow"]').click();
    await page.locator('select[data-c="exa"]').waitFor({ state: 'visible', timeout: 30000 });
    await page.locator('select[data-c="exh"]').waitFor({ state: 'visible', timeout: 30000 });

    const home = page.locator('select[data-c="exh"]');
    const away = page.locator('select[data-c="exa"]');
    const homeValue = await home.inputValue();
    const awayOptions = await away.locator('option').evaluateAll(options =>
      options.map(option => ({ value: option.value, label: option.textContent.trim() }))
    );
    const awayChoice = awayOptions.find(option => option.value !== homeValue);
    if (!awayChoice) throw new Error('Exhibition setup did not provide two distinct teams.');
    await away.selectOption(awayChoice.value);

    // Normal default graphics/mocap settings are retained; this test does not lower quality.
    await page.locator('[data-a="exq"][data-v="2"]').click();
    await page.locator('[data-a="exside"][data-v="0"]').click();
    await captureGameCanvas(page, '02-exhibition-setup-canvas.png');
    report.checkpoints.exhibitionSetup = await snapshot(page);
    report.selectedTeams = {
      away: awayChoice.label,
      home: await home.locator('option:checked').textContent().catch(() => null)
    };

    await page.locator('button[data-a="exstart"]').click({ noWaitAfter: true });
    await page.waitForFunction(() => document.body.classList.contains('ingame') ||
      (document.querySelector('#toast')?.textContent || '').includes('3D engine could not start'),
      undefined, { timeout: 150000, polling: 1000 }
    );

    let state = await snapshot(page);
    report.checkpoints.kickoffTransition = state;
    if (!state.ingame) {
      throw new Error('Game did not enter 3D gameplay. Toast: ' + state.toast);
    }

    console.log('[test86] match started; waiting for pregame presentation checkpoint.');
    await page.waitForTimeout(12000);
    state = await snapshot(page);
    report.checkpoints.after12Seconds = state;
    console.log('[test86] pregame checkpoint: ' + JSON.stringify({ ingame: state.ingame, presentationVisible: state.presentationVisible, skipVisible: state.skipVisible, mocapStatus: state.game?.mocapStatus }));

    if (mobileMode) {
      // Mobile regression: let both 14-second team walkouts play; the old smoke test skipped them.
      const waitForWalkoutCaption = async (kind, timeout) => {
        await page.waitForFunction((wanted) => {
          const cap = document.querySelector('.pcap span')?.textContent || '';
          let h = null;
          try { h = typeof window.__hud === 'function' ? window.__hud() : null; } catch (e) {}
          window.__test86LastPresentation = {
            caption: cap,
            step: h && h.PR ? h.PR : null,
            visible: !!document.querySelector('#pres') && !document.querySelector('#pres').hidden
          };
          return wanted === 'away' ? /^Here come the /i.test(cap) : /^And now the home team!/i.test(cap);
        }, kind, { timeout, polling: 500 });
        report.walkouts = report.walkouts || {};
        report.walkouts[kind] = true;
        report.checkpoints[kind + 'Walkout'] = await snapshot(page);
        await safeScreenshot(page, 'mobile-' + kind + '-walkout.png');
        console.log('[test86] mobile ' + kind + ' team walkout reached.');
      };
      // Mobile players commonly tap through the broadcast cards. Advance those cards
      // with real touchscreen taps, but stop as soon as the away walkout starts.
      report.presentationAdvanceTaps = 0;
      report.presentationAdvanceStates = [];
      let sawAway = false;
      for (let i = 0; i < 24; i++) {
        const view = await page.evaluate(() => {
          let hud = null;
          try { hud = typeof window.__hud === 'function' ? window.__hud() : null; } catch (e) {}
          return {
            caption: document.querySelector('.pcap span')?.textContent || '',
            step: hud && hud.PR ? hud.PR : null,
            presentationVisible: !!document.querySelector('#pres') && !document.querySelector('#pres').hidden,
            pointerEvents: getComputedStyle(document.querySelector('#pres') || document.body).pointerEvents
          };
        });
        report.presentationAdvanceStates.push(view);
        if (/^Here come the /i.test(view.caption)) { sawAway = true; break; }
        if (view.step && view.step.cine === 'walk') {
          await page.waitForFunction(() => /^Here come the /i.test(document.querySelector('.pcap span')?.textContent || ''),
            undefined, { timeout: 15000, polling: 250 });
          sawAway = true;
          break;
        }
        if (!view.presentationVisible) break;
        const r = await page.locator('#pres').boundingBox();
        if (!r) throw new Error('Mobile pregame presentation surface is not visible.');
        // Tap away from the top-right Skip control; this advances only the current broadcast card.
        await page.touchscreen.tap(Math.round(r.x + r.width * 0.5), Math.round(r.y + r.height * 0.82));
        report.presentationAdvanceTaps++;
        await page.waitForTimeout(650);
      }
      if (!sawAway) throw new Error('Mobile presentation did not advance to the away walkout after ' + report.presentationAdvanceTaps + ' screen taps.');
      await waitForWalkoutCaption('away', 30000);
      await waitForWalkoutCaption('home', 60000);
      await page.waitForFunction(() => {
        const pres = document.querySelector('#pres');
        const cv = document.querySelector('#cv');
        return document.body.classList.contains('ingame') && !!pres && pres.hidden && !!cv &&
          getComputedStyle(cv).display !== 'none';
      }, undefined, { timeout: 180000, polling: 1000 });
      report.presentationSkipped = false;
      console.log('[test86] both mobile walkouts completed naturally; field canvas remains visible.');
    } else {
      // Desktop smoke test retains the Skip handoff check.
      if (!state.skipVisible) throw new Error('The pregame presentation did not expose its Skip control.');
      console.log('[test86] pregame visible; pressing Skip.');
      await page.evaluate(() => {
        const button = document.querySelector('#pskip');
        if (!button) throw new Error('Presentation Skip button is missing.');
        button.click();
      });
      report.presentationSkipped = true;
      await page.waitForFunction(() => {
        const pres = document.querySelector('#pres');
        const cv = document.querySelector('#cv');
        return document.body.classList.contains('ingame') && !!pres && pres.hidden && !!cv &&
          getComputedStyle(cv).display !== 'none';
      }, undefined, { timeout: 90000, polling: 1000 });
      console.log('[test86] presentation ended; field canvas remains visible.');
    }
    // Inspect sideline assets before kickoff populates the field with the full active player lineup.
    if (process.env.CAPTURE_SIDELINES === '1') {
      console.log('[test86] capturing both sideline model groups.');
      await captureSidelineViews(page);
    }

    // Complete the actual kickoff choice; the game intentionally has no player entities until this is made.
    const kickDeep = page.locator('#sheet .pc').filter({ hasText: 'Kick deep' }).first();
    if (await kickDeep.isVisible().catch(() => false)) {
      console.log('[test86] choosing Kick deep to populate the kickoff lineup.');
      await kickDeep.click({ noWaitAfter: true });
    }
    await page.waitForTimeout(1200);
    let kickoffState = await snapshot(page);
    if (typeof kickoffState.game?.activeEntities !== 'number' || kickoffState.game.activeEntities < 22) {
      throw new Error('Kickoff selection did not create the full 22-player lineup; observed ' + kickoffState.game?.activeEntities + '.');
    }
    const meter = page.locator('#mtr');
    if (await meter.isVisible().catch(() => false)) {
      console.log('[test86] completing kickoff power and accuracy meters.');
      const before1 = await page.evaluate(() => typeof window.__hud === 'function' ? window.__hud().meter : null);
      await meter.click({ noWaitAfter: true });
      await page.waitForTimeout(700);
      const middle = await page.evaluate(() => typeof window.__hud === 'function' ? window.__hud().meter : null);
      console.log('[test86] meter stage after first tap: ' + before1 + ' -> ' + middle);
      await meter.click({ noWaitAfter: true });
      await page.waitForTimeout(1200);
    }
    const meterStage = await page.evaluate(() => typeof window.__hud === 'function' ? window.__hud().meter : null);
    if (meterStage) throw new Error('Kickoff meter did not complete; stage=' + meterStage);
    console.log('[test86] full kickoff lineup is active: ' + kickoffState.game.activeEntities + ' entities.');
    // Give the frame-budgeted body queue time to progress without blocking the browser test.
    console.log('[test86] field canvas visible; waiting 15 seconds for full player-model setup.');
    await page.waitForTimeout(15000);
    state = await snapshot(page);
    report.checkpoints.fieldStable = state;
    if (process.env.CAPTURE_SIDELINES === '1') {
      console.log('[test86] capturing close-up views of both sideline model groups.');
      await captureSidelineViews(page);
    }
    console.log('[test86] allowing the full-quality player-body queue up to 120 seconds to drain.');
    try {
      await page.waitForFunction(() => Array.isArray(window.__pendBodies) && window.__pendBodies.length === 0,
        undefined, { timeout: 120000, polling: 1000 });
    } catch (queueError) {
      console.log('[test86] player-body queue still pending after extended wait: ' + String(queueError.message || queueError));
    }
    state = await snapshot(page);
    report.checkpoints.fieldStableAfterQueueWait = state;

    if (!state.ingame || state.appHidden !== true || state.canvas?.display === 'none') {
      throw new Error('Gameplay did not remain on the field after the presentation transition.');
    }
    if (state.game?.rendererReady === false) throw new Error('3D renderer reports not ready in gameplay.');
    if (state.game?.mocapReady === false) throw new Error('Motion-capture player model pipeline did not finish loading.');
    if (typeof state.game?.playerBodies !== 'number' || state.game.playerBodies < 1) throw new Error('No live player models were created.');
    if (typeof state.game?.activeEntities !== 'number' || state.game.activeEntities < 22) {
      throw new Error('Expected the full 22 active on-field players; observed ' + state.game?.activeEntities + ' entities. Body cache=' + state.game?.playerBodies + '.');
    }
    if (!state.game.queuePatchLoaded) throw new Error('Live Pages still served the old player-body queue code: ' + state.game.queuePatchSnippet);
    if (state.game.pendingBodies !== 0 || state.game.entitiesWithVisibleViews < 22) {
      throw new Error('Not all 22 player models are visible: pending=' + state.game.pendingBodies + ', visible=' + state.game.entitiesWithVisibleViews + '/22.');
    }
    if (state.game.refCount && state.game.refModels.some(r => !r.rp || !r.cap || !r.capVisible)) {
      throw new Error('A referee is missing the cap-equipped RenderPeople model: ' + JSON.stringify(state.game.refModels));
    }

    // Catch delayed exceptions or a silent return to the main menu.
    console.log('[test86] player pipeline checks passed; starting stability window.');
    await page.waitForTimeout(20000);
    const stable = await snapshot(page);
    report.checkpoints.stabilityWindow = stable;
    await captureGameCanvas(page, '05-field-canvas-stability.png');
    if (!stable.ingame || stable.appHidden !== true) {
      throw new Error('The game left the field/gameplay state during the 30-second stability window.');
    }
    if (report.browserPageCrashed) throw new Error('Chromium reported that the game page crashed.');
    if (report.pageErrors.length) throw new Error('Uncaught browser exception(s): ' + report.pageErrors.slice(0, 3).join(' | '));

    report.passed = true;
    report.summary = 'Headless Chromium reached the live game field, checked the renderer/player pipeline, and stayed in gameplay through the stability window.';
  } catch (error) {
    report.error = error?.stack || String(error);
    if (page) {
      try { report.failureSnapshot = await snapshot(page); } catch {}
      try { report.lastPresentation = await page.evaluate(() => window.__test86LastPresentation || null); } catch {}
      // Do not attempt a full-page screenshot while WebGL is running; it can stall the renderer.
    }
    process.exitCode = 1;
  } finally {
    writeReport();
    if (browser) await browser.close();
    console.log(JSON.stringify(report, null, 2));
  }
}

main();
