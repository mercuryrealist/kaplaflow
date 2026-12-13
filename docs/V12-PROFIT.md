# Flow Recover v1.1.1 and Flow Profit v1.2
## Recover
- New/changed sales stages have a server timestamp. Older entries use explicitly labeled creation-date fallback, never invented historical quote dates. Explicit plans (including cleared plans) override suggestions.
- New manual contact records append server-timed history in the same transaction as the lead update. Latest 30 events shown; previous version's last contact remains in the summary, not reconstructed. Owners can insert their own history entries through the API; this is an operational log, not tamper-proof evidence.
- Quick filters, elapsed follow-up reasons, four editable message templates, closed followed-up leads and their recorded sale amounts. The latter do not establish that follow-up caused a sale. WhatsApp opens manually with permission confirmation; no auto-send or background notifications.
- Existing lead-level opt-out and matching loaded phone suppression remain; deleting the blocking lead removes that signal. Not a permanent consent registry. No marketing permission implied by lead creation.
## Profit
- Separate plan and actual rows per lead, explicit VAT-exclusive revenue and cost basis. Actual entries require won status; read/delete remain possible if status later changes. Delivered won leads with actual rows contribute to the aggregate, and missing rows are counted separately.
- Film linear metres including waste x price per metre, labour, supplies, outsourcing, allocated overhead, payment fees, other costs. Enter zero only when appropriate. Currency math uses cents; target price rounds upward. Fees are assumed fixed in the target-price formula. No tax calculation, cash receipt tracking, inventory consumption or accounting certification.
- Actual and plan comparisons, loss and margin alerts, cost allocation bars. Existing final sale amounts are references only because VAT basis is not known. All records private via existing lead ownership; deleting a lead with financial rows is restricted. New migration kf_v12_recover_history_profit already applied; do not rerun.
## Verification
- SQL synthetic rollback tests passed: history append, no duplicate on note edit, timestamp, plan/actual independence, negative rejection, actual-only-won, delete guard, tenant isolation, anonymous denial. Test users remaining: 0.
- JS syntax and arithmetic / suggested-date unit smoke tests passed. Browser interaction and Cloudflare deployment still require verification.
