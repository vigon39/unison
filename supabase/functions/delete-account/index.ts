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

      return Response.json({
        project: "UNISON",
        module: "Data Guardian",
        version: "0.1",
        authenticated: true,
        mode: "diagnostic",
        deletion_enabled: false,
        message: "Authorization verified"
      });
    }
  ),
};
