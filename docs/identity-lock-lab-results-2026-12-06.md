# Identity Lock LAB — 2026-12-06

Scope: unison-test only, diagnostic Edge Function v0.3, deletion disabled.

Evidence: operator reports and screenshots in development conversation.

- SQL privilege audit: operator indicated success; seven checks.
- Sequential limiter: screenshot confirms first five allowed, sixth denied.
- Expiration and cleanup: operator confirmed both checks passed.
- Cron job 2 created; operator confirmed both jobs active. Actual scheduled run not yet verified.
- Concurrent probe: screenshot shows allowed=5, denied=1, expected=true, version 0.3, IDENTITY_RATE_LIMIT (429).
- Later wrong password: 403 PASSWORD_REJECTED, version 0.3, deletion_enabled=false.
- Correct password: 200 PASSWORD_VERIFIED, reauthenticated=true, deletion_enabled=false.
- Subsequent authenticated request: 200 AUTH_VERIFIED, authenticated=true, expected=true, deletion_enabled=false. Existing access still works; full session lifecycle not independently inspected.
- Limiter allowed requests after the break, without a reported manual reset.

Remaining: missing/empty password and v0.3 regression checks; temporary session revocation and refresh behavior; account lock and stale-token access controls; storage deletion and retries; report retention and backup restoration safeguards. Real deletion not implemented. Remove LAB-only probe before production. Do not treat diagnostic success as authorization for a later destructive operation: fresh password verification must be bound to that operation server-side.
