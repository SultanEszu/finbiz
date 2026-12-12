# FinBiz Prototype Test Report

**Status:** Account isolation, UMKM category UI, and responsive navigation implemented and locally tested. No real prototype session was available, so the requested operational dataset was not generated in actual app storage.
**Date:** 2026-12-06

## Prototype and data safety

- Requested account: `siqqid` (`siqqidaye@gmail.com`). The browser attachment currently says no browser pages are shared; prior observations exposed only DevTools. No real account login, password use, or account-data change was performed.
- Requested business: Kuliner → Rumah Makan Padang; Rumah Makan Minang Test.
- The existing account is never created by this feature: registration for the reserved prototype email is rejected; login accepts the existing email or username. Successful authentication records the `siqqid` username and automatically selects that user's isolated `TEST_FINBIZ` namespace. The original password hash is unchanged.
- Test-mode finance and business profile use account-ID-specific local preference keys and data tags. The existing main finance store is snapshotted before first activation and left intact.
- Isolation and reload were verified against a pre-existing account fixture in test-only in-memory `SharedPreferences`. This is not evidence of actual device storage or a real account login.

## Simulated data counts

| Data | Requested | Persistent account simulation | Isolated automated flow |
|---|---:|---:|---:|
| Raw materials | 10 | 0 | 1 |
| Finished products | 5 | 0 | 1 |
| Custom categories | 5 expense | 0 | 4 total (2 expense, 2 income; plus 3 seeded categories) |
| Purchases | 30 | 0 | 1 |
| Production events | 20 | 0 | 1 |
| Sales | 50 | 0 | 1 |
| Operating expenses | 10 | 0 | 0 |
| Returns / stock adjustments | Several | 0 | 1 purchase return, 1 sales return, 1 stock adjustment |

The isolated automated flow uses the real local `ApiClient` operations with in-memory `SharedPreferences` in a test process. It is not the `siqqid` account and is not evidence that the requested dataset has been generated in persistent app storage.

## Feature results

| Scenario / feature | Result | Evidence / notes |
|---|---|---|
| Dependency resolution | PASS | `flutter pub get` completed. |
| Static analysis | PASS | `flutter analyze`: no issues. |
| Automated tests | PASS | `flutter test`: all 8 tests passed, including account-isolation and mobile navigation tests. |
| Web release build | PASS | Final `flutter build web` completed successfully. |
| Prototype account identity and username login | PASS (fixture only) | Existing-account fixture authenticates by `siqqid` or email; username is displayed and password hash remains unchanged. No real account login was performed. |
| Automatic per-account TEST_FINBIZ mode | PASS (fixture only) | Prototype account gets an account-ID namespace and snapshot without overwriting main finance data; entries survive sign-out/sign-in in the test. |
| Business profile name and Padang subcategory | PASS (fixture only) | Isolated account profile defaults to Rumah Makan Minang Test, Kuliner → Rumah Makan Padang, with stock enabled. Not applied to a real device account. |
| Custom UMKM categories | PASS (model/UI) | Custom category names persist in the business profile; the page displays the account identity and supports adding/selecting categories. |
| Main navigation | PASS (mobile widget test) | Six requested Material destinations; bottom bar on mobile and labeled NavigationRail on wide layouts. Kategori UMKM navigation tested at 390 px width. |
| Mobile category form overflow | FIXED | Widget testing found dropdown overflow at 390 px; both category dropdowns now expand to available width. |
| Template idempotence | PASS (isolated test) | Reapplying the same categories adds zero duplicates. |
| Purchase → inventory and cash | PASS (isolated test) | Purchase increases stock and cash outflow is reflected once. |
| Purchase return | PASS (isolated test) | Stock is reduced, refund affects cash, and refund/book-value difference is a noncash gain/loss. |
| Recipe production | PASS (isolated test) | Ingredient inventory is consumed and finished stock is created at weighted-average material cost. |
| Sale → stock, income, and HPP | PASS (isolated test) | Product stock decreases and sale income/HPP are recorded once. |
| Sales return and stock adjustment | PASS (isolated test) | Return restores stock and reverses HPP; stock-out adjustment reduces inventory and profit without changing cash. |
| Invalid negative/empty values, impossible date, oversell | PASS (isolated test) | Rejected without partial inventory, movement, or transaction changes. Strict calendar-date validation was added. |
| TEST_FINBIZ namespace, tags, and standard-data isolation | PASS (isolated test) | Account-specific test data is separated from main finance data, test records are tagged, and stored data remains after sign-out/sign-in. |
| App closed mid-save / real-device reload | NOT TESTED | Logout/login reload was verified with mock `SharedPreferences`; forced app termination and actual device persistence remain unverified. |
| Dashboard, charts, debt/receivable, capital, reports on prototype data | NOT TESTED | No prototype dataset was loaded or changed. |
| Overhead in production HPP | FAIL / NOT IMPLEMENTED | Current production HPP includes recipe materials only; labor and overhead cannot be entered. |
| Test namespace and retained test data | PASS (isolated test) | New test-mode finance and business profile data are keyed by user and separate from the standard finance key; data is retained on mode exit and tagged `TEST_FINBIZ`. Actual browser/account activation remains unverified. |

## Financial calculation cross-check (isolated deterministic scenario)

The isolated operation test starts with 10 kg of a raw material at Rp2/kg, buys 5 kg at Rp4/kg, returns 1 kg for Rp4, produces 4 portions using 2 kg each, sells 1 portion for Rp12, returns that sale for Rp12, then removes 1 finished portion through a stock adjustment.

- Moving-average raw material cost after purchase: `(10 × 2 + 5 × 4) / 15 = Rp2.6667/kg`.
- Purchase return: carrying value is about Rp2.6667; Rp4 cash refund produces an approximately Rp1.3333 noncash gain.
- Production material cost: `8 × Rp2.6667 = Rp21.3333`; finished-product average cost: `Rp21.3333 / 4 = Rp5.3333/portion`.
- Sale HPP: about Rp5.3333; gross profit before returns: about `Rp12 − Rp5.3333 = Rp6.6667`.
- After the full sales return, net sales and related HPP reverse; the purchase-return variance remains in net profit.
- Cash balance from the recorded cash transactions: `−Rp20 + Rp4 + Rp12 − Rp12 = −Rp16`. The noncash purchase-return variance and stock adjustment do not change cash.
- After the stock adjustment, inventory falls by about Rp5.3333 and operating expense rises by the same amount; cash remains −Rp16.

These are deterministic expectations checked against the local API/model flow, not results from account `siqqid`, a 100+ event randomized run, or a displayed UI report. The test namespace and its stored-mode reload are exercised in isolated tests. Production overhead is excluded.

## Bugs found and changes made

1. Prototype identity was not represented in account profiles. Added username display and username login for the existing prototype email; registration cannot create a new prototype account.
2. Prototype test mode previously required manual activation. Successful login of the prototype account now selects its per-account namespace and test-profile defaults while preserving the original finance store and password.
3. Kategori UMKM was only accessible from Settings. Added a direct route and primary navigation destination, custom UMKM category persistence, and account identity on the category page.
4. Primary navigation had conditional/duplicated destinations. Replaced it with six requested Material destinations, a responsive wide-screen rail, and mobile bottom navigation.
5. Mobile widget testing revealed dropdown text overflow on the category page. Both category dropdowns now expand to the available width.
6. `DateTime.parse` can normalize impossible calendar dates. Existing strict calendar-date validation remains covered by the operational test.

## Limitations and next steps

1. Share a verified, already-authenticated prototype page (currently no browser page is shared) before live-account backup and UI verification. Do not share the account password.
2. Add production overhead/labor entry and allocate it to finished-goods HPP.
3. Connect opening capital/cash accounts to the local finance state and verify dashboard/report balances.
4. Generate the requested 10-material, 5-product, 30-purchase, 20-production, 50-sale, and 10-expense dataset in the actual `siqqid` namespace after account access is available. Reconcile exported report totals against transaction-level sums. Persistent account counts in this report remain zero.
