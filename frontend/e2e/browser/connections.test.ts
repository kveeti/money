import { expect, test } from "@playwright/test";

import { viteURL } from "../helpers";

test.use({ baseURL: viteURL });

test("accounts sharing an IBAN use one bucket mapping", async ({ page }) => {
  await page.route("**/api/v1/enablebanking/sync-status", (route) =>
    route.fulfill({ json: { syncing: false } }),
  );
  await page.route("**/api/v1/currencies", (route) =>
    route.fulfill({ json: [{ code: "EUR", exponent: 2 }] }),
  );
  await page.route("**/api/v1/buckets**", (route) =>
    route.fulfill({
      json: [
        {
          id: "bank",
          name: "Revolut",
          kind: "asset",
          hidden: false,
          parent_id: null,
        },
      ],
    }),
  );
  let syncedAccounts: {
    connection_id: string;
    account_uid: string;
    date_from?: string;
  }[] = [];
  let syncRequests = 0;
  await page.route("**/api/v1/enablebanking/sync", async (route) => {
    const body = route.request().postDataJSON() as {
      accounts: {
        connection_id: string;
        account_uid: string;
        date_from?: string;
      }[];
    };
    syncedAccounts = body.accounts;
    syncRequests += 1;
    return route.fulfill({ json: { batch_ids: ["batch"] } });
  });
  await page.route("**/api/v1/enablebanking/connections", (route) =>
    route.fulfill({
      json: [
        {
          id: "integration",
          bank: "Revolut",
          country: "FI",
          psu_type: "personal",
          expires_at: "2027-01-01T00:00:00Z",
          accounts: ["EUR", "PLN", "AED"].map((currency) => ({
            uid: `${currency.toLowerCase()}-account`,
            iban: "LT813250066911093214",
            name: "Main account",
            currency,
            bucket_id: "bank",
            bucket_name: "Revolut",
          })),
        },
      ],
    }),
  );

  await page.goto("/e2e/fixture/?connections");

  await expect(page.getByLabel("Country")).toBeVisible();
  await expect(page.getByLabel("Enable Banking bank name")).toBeVisible();
  await expect(page.getByLabel("Account type")).toBeVisible();

  await expect(
    page.getByText("LT813250066911093214", { exact: true }),
  ).toHaveCount(1);
  await expect(
    page.getByRole("combobox").filter({ hasText: "Revolut" }),
  ).toHaveCount(1);
  await expect(
    page.getByRole("button", { name: "Sync", exact: true }),
  ).toHaveCount(1);
  const selectAll = page.getByRole("checkbox", {
    name: "Select all bank accounts",
  });
  const euro = page.getByRole("checkbox", { name: "EUR", exact: true });
  const pln = page.getByRole("checkbox", { name: "PLN", exact: true });
  const aed = page.getByRole("checkbox", { name: "AED", exact: true });
  await expect(selectAll).toBeChecked();
  await expect(euro).toBeChecked();
  await expect(pln).toBeChecked();
  await expect(aed).toBeChecked();

  await page.getByText("PLN", { exact: true }).click();
  await expect(pln).not.toBeChecked();
  await expect(selectAll).toHaveAttribute("data-indeterminate");
  await page.getByRole("button", { name: "Sync", exact: true }).click();
  await expect.poll(() => syncedAccounts.length).toBe(2);
  expect(syncedAccounts.map((account) => account.account_uid)).toEqual([
    "eur-account",
    "aed-account",
  ]);
  expect(
    syncedAccounts.every((account) => account.date_from === undefined),
  ).toBe(true);

  const customSync = page.getByRole("button", {
    name: "Sync from…",
    exact: true,
  });
  await expect(customSync).toHaveCount(3);
  await customSync.nth(1).click();
  const dialog = page.getByRole("dialog");
  await dialog.getByLabel("From", { exact: true }).fill("2019-01-02");
  expect(syncRequests).toBe(1);
  await dialog.getByRole("button", { name: "Cancel", exact: true }).click();
  await expect(dialog).not.toBeVisible();
  expect(syncRequests).toBe(1);

  await customSync.nth(1).click();
  await dialog.getByLabel("From", { exact: true }).fill("2019-01-02");
  await dialog.getByRole("button", { name: "Sync", exact: true }).click();
  await expect.poll(() => syncRequests).toBe(2);
  expect(syncedAccounts).toEqual([
    {
      connection_id: "integration",
      account_uid: "pln-account",
      date_from: "2019-01-02",
    },
  ]);
  await expect(dialog).not.toBeVisible();
});

test("sync controls require mapping and stay disabled while syncing", async ({
  page,
}) => {
  let isSyncing = false;
  let syncedTo = "2026-01-15";
  let syncedAccounts: { account_uid: string }[] = [];
  await page.route("**/api/v1/enablebanking/sync-status", (route) =>
    route.fulfill({ json: { syncing: isSyncing } }),
  );
  await page.route("**/api/v1/currencies", (route) =>
    route.fulfill({ json: [{ code: "EUR", exponent: 2 }] }),
  );
  await page.route("**/api/v1/buckets**", (route) =>
    route.fulfill({
      json: [
        {
          id: "bank",
          name: "Bank",
          kind: "asset",
          hidden: false,
          parent_id: null,
        },
      ],
    }),
  );
  await page.route("**/api/v1/enablebanking/connections", (route) =>
    route.fulfill({
      json: [
        {
          id: "integration",
          bank: "Test bank",
          country: "FI",
          psu_type: "personal",
          expires_at: "2027-01-01T00:00:00Z",
          accounts: [
            {
              uid: "mapped",
              iban: "FI2112345600000785",
              name: "Mapped account",
              currency: "EUR",
              bucket_id: "bank",
              bucket_name: "Bank",
              synced_to: syncedTo,
            },
            {
              uid: "unmapped",
              iban: "DE89370400440532013000",
              name: "Unmapped account",
              currency: "EUR",
            },
          ],
        },
      ],
    }),
  );
  await page.route("**/api/v1/enablebanking/sync", (route) => {
    syncedAccounts = route.request().postDataJSON().accounts;
    isSyncing = true;
    return route.fulfill({ json: { batch_ids: ["batch"] } });
  });
  await page.goto("/e2e/fixture/?connections");

  const mapped = page
    .getByRole("listitem")
    .filter({ hasText: /Mapped account/ });
  const unmapped = page
    .getByRole("listitem")
    .filter({ hasText: /Unmapped account/ });
  const bulkSync = page.getByRole("button", { name: "Sync", exact: true });
  await expect(mapped.getByRole("checkbox")).toBeChecked();
  await expect(mapped).toContainText(/Synced to .*Jan 15/);
  await expect(unmapped).not.toContainText("Synced to");
  await expect(
    mapped.getByRole("button", { name: "Sync from…" }),
  ).toBeEnabled();
  await expect(unmapped.getByRole("checkbox")).not.toBeChecked();
  await expect(unmapped.getByRole("checkbox")).toBeDisabled();
  await expect(
    unmapped.getByRole("button", { name: "Sync from…" }),
  ).toBeDisabled();
  await expect(unmapped.getByRole("combobox")).toBeEnabled();

  await bulkSync.click();
  await expect
    .poll(() => syncedAccounts)
    .toEqual([{ connection_id: "integration", account_uid: "mapped" }]);
  await expect(bulkSync).toBeDisabled();
  await expect(
    page.getByRole("checkbox", { name: "Select all bank accounts" }),
  ).toBeDisabled();
  await expect(mapped.getByRole("checkbox")).toBeDisabled();
  await expect(
    mapped.getByRole("button", { name: "Sync from…" }),
  ).toBeDisabled();
  await expect(mapped.getByRole("combobox")).toBeDisabled();
  await expect(unmapped.getByRole("combobox")).toBeDisabled();

  syncedTo = "2026-02-20";
  isSyncing = false;
  await expect(bulkSync).toBeEnabled();
  await expect(mapped).toContainText(/Synced to .*Feb 20/);
  await expect(mapped.getByRole("checkbox")).toBeEnabled();
  await expect(
    mapped.getByRole("button", { name: "Sync from…" }),
  ).toBeEnabled();
  await expect(mapped.getByRole("combobox")).toBeEnabled();
  await expect(unmapped.getByRole("checkbox")).toBeDisabled();
  await expect(
    unmapped.getByRole("button", { name: "Sync from…" }),
  ).toBeDisabled();
});
