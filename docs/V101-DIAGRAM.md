# Flow Inspect v1.0.1 — detailed vehicle schematic
- Five original SVG sedan views, 23 clickable physical parts, 24 selectable new regions including Other.
- Front view uses vehicle-relative left/right; all views use the same part keys. Six damage categories have distinct colors, and the selected region has a dark outline. Text labels and keyboard access are provided.
- Older broad left/right/glass region records remain selectable when present, without guessing their exact part. They are never silently remapped. Existing photo, intake, and PDF flows stay unchanged.
- Production migration kf_v101_detailed_inspection_regions expands the existing damage allowlist and size limit; existing RLS and storage policies remain unchanged. Do not rerun the applied migration.
- Synthetic SQL rollback test: new and old keys coexist, invalid key rejected, cross-tenant read/update blocked. JS syntax, SVG part coverage, five views and integration checks passed. Security advisor shows pre-existing review RPC/auth findings only; no inspection-specific finding. Browser interaction and Cloudflare deployment still need verification.
- Illustration is a generic sedan, not model-specific or an appraisal of an actual vehicle. Unmarked parts are not guaranteed undamaged.
