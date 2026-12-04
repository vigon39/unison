# Solid Foundation — stage 1

Mechanical extraction from UNISON-v0.7.3.html, preserving classic script execution order and inline handlers. CSS and JS bodies unchanged; only footer version and external file references differ. Auth redirect intentionally remains on the existing v0.7.3 page until a test deployment URL is configured. This preview is not deployed. It uses the same Supabase configuration as the current prototype; do not run destructive tests or register real users. Browser tests, SDK pinning, modularization, atomic writes and separate test database remain pending.

Serve via a local HTTP server (e.g. `python -m http.server 8000` from this directory). Check RU/SR/EN, layout, Music DNA, MusicBrainz, authentication, profile save/load, visibility and discovery using test accounts only. Prefer a separate test Supabase project before write testing.
