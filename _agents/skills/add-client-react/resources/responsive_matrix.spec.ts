import { expect, test } from '@playwright/test';

interface ViewportVariant {
  readonly name: string;
  readonly width: number;
  readonly height: number;
  readonly colorScheme: 'light' | 'dark';
}

/**
 * Standard device, orientation, and color-scheme matrix verified against real
 * browser CSS layout engines (catching Flexbox/Grid overflow missed by jsdom).
 */
const VIEWPORT_MATRIX: readonly ViewportVariant[] = [
  { name: 'compact-phone-portrait-320x568', width: 320, height: 568, colorScheme: 'light' },
  { name: 'phone-portrait-390x844', width: 390, height: 844, colorScheme: 'dark' },
  { name: 'phone-landscape-844x390', width: 844, height: 390, colorScheme: 'light' },
  { name: 'tablet-portrait-768x1024', width: 768, height: 1024, colorScheme: 'light' },
  { name: 'tablet-landscape-1024x768', width: 1024, height: 768, colorScheme: 'dark' },
  { name: 'desktop-wide-1440x900', width: 1440, height: 900, colorScheme: 'light' },
];

const ROUTES_TO_VERIFY: readonly string[] = ['/'];

for (const route of ROUTES_TO_VERIFY) {
  test.describe(`Responsive & orientation matrix for "${route}"`, () => {
    for (const variant of VIEWPORT_MATRIX) {
      test(`${variant.name} (${variant.colorScheme}) renders without overflow or console errors`, async ({
        page,
      }) => {
        const runtimeErrors: string[] = [];
        page.on('pageerror', (err) => {
          runtimeErrors.push(`Uncaught pageerror: ${err.message}`);
        });
        page.on('console', (msg) => {
          if (msg.type() === 'error') {
            runtimeErrors.push(`console.error: ${msg.text()}`);
          }
        });

        await page.emulateMedia({ colorScheme: variant.colorScheme });
        await page.setViewportSize({ width: variant.width, height: variant.height });
        await page.goto(route, { waitUntil: 'networkidle' });

        await expect(page.locator('main').first()).toBeVisible();

        const overflowPx = await page.evaluate(() => {
          return document.documentElement.scrollWidth - window.innerWidth;
        });
        expect(
          overflowPx,
          `Horizontal CSS overflow of ${overflowPx}px detected on ${variant.name}`,
        ).toBeLessThanOrEqual(0);

        expect(runtimeErrors, `Runtime browser errors on ${variant.name}`).toEqual([]);
      });
    }
  });
}
