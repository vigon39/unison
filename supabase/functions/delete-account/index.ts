import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "jsr:@supabase/server@1";

// Diagnostic only. No destructive operations.
export default {
  fetch: withSupabase(
    { auth: "user" },
    async (req, ctx) => {
      if (req.method !== "POST") {
        return Response.json(
          { error: "Method not allowed" },
          { status: 405 }
        );
      }

      const { data, error } =
        await ctx.supabase.auth.getUser();

      if (error || !data.user) {
        return Response.json(
          { error: "Unauthorized" },
          { status: 401 }
        );
      }

      // Only an empty JSON object is accepted in this diagnostic.
      const body = await req.json().catch(() => null);
      if (!body || typeof body !== "object" ||
          Array.isArray(body) || Object.keys(body).length !== 0) {
        return Response.json(
          { code: "UNEXPECTED_PAYLOAD", deletion_enabled: false },
          { status: 400 }
        );
      }

      return Response.json({
        project: "UNISON",
        module: "Data Guardian",
        version: "0.2",
        authenticated: true,
        mode: "diagnostic",
        deletion_enabled: false,
        message: "Authorization verified"
      });
    }
  ),
};
