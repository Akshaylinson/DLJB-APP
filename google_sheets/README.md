# Connect Invo to one private Google spreadsheet

Use the updated app on every device. Keep a separate copy of your existing data before connecting. A deletion in Invo propagates to the spreadsheet and all linked devices. For independent backups, periodically make a private, dated copy of the spreadsheet.

## 1. Create the workbook once

1. Sign in to the Google account that will own the records. Create a **blank Google Sheet**, name it **Invo**, and keep sharing restricted. Leave the default Sheet1 alone.
2. Open **Extensions → Apps Script**. Replace the example in **Code.gs** with the entire contents of [Code.gs](Code.gs). Save.
3. In the left sidebar, click **+** next to **Services**, select **Google Sheets API** (v4, identifier **Sheets**) and click **Add**. If you use a manually linked Google Cloud project, also enable the Sheets API there. [Google's instructions](https://developers.google.com/apps-script/guides/services/advanced)
4. Select **setupInvo** in the function picker and click **Run**. Review the requested permissions and authorize your own script with the owner account. Switch back to the spreadsheet tab. Copy the 64-character key from the dialog into a password manager, then close the dialog. Rerunning setup shows the same key and preserves existing rows.
5. Check the **Invoices**, **Items** and **Deleted** tabs. The setup function is the only function you run manually. The app calls doPost automatically. No scheduled trigger is needed.

## 2. Deploy once

1. In Apps Script select **Deploy → New deployment**. Click the gear beside **Select type** and choose **Web app**.
2. Choose **Execute as Me** and set **Who has access** to **Anyone** (including anonymous requests). Deploy. This makes the endpoint reachable without Google login. The script checks the private key on every request. Keep the spreadsheet itself restricted. If your administrator disallows this access, this version cannot connect. Do not publish the spreadsheet or bypass your organization's controls.
3. Copy the **Web app URL**. It should look like `https://script.google.com/macros/s/…/exec`. The spreadsheet link, editor URL and test URL ending in /dev will not work. Opening the URL in a browser does not test the POST handler. [Google's deployment guide](https://developers.google.com/apps-script/guides/web)

## 3. Link the devices

1. On the device holding your main invoice history, open **Settings → Google Sheets**. Paste your own deployment URL and key, select **Connect and sync**, read the confirmation and select **Connect**.
2. Wait for the success message. Open the spreadsheet to verify invoice numbers, totals and the item count. Each sale has one header and as many item rows as the bill requires. The invoice ID links them across months and devices.
3. On the other device, enter the **same URL and key**. A fresh install downloads the saved bills. A device with existing local bills also uploads them. Exact duplicates with matching month, number and contents are linked once. Different contents with the same number in the same month block the import. Review the originals and resolve the conflicting records locally before reconnecting.
4. Return to the dashboard. Use **Sync now** (refresh icon) or pull down to refresh. The dashboard also refreshes when opened, on return from a form or settings, and on app resume while visible. A dashboard left open does not poll continuously.
5. Verify with a sample invoice on one device, refresh on the second, edit and save it, then refresh the first device. Delete only your test bill and verify its removal on both.

## What sync covers

- Invoice and supply dates, invoice number, reverse charge, state and transport fields, receiver and consignee details, tax breakdown, totals, amount in words, bank details and terms saved with each invoice.
- Product/service names, HSN, units, quantities, rates, amounts, discounts, taxable value, tax rates and amounts including CESS, and line totals. Taxable value follows the existing app calculation. The app retains local invoice history and autocomplete. Configure company branding, default tax rates and other Settings separately on each device.
- Invoice numbers are unique within a calendar month and year. Numeric 01 and 1 count as the same number. Multiple different invoices can share a date. Legacy undated invoices share one undated group. The script serializes writes with a [script lock](https://developers.google.com/apps-script/reference/lock/lock-service) and applies related row changes in one [Sheets batch](https://developers.google.com/workspace/sheets/api/reference/rest/v4/spreadsheets/batchUpdate).
- If two devices suggest the same number, the first confirmed save wins. Review the other bill and choose an unused number. A stale edit or deletion is rejected. Copy any unsaved changes, refresh, and reopen the current record before reapplying them.
- Linked devices can read cached bills offline. Save and Delete require an online response. New or renumbered bills need a confirmed save before direct printing. A timeout can happen after Google has applied a change. **Refresh and check the invoice before retrying**. Unsaved edits are not queued.
- Use Invo for all changes. Treat the three tabs as read-only. Do not rename them, change headers, sort individual columns or directly edit rows. The Deleted tab retains only the ID and deletion time. Missing rows without a deletion entry will not erase local bills.
- Disconnect keeps both copies, removes the local link, and restores local-only operation. Later reconnection imports those local bills again. A disconnected device can therefore reintroduce invoices removed elsewhere. To restore after app data loss, connect a fresh installation to the original deployment.

## Privacy, maintenance and limits

Anyone with the URL and key can read, edit and delete every invoice. Share only with trusted operators. Treat spreadsheet editors as administrators. The key is in Apps Script's Script Properties and the app uses platform credential storage. If the key leaks, remove only the **key** property under Apps Script **Project Settings → Script Properties**, rerun setupInvo, and use **Update connection** on all devices. Never share the key in screenshots or logs.

For script updates use **Deploy → Manage deployments → Edit → New version → Deploy** on the original deployment. Keep one script project per spreadsheet. This is a small-business sync tool with full-workbook reads, subject to [Apps Script quotas](https://developers.google.com/apps-script/guides/services/quotas) and network latency. It is intended for trusted devices, with a shared key and no individual user roles.

For development, run `flutter pub get` and rebuild the native app. Linux needs an unlocked Secret Service keyring and libsecret development headers to build. The integration test runs `flutter test test/sheets_sync_test.dart` using Node.js and a temporary simulated workbook. It does not exercise real Google permissions or deployment.
