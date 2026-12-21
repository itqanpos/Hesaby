import { test, expect, Page } from '@playwright/test';

/**
 * مسارات الدخول والبيع على نسخة الويب.
 *
 * مفيش أي بيانات دخول في الريبو. المسارات اللي محتاجة حساب بتتخطى
 * لو مفيش E2E_EMAIL / E2E_PASSWORD في البيئة.
 *
 * Flutter Web بيرسم على canvas، فمفيش حقول HTML عادية. لازم نفعّل شجرة
 * الـsemantics الأول (اللي Flutter بيبنيها لأدوات الوصول) وبعدها نتعامل
 * معاها. والكتابة بـ click + keyboard.type — `fill()` مش بتنفع مع Flutter.
 */

const EMAIL = process.env.E2E_EMAIL;
const PASSWORD = process.env.E2E_PASSWORD;

const SEL_EMAIL = 'input[aria-label^="البريد أو كود الدخول"]';
const SEL_PASSWORD = 'input[type="password"]';
const SEL_LOGIN_BTN = 'flt-semantics[role="button"][aria-label="تسجيل الدخول"]';

async function openApp(page: Page) {
  await page.goto('/', { waitUntil: 'domcontentloaded' });
  await page.waitForSelector('flt-glass-pane, flutter-view, flt-scene-host', { timeout: 60_000 });

  // تفعيل الـsemantics. زر التفعيل بيبقى بره الشاشة (x=-1,y=-1) فالكليك
  // العادي بيفشل — بنبعت الحدث من الـDOM، وبعدها Tab كتأكيد.
  await page.evaluate(() => {
    const el = document.querySelector('flt-semantics-placeholder');
    if (el) el.dispatchEvent(new MouseEvent('click', { bubbles: true }));
  });
  await page.waitForTimeout(800);
  await page.keyboard.press('Tab');
  await page.waitForSelector('flt-semantics', { timeout: 30_000 });
  // حقول الإدخال بتظهر في الشجرة بعد ما الـsemantics يتفعّل بلحظة.
  await page.waitForSelector(SEL_EMAIL, { timeout: 30_000 });
}

async function typeInto(page: Page, selector: string, value: string) {
  const field = page.locator(selector).first();
  await field.click();
  await page.keyboard.type(value, { delay: 30 });
}

async function submitLogin(page: Page) {
  const btn = page.locator(SEL_LOGIN_BTN).first();
  if (await btn.count()) {
    await btn.click({ timeout: 10_000 });
  } else {
    await page.keyboard.press('Enter');
  }
}

async function login(page: Page, email: string, password: string) {
  await typeInto(page, SEL_EMAIL, email);
  await typeInto(page, SEL_PASSWORD, password);
  await submitLogin(page);
  await page.waitForTimeout(6000);
}

test.describe('حسابي — الويب', () => {
  test('الصفحة بتفتح والتطبيق بيرسم', async ({ page }) => {
    const jsErrors: string[] = [];
    page.on('pageerror', (e) => jsErrors.push(e.message));

    await openApp(page);

    // شاشة الدخول: العنوان والزرار موجودين في شجرة الـsemantics.
    await expect(page.locator('flt-semantics', { hasText: 'تسجيل الدخول' }).first()).toBeVisible();
    await expect(page.locator(SEL_EMAIL)).toBeVisible();

    expect(jsErrors.filter((e) => !/ResizeObserver/.test(e)), 'أخطاء JS في الصفحة').toHaveLength(0);
  });

  test('دخول ببيانات غلط — بيظهر رفض ومابيدخلش', async ({ page }) => {
    await openApp(page);
    await login(page, `wrong-${Date.now()}@example.invalid`, 'not-a-real-password');

    // لسه على شاشة الدخول = مفيش دخول حصل.
    const stillOnLogin = (await page.locator(SEL_PASSWORD).count()) > 0;
    const errorShown = await page
      .locator('flt-semantics')
      .filter({ hasText: /غير صحيح|خطأ|فشل|بيانات الدخول/ })
      .count();

    expect(stillOnLogin || errorShown > 0, 'دخول ببيانات غلط عدّى من غير رفض').toBeTruthy();
  });

  test('دخول صح — بيفتح الشاشة الرئيسية', async ({ page }) => {
    test.skip(!EMAIL || !PASSWORD, 'مفيش E2E_EMAIL / E2E_PASSWORD — المسار ده بيتخطى');

    await openApp(page);
    await login(page, EMAIL!, PASSWORD!);

    await expect(page.locator(SEL_PASSWORD), 'لسه على شاشة الدخول بعد بيانات صح').toHaveCount(0);
  });

  test('فتح نقطة البيع وإضافة صنف لفاتورة', async ({ page }) => {
    test.skip(!EMAIL || !PASSWORD, 'محتاج حساب اختبار (E2E_EMAIL / E2E_PASSWORD)');

    await openApp(page);
    await login(page, EMAIL!, PASSWORD!);
    test.skip((await page.locator(SEL_PASSWORD).count()) > 0, 'الدخول مافشلش — باقي المسار مش قابل للاختبار');

    const posEntry = page.locator('flt-semantics').filter({ hasText: /نقطة البيع|الكاشير/ }).first();
    test.skip((await posEntry.count()) === 0, 'مدخل نقطة البيع مش ظاهر للحساب ده');
    await posEntry.click();
    await page.waitForTimeout(5000);

    // أول صنف في القائمة: عنصر semantics فيه أرقام (سعر/كمية).
    const product = page.locator('flt-semantics').filter({ hasText: /\d/ }).first();
    test.skip((await product.count()) === 0, 'مفيش أصناف ظاهرة');
    await product.click();
    await page.waitForTimeout(1500);

    // بعد الإضافة: لازم يظهر إجمالي أو زر إتمام البيع.
    const cartSignal = await page
      .locator('flt-semantics')
      .filter({ hasText: /إتمام البيع|الإجمالي|الدفع/ })
      .count();
    expect(cartSignal, 'الصنف ماتضافش للسلة').toBeGreaterThan(0);
  });
});
