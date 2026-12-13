# KaplaFlow v0.4 — pilot deployment

## Local testing
Run `python -m http.server 8000` from the `site` folder.
- / : live account sign-in (Supabase)
- /?demo=frt : synthetic-data demo dashboard
- /pilot.html : independent, unofficial pilot concept; do not present as a partnership.

## Cloudflare Pages Git integration (account owner)
In Workers & Pages, choose Create application > Continue to Pages > Import an existing Git repository. Authorize access only to mercuryrealist/kaplaflow.
Project name: kaplaflow; production branch: main; framework: None; build command: exit 0; build output directory: site; root directory: repository root.
Use Free only. Do not upload the backend folder to Pages. Record the actual HTTPS URL from the deployment.

## Before accepting live requests
1. Supabase Auth URL Configuration: set Site URL and allowed redirect URL to the actual HTTPS address. Keep email confirmation enabled.
2. Create a free Cloudflare Turnstile Managed widget for the actual hostname. Put its public site key in site/config.js.
3. In Supabase Edge Function secrets, set KF_TURNSTILE_SECRET, KF_ALLOWED_ORIGINS (actual HTTPS origin, no trailing slash), and KF_RATE_SECRET (random 32-byte or longer value). Never commit these secrets or send them in chat.
4. Test two real test accounts, login, email verification, CAPTCHA, rate limits and tenant isolation. No real customer information until KVKK notice, retention and business approval are in place.

Backend files are reference source and migrations already applied to the existing project; do not rerun them on production. For a new test project, apply schema-v03.sql and migration-v04.sql together before exposing it to users. The current kf-quote function rejects requests when verification secrets are absent. See TEST_RESULTS.txt for limitations.
