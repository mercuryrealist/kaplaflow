# KaplaFlow v1.7 — Admin Center
Separate /admin.html using the existing Auth account. No signup or client-side role grant. Initially there are NO real admin members. Platform owner must explicitly select and confirm the correct auth.users UUID (not the business ID) before granting membership with SQL editor:
```sql
insert into kf_admin_private.members(user_id) values ('<confirmed-auth-user-uuid>'::uuid) on conflict do nothing;
```
Revoke using DELETE from the same membership table for the confirmed user_id. Do not grant to the first account automatically or share passwords. Each RPC checks current membership.
- Dedicated non-exposed kf_admin_private schema, RLS enabled on all three tables, no direct authenticated/anon table grants. Private definer helpers have explicit auth.uid membership check, empty search_path, public invoker wrappers, EXECUTE only authenticated. Do not expose private schema in Data API.
- Counts of Auth accounts, businesses, recent lead activity, web-source lead counts, intake/finance/portfolio records; paginated business metadata and subscription state. No raw customer name, phone, plates, photos, lead notes, job monetary details, owner emails or owner UUIDs returned.
- Manual pilot, active, paused and ended subscription status; optional end date except required for pilot; pilot fee zero, active fee positive. Planned monthly fee sums unexpired active records, NOT paid revenue. No automatic billing, access enforcement, account suspension or deletion. Audit logs last 20 updates. No paid services.
- Production migration kf_v17_admin_center applied. Synthetic transaction rolled back: denied anonymous and normal-owner access, no self-escalation, admin filtered read/write, invalid pilot rejected, audit inserted, direct table writes denied, membership revocation tested. JS syntax checked. Browser, actual auth admin sign-in and Cloudflare deploy not yet verified.
