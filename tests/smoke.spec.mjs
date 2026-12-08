// Browser smoke test for the static page. Chart JSON is replaced with fixtures
// (the page otherwise reads the billboard-data branch), and any call to API
// Gateway or a Lambda function URL is answered here. Nothing in this file
// reaches /chat, the Recommend Lambda, or a paid API.
// The weekly vibe section is not asserted, so removing it does not fail this
// suite unless the page throws.
import { readFileSync } from "node:fs";
import { expect, test } from "@playwright/test";

const billboard = JSON.parse(readFileSync(new URL("./fixtures/billboard-top10.json", import.meta.url), "utf8"));
const underground = JSON.parse(readFileSync(new URL("./fixtures/underground-top5.json", import.meta.url), "utf8"));

const SAMPLE_TITLES = [
  "Sample Song One",
  "Sample Song Two",
  "Sample Song Three",
  "Sample Song Four",
  "Sample Song Five",
  "Sample Song Six",
];

function emptyProfile() {
  return { genres: [], artists: [], energy: "", avoid: [], contexts: [] };
}

function recommendPayload() {
  return {
    moodTag: "chill",
    songs: SAMPLE_TITLES.map((title, index) => ({
      title,
      artist: `Artist ${String.fromCharCode(65 + index)}`,
      reason: "Stubbed recommendation",
      albumArt: "",
      spotifyUrl: "https://open.spotify.com/search/" + encodeURIComponent(title),
    })),
  };
}

function isLocal(url) {
  const { hostname } = new URL(url);
  return hostname === "127.0.0.1" || hostname === "localhost";
}

async function stubNetwork(page, unexpected) {
  await page.route("**/*", async (route) => {
    const url = route.request().url();
    if (url.includes("billboard-top10.json")) {
      await route.fulfill({ json: billboard });
      return;
    }
    if (url.includes("underground-top5.json")) {
      await route.fulfill({ json: underground });
      return;
    }

    const { hostname, pathname } = new URL(url);
    if (isLocal(url)) {
      await route.continue();
      return;
    }

    // The Recommend Lambda function URL is answered here, so a search in this
    // suite never runs the real Lambda or Bedrock.
    if (hostname.includes(".lambda-url.")) {
      await route.fulfill({ json: recommendPayload() });
      return;
    }

    // Safety net: the live chat endpoint stays off the network even if a
    // mock switch is turned off. These smoke steps never send a chat.
    if (hostname.includes("execute-api.")) {
      if (pathname.startsWith("/chat")) {
        await route.fulfill({
          json: {
            reply: "Stubbed reply. This test does not call the live chat API.",
            profile: emptyProfile(),
          },
        });
        return;
      }
      if (pathname.startsWith("/recommend")) {
        await route.fulfill({ json: recommendPayload() });
        return;
      }
      if (pathname.startsWith("/vibe")) {
        await route.fulfill({
          json: { days: [], topMoods: [], summary: "Stubbed week." },
        });
        return;
      }
      await route.fulfill({ json: {} });
      return;
    }

    unexpected.push(url);
    await route.fulfill({ status: 204, body: "" });
  });
}

test.describe("Sonically smoke", () => {
  /** @type {string[]} */
  let consoleErrors;
  /** @type {string[]} */
  let unexpected;

  test.beforeEach(async ({ page }) => {
    consoleErrors = [];
    unexpected = [];
    page.on("pageerror", (error) => {
      consoleErrors.push(String(error));
    });
    page.on("console", (message) => {
      if (message.type() === "error") consoleErrors.push(message.text());
    });
    await stubNetwork(page, unexpected);
    await page.goto("/");
  });

  test.afterEach(() => {
    expect(unexpected, `unexpected network calls:\n${unexpected.join("\n")}`).toEqual([]);
    expect(consoleErrors, `console errors:\n${consoleErrors.join("\n")}`).toEqual([]);
  });

  test("loads without console errors", async ({ page }) => {
    await expect(page).toHaveTitle("Sonically");
    await expect(page.getByRole("heading", { level: 1 })).toHaveText("What's the vibes?");
    // Chart requests finish after DOMContentLoaded. Wait for them so a failed
    // fetch still counts as a console error before the test ends.
    await expect(page.locator("#billboard-list .billboard-title").first()).toHaveText("Hot Fixture Alpha");
    await expect(page.locator("#underground-list .billboard-title")).toHaveCount(5);
  });

  test("mood search shows song results", async ({ page }) => {
    await page.getByLabel("Your mood").fill("late night drive");
    await page.getByRole("button", { name: "Find songs" }).click();
    await expect(page.locator("#results-status")).toHaveText('For: "late night drive"');
    await expect(page.locator("#results-grid .song-title")).toHaveText(SAMPLE_TITLES);
  });

  test("mood search reads generated text from the Lambda", async ({ page }) => {
    // Registered after beforeEach, so this handler wins for the Recommend Lambda.
    const isRecommend = (url) => url.hostname.includes(".lambda-url.")
      || (url.hostname.includes("execute-api.") && url.pathname.startsWith("/recommend"));
    await page.route(isRecommend, (route) => route.fulfill({
      json: {
        output: {
          text: "Here are some picks from the knowledge base:\n"
            + "1. **\"Text Song One\"** by Text Artist A - steady and calm\n"
            + "2. Text Song Two - Text Artist B: late-night feel",
        },
        citations: [],
      },
    }));
    await page.getByLabel("Your mood").fill("rainy afternoon");
    await page.getByRole("button", { name: "Find songs" }).click();
    await expect(page.locator("#results-status")).toHaveText('For: "rainy afternoon"');
    await expect(page.locator("#results-grid .song-title")).toHaveText(["Text Song One", "Text Song Two"]);
    await expect(page.locator("#results-grid .song-artist")).toHaveText(["Text Artist A", "Text Artist B"]);
  });

  test("Billboard tabs switch charts", async ({ page }) => {
    const titles = page.locator("#billboard-list .billboard-title");
    await expect(titles).toHaveText(["Hot Fixture Alpha", "Hot Fixture Beta"]);
    await expect(page.getByRole("tab", { name: "Hot 100" })).toHaveAttribute("aria-selected", "true");

    await page.getByRole("tab", { name: "Hip-Hop/Rap" }).click();
    await expect(page.getByRole("tab", { name: "Hip-Hop/Rap" })).toHaveAttribute("aria-selected", "true");
    await expect(titles).toHaveText(["Rap Fixture Alpha", "Rap Fixture Beta"]);

    await page.getByRole("tab", { name: "Pop" }).click();
    await expect(page.getByRole("tab", { name: "Pop" })).toHaveAttribute("aria-selected", "true");
    await expect(titles).toHaveText(["Pop Fixture Alpha", "Pop Fixture Beta"]);

    await page.getByRole("tab", { name: "Country" }).click();
    await expect(page.getByRole("tab", { name: "Country" })).toHaveAttribute("aria-selected", "true");
    await expect(titles).toHaveText(["Country Fixture Alpha", "Country Fixture Beta"]);

    await page.getByRole("tab", { name: "Hot 100" }).click();
    await expect(page.getByRole("tab", { name: "Hot 100" })).toHaveAttribute("aria-selected", "true");
    await expect(titles).toHaveText(["Hot Fixture Alpha", "Hot Fixture Beta"]);
  });

  test("Underground shows its list", async ({ page }) => {
    await expect(page.locator("#underground-list .billboard-title")).toHaveText([
      "Underground Fixture One",
      "Underground Fixture Two",
      "Underground Fixture Three",
      "Underground Fixture Four",
      "Underground Fixture Five",
    ]);
  });

  test("chat panel opens", async ({ page }) => {
    const panel = page.locator("#chat-panel");
    await expect(panel).toBeHidden();
    await page.getByRole("button", { name: "Open music chat" }).click();
    await expect(panel).toBeVisible();
    await expect(page.getByRole("button", { name: "Open music chat" })).toHaveAttribute("aria-expanded", "true");
    await expect(panel).toContainText("What kind of music have you been into lately?");
    // Do not submit the form. Sending would be the live /chat call; the stub
    // above would catch it, and this test only checks that the panel opens.
  });
});
