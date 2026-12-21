import { defineConfig, devices } from '@playwright/test';

/**
 * إعداد Playwright لاختبار تطبيق حسابي على الويب.
 *
 * ليه Playwright مش patrol: patrol محتاج محاكي أندرويد في CI (10+ دقايق،
 * وفشل متكرر). Playwright بيشتغل على نفس نسخة الويب اللي المستخدم بيفتحها،
 * بدون محاكي وبدون Android SDK.
 *
 * ملاحظة مهمة عن Flutter Web: الواجهة مرسومة على canvas، فمفيش عناصر HTML
 * عادية. بنفعّل شجرة الـsemantics (اللي Flutter بيبنيها لأدوات الوصول)
 * وبعدها نتعامل معاها. و`fill()` مش بتنفع مع حقول Flutter — لازم
 * click + keyboard.type().
 */
export default defineConfig({
  testDir: './specs',
  timeout: 90_000,
  expect: { timeout: 20_000 },
  fullyParallel: false,
  workers: 1,
  retries: 0,
  reporter: [['list'], ['html', { open: 'never', outputFolder: 'playwright-report' }]],
  use: {
    baseURL: process.env.E2E_BASE_URL || 'https://hesaby.pages.dev',
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
    video: 'off',
    locale: 'ar-EG',
    viewport: { width: 1280, height: 900 },
  },
  projects: [
    { name: 'chromium', use: { ...devices['Desktop Chrome'] } },
  ],
});
