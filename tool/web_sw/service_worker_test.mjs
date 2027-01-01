// tool/web_sw/service_worker_test.mjs
//
// اختبار service worker الإنتاج في بيئة Node: بنعمل بدائل لـ`self` و`caches`
// و`fetch` وبنشغّل نفس القالب اللي بيتنشر، وبنضرب أحداث install/activate/
// fetch/message زي ما المتصفح بيعمل.
//
// التشغيل: node --test tool/web_sw

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const templatePath = path.resolve(
  here,
  'service_worker_template.js',
);
const template = readFileSync(templatePath, 'utf8');

const DEFAULT_SCOPE = 'https://app.example/';
const SHELL = [
  'index.html',
  'flutter_bootstrap.js',
  'main.abc123.dart.js',
  'assets/AssetManifest.bin.json',
  'ck/engine/chromium/canvaskit.wasm',
];

function renderTemplate({ version = 'v1', precache = SHELL } = {}) {
  return template
    .replaceAll('__SW_VERSION__', version)
    .replaceAll('__SW_LABEL__', 'test')
    .replaceAll('__SW_PRECACHE__', JSON.stringify(precache));
}

/**
 * بديل المتصفح: كاشات في الذاكرة، مستمعين، وشبكة بترجع 'network'.
 */
function createEnvironment({ scope = DEFAULT_SCOPE, precache = SHELL, version = 'v1' } = {}) {
  const caches = new Map();
  const listeners = new Map();
  const fetched = [];
  const warnings = [];
  const state = { skipWaiting: 0, claim: 0, importScripts: 0 };

  const files = new Map();
  for (const relative of precache) {
    files.set(new URL(relative, scope).href, `body of ${relative}`);
  }

  const cacheApi = {
    async open(name) {
      if (!caches.has(name)) caches.set(name, new Map());
      const entries = caches.get(name);
      return {
        async addAll(urls) {
          for (const url of urls) {
            const absolute = new URL(url, scope).href;
            if (!files.has(absolute)) {
              throw new TypeError(`precache miss: ${absolute}`);
            }
            entries.set(absolute, files.get(absolute));
          }
        },
        async match(request) {
          const absolute =
            typeof request === 'string' ? new URL(request, scope).href : request.url;
          const body = entries.get(absolute);
          return body === undefined ? undefined : new Response(body);
        },
      };
    },
    async keys() {
      return [...caches.keys()];
    },
    async delete(name) {
      return caches.delete(name);
    },
  };

  const self = {
    registration: { scope },
    location: { origin: new URL(scope).origin },
    clients: {
      async claim() {
        state.claim += 1;
      },
    },
    skipWaiting() {
      state.skipWaiting += 1;
    },
    addEventListener(type, handler) {
      if (!listeners.has(type)) listeners.set(type, []);
      listeners.get(type).push(handler);
    },
  };

  const network = async (request) => {
    fetched.push(typeof request === 'string' ? request : request.url);
    return new Response('network');
  };

  const source = renderTemplate({ version, precache });
  const run = new Function(
    'self',
    'caches',
    'fetch',
    'console',
    'importScripts',
    source,
  );
  run(
    self,
    cacheApi,
    network,
    { warn: (...args) => warnings.push(args.join(' ')), info: () => {} },
    () => {
      state.importScripts += 1;
      throw new Error('no push worker in this test');
    },
  );

  async function dispatch(type, event = {}) {
    const pending = [];
    const fullEvent = {
      ...event,
      waitUntil(promise) {
        pending.push(promise);
      },
    };
    for (const handler of listeners.get(type) ?? []) handler(fullEvent);
    await Promise.all(pending);
    return fullEvent;
  }

  function makeFetchEvent(url, { mode = 'no-cors', method = 'GET' } = {}) {
    let respondWithValue;
    const event = {
      request: { url, method, mode },
      respondWith(value) {
        respondWithValue = value;
      },
    };
    return { event, response: () => respondWithValue };
  }

  return {
    caches,
    files,
    fetched,
    warnings,
    state,
    dispatch,
    makeFetchEvent,
    cacheEntries: (name) => caches.get(name) ?? new Map(),
  };
}

async function installAndActivate(env) {
  await env.dispatch('install');
  await env.dispatch('activate');
}

test('install بيحط الـapp shell كله ومابيعملش skipWaiting', async () => {
  const env = createEnvironment();
  await env.dispatch('install');

  const entries = env.cacheEntries('hesabi-shell-v1');
  assert.equal(entries.size, SHELL.length);
  for (const relative of SHELL) {
    assert.ok(
      entries.has(new URL(relative, DEFAULT_SCOPE).href),
      `missing from cache: ${relative}`,
    );
  }
  assert.equal(env.state.skipWaiting, 0, 'a new version must wait for the next open');
});

test('تنقّل والشبكة مقطوعة بيرجع الـshell المكاش', async () => {
  const env = createEnvironment();
  await installAndActivate(env);

  const { event, response } = env.makeFetchEvent(`${DEFAULT_SCOPE}#/pos`, {
    mode: 'navigate',
  });
  await env.dispatch('fetch', event);

  const result = await response();
  assert.ok(result, 'navigate must be answered by the worker');
  assert.equal(await result.text(), 'body of index.html');
  assert.deepEqual(env.fetched, [], 'offline navigation must not hit the network');
});

test('أي طلب خارج الموقع (Supabase) مابيتلمسش', async () => {
  const env = createEnvironment();
  await installAndActivate(env);

  const { event, response } = env.makeFetchEvent(
    'https://xyzcompany.supabase.co/rest/v1/sales',
  );
  await env.dispatch('fetch', event);
  assert.equal(response(), undefined);
});

test('طلب مش GET مابيتلمسش', async () => {
  const env = createEnvironment();
  await installAndActivate(env);

  const { event, response } = env.makeFetchEvent(`${DEFAULT_SCOPE}rest/v1/sales`, {
    method: 'POST',
  });
  await env.dispatch('fetch', event);
  assert.equal(response(), undefined);
});

test('ملف مش في الكاش (زي version.json) بيروح للشبكة', async () => {
  const env = createEnvironment();
  await installAndActivate(env);

  const { event, response } = env.makeFetchEvent(`${DEFAULT_SCOPE}version.json`);
  await env.dispatch('fetch', event);
  assert.equal(response(), undefined, 'not precached, so the browser handles it');
});

test('ملف مكاش بيتخدم من الكاش من غير شبكة', async () => {
  const env = createEnvironment();
  await installAndActivate(env);

  const { event, response } = env.makeFetchEvent(
    `${DEFAULT_SCOPE}main.abc123.dart.js`,
  );
  await env.dispatch('fetch', event);

  const result = await response();
  assert.ok(result);
  assert.equal(await result.text(), 'body of main.abc123.dart.js');
  assert.deepEqual(env.fetched, []);
});

test('activate بيمسح كاش النسخ القديمة وبياخد السيطرة', async () => {
  const env = createEnvironment({ version: 'v2' });
  env.caches.set('hesabi-shell-v1', new Map([['https://app.example/index.html', 'old']]));
  env.caches.set('unrelated-cache', new Map());

  await installAndActivate(env);

  assert.equal(env.caches.has('hesabi-shell-v1'), false);
  assert.equal(env.caches.has('hesabi-shell-v2'), true);
  assert.equal(env.caches.has('unrelated-cache'), true, 'other caches are left alone');
  assert.equal(env.state.claim, 1);
});

test('رسالة SKIP_WAITING بتفعّل النسخة الجديدة فورًا', async () => {
  const env = createEnvironment();
  await env.dispatch('message', { data: { type: 'SKIP_WAITING' } });
  assert.equal(env.state.skipWaiting, 1);

  await env.dispatch('message', { data: { type: 'something-else' } });
  assert.equal(env.state.skipWaiting, 1);
});

test('النشر تحت مسار (GitHub Pages) بيتعامل معاه صح', async () => {
  const scope = 'https://itqanpos.github.io/Hesaby/';
  const env = createEnvironment({ scope });
  await installAndActivate(env);

  assert.ok(
    env.cacheEntries('hesabi-shell-v1').has(`${scope}index.html`),
    'precache keys are relative to the worker scope',
  );

  const { event, response } = env.makeFetchEvent(`${scope}#/pos`, {
    mode: 'navigate',
  });
  await env.dispatch('fetch', event);
  const result = await response();
  assert.equal(await result.text(), 'body of index.html');
});

test('البوش بيتحمّل جوه نفس الـworker', async () => {
  const env = createEnvironment();
  await env.dispatch('install');
  assert.equal(env.state.importScripts, 1);
  // فشل تحميل هاندلر البوش مايوقفش تثبيت الـshell.
  assert.ok(env.cacheEntries('hesabi-shell-v1').size > 0);
  assert.ok(env.warnings.some((line) => line.includes('push worker')));
});
