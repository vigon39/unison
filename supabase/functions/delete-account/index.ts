import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "jsr:@supabase/server@1";
import { createClient } from "npm:@supabase/supabase-js@2";

const options = { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } };
const reply = (status: number, code: string, extra = {}) =>
  Response.json({ code, version: "0.4", deletion_enabled: false, ...extra },
    { status, headers: { "Cache-Control": "no-store" } });

// LAB ONLY. No deletion capability.
export default {
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    if (req.method !== "POST") return reply(405, "METHOD_NOT_ALLOWED");
    try {
      const { data, error } = await ctx.supabase.auth.getUser();
      if (error || !data.user) return reply(401, "UNAUTHORIZED");
      const user = data.user;
      if (Deno.env.get("SUPABASE_URL") !== "https://pqbdspoykpzezgwylorb.supabase.co")
        return reply(503, "LAB_CONFIGURATION_REQUIRED");
      const active = await ctx.supabase.rpc("current_account_active");
      if (active.error || typeof active.data !== "boolean")
        return reply(503, "ACCOUNT_STATE_UNAVAILABLE");
      if (active.data !== true)
        return reply(403, "ACCOUNT_LOCKED");
      const body = await req.json().catch(() => null);
      if (!body || typeof body !== "object" || Array.isArray(body))
        return reply(400, "UNEXPECTED_PAYLOAD");
      const keys = Object.keys(body);
      if (keys.length === 0) return reply(200, "AUTH_VERIFIED", {
        authenticated: true, mode: "diagnostic", project: "UNISON", module: "Data Guardian"
      });
      const probe = keys.length === 1 && body.action === "rate_probe";
      const verify = keys.length === 2 && body.action === "verify_password" &&
        keys.includes("password") && typeof body.password === "string";
      if (!probe && !verify) return reply(400, "UNEXPECTED_PAYLOAD");
      const url = Deno.env.get("SUPABASE_URL");
      const adminKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
      const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
      if (url !== "https://pqbdspoykpzezgwylorb.supabase.co" || !adminKey || !anonKey)
        return reply(503, "LAB_CONFIGURATION_REQUIRED");
      if (user.email !== "guardian-lab@example.com")
        return reply(403, "LAB_ACCOUNT_REQUIRED");
      if (verify && (!body.password.length || body.password.length > 1024))
        return reply(400, "PASSWORD_REQUIRED");
      const admin = createClient(url, adminKey, options);
      const reserved = await admin.rpc("reserve_identity_attempt", { account_id: user.id });
      if (reserved.error) return reply(503, "LIMITER_UNAVAILABLE");
      if (reserved.data !== true) return reply(429, "IDENTITY_RATE_LIMIT");
      if (probe) return reply(200, "ATTEMPT_RESERVED");
      const isolated = createClient(url, anonKey, options);
      const result = await isolated.auth.signInWithPassword({
        email: user.email, password: body.password
      });
      if (result.error) {
        if (result.error.status === 429) return reply(429, "AUTH_RATE_LIMIT");
        if (result.error.code === "invalid_credentials") return reply(403, "PASSWORD_REJECTED");
        return reply(503, "AUTH_CHECK_UNAVAILABLE");
      }
      const matches = result.data.user?.id === user.id && !!result.data.session;
      if (!result.data.session) return reply(503, "AUTH_CHECK_UNAVAILABLE");
      const logout = await isolated.auth.signOut({ scope: "local" });
      if (logout.error) return reply(503, "TEMP_SESSION_CLEANUP_FAILED");
      if (!matches) return reply(403, "IDENTITY_MISMATCH");
      return reply(200, "PASSWORD_VERIFIED", { authenticated: true, reauthenticated: true });
    } catch {
      return reply(503, "DIAGNOSTIC_UNAVAILABLE");
    }
  }),
};
