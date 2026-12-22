const { chromium } = require('playwright');
const fs = require('node:fs');
const path = require('node:path');

const URL = 'https://jtfresh90.github.io/gridiron-legends/test86/';
const OUT = process.env.TEST_OUTPUT || 'test-results';
fs.mkdirSync(OUT, { recursive: true });

const report = {
  url: URL,
  startedAt: new Date().toISOString(),
  browser: 'Chromium headless / Playwright',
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
        + "const visibleBodies = bodyMap && typeof bodyMap.values === 'function' ? [...bodyMap.values()].filter(b => b && b.root && b.root.visible).length : null;"
        + "const pendingBodies = typeof window.__pendBodies !== 'undefined' && window.__pendBodies ? window.__pendBodies.length : null;"
        + "const entityTeams = ents.reduce((a,e) => {const k=String(e.team);a[k]=(a[k]||0)+1;return a;}, {});"
        + "const dbg = v && typeof v._dbg === 'function' ? v._dbg() : null;"
        + "const bodyMap = dbg && dbg.bodies;"
        + "const scene = dbg && typeof dbg.scn === 'function' ? dbg.scn() : null;"
        + "let sceneMeshes = null, sceneSkinnedMeshes = null, sceneInstancedMeshes = null;"
        + "return {rendererReady: v ? !!v.ok : null,"
        + "mocapReady: v ? !!v.mocapReady : null,"
        + "mocapStatus: v ? v.mocapStatus : null,"
        + "playerBodies: bodyMap && typeof bodyMap.size === 'number' ? bodyMap.size : null,"
        + "sceneChildren: scene && scene.children ? scene.children.length : null,"
        + "entityCount: ents.length, entityTeams, visibleBodies, pendingBodies,"
        + "gameRunning: runningNow, gameOver: state ? !!state.over : null,"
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
    const context = await browser.newContext({
      viewport: { width: 1440, height: 900 },
      deviceScaleFactor: 1,
      ignoreHTTPSErrors: false
    });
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

    const response = await page.goto(URL, { waitUntil: 'domcontentloaded', timeout: 120000 });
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
    await safeScreenshot(page, '02-exhibition-setup.png');
    report.checkpoints.exhibitionSetup = await snapshot(page);
    report.selectedTeams = {
      away: awayChoice.label,
      home: await home.locator('option:checked').textContent().catch(() => null)
    };

    await page.locator('button[data-a="exstart"]').click();
    await page.waitForFunction(() => document.body.classList.contains('ingame') ||
      (document.querySelector('#toast')?.textContent || '').includes('3D engine could not start'),
      undefined, { timeout: 150000 }
    );

    let state = await snapshot(page);
    report.checkpoints.kickoffTransition = state;
    if (!state.ingame) {
      throw new Error('Game did not enter 3D gameplay. Toast: ' + state.toast);
    }

    await page.waitForTimeout(12000);
    state = await snapshot(page);
    report.checkpoints.after12Seconds = state;
    console.log('[test86] pregame checkpoint: ' + JSON.stringify({ ingame: state.ingame, presentationVisible: state.presentationVisible, skipVisible: state.skipVisible, mocapStatus: state.game?.mocapStatus }));

    // Use the presentation's own Skip control to exercise its real preload-to-field handoff.
    if (!state.skipVisible) throw new Error('The pregame presentation did not expose its Skip control.');
    await page.locator('#pskip').click();
    report.presentationSkipped = true;
    await page.waitForFunction(() => {
      const pres = document.querySelector('#pres');
      const cv = document.querySelector('#cv');
      return document.body.classList.contains('ingame') && !!pres && pres.hidden && !!cv && getComputedStyle(cv).display !== 'none';
    }, undefined, { timeout: 90000 });
    console.log('[test86] presentation ended; field canvas remains visible.');

    // Allow the normal on-field player setup and per-frame scene work to settle.
    await page.waitForTimeout(15000);
    state = await snapshot(page);
    report.checkpoints.fieldStable = state;
    await safeScreenshot(page, '04-field-stable.png');

    if (!state.ingame || state.appHidden !== true || state.canvas?.display === 'none') {
      throw new Error('Gameplay did not remain on the field after the presentation transition.');
    }
    if (state.game?.rendererReady === false) throw new Error('3D renderer reports not ready in gameplay.');
    if (state.game?.mocapReady === false) throw new Error('Motion-capture player model pipeline did not finish loading.');
    if (typeof state.game?.playerBodies !== 'number') throw new Error('Could not inspect the live player-body map after presentation; player-count verification is incomplete.');
    if (state.game.playerBodies < 22) {
      throw new Error('Expected at least 22 player bodies on the field; observed ' + state.game.playerBodies + '.');
    }

    // Catch delayed exceptions or a silent return to the main menu.
    await page.waitForTimeout(20000);
    const stable = await snapshot(page);
    report.checkpoints.stabilityWindow = stable;
    await safeScreenshot(page, '05-field-stability.png');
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
