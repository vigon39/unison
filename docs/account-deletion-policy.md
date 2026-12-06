# Account Privacy — agreed design, 2026-12-06

Status: agreed product direction, not implemented or legally reviewed.

- Hard deletion of account, profile, Soul/Live DNA, artists, photos, friendships, waves, greetings and conversations on both sides, with explicit advance warning.
- Reports: retain only necessary safety evidence with restricted access and a defined retention period; legal basis, scope and duration must be reviewed before deployment. Existing cascade deletion of reports must be addressed before enabling self-service deletion.
- Backups: proposed 30-day retention; recovery must not resurrect deleted accounts. Design a minimal protected deletion ledger and restoration procedure before production; existing archives must be included in retention policy.
- Server-side verified identity and fresh reauthentication; never accept an arbitrary target user ID from the browser. Never expose administrative credentials.
- Prevent new writes and profile recreation during deletion and after deletion while old access tokens remain valid. Remove binary files using Storage API, not direct SQL on storage.objects. Handle retries and concurrent uploads. Remove residual rate events referencing target_id. Revoke sessions and verify access denied.
- LAB only first: dedicated Guardian Test account. Preserve Alex, Mila, Nikola. Check data removal, other users unaffected, authorization, stale tokens, retry and storage failures. UI RU/SR/EN only after backend tests.
- Full backup restore remains pending. No production release until safety gates satisfied.
