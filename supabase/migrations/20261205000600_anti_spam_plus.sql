-- UNISON v0.8.7.2 Anti-Spam Plus. LAB first.
BEGIN;
-- Preserve the existing report INSERT policy and column grants.
CREATE INDEX IF NOT EXISTS user_reports_reporter_created_idx
 ON public.user_reports(reporter_id,created_at DESC);
CREATE FUNCTION public.guard_music_report()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid(); ts timestamptz;
BEGIN
 IF me IS NULL OR NEW.reporter_id IS DISTINCT FROM me OR NEW.reported_user_id IS NULL OR NEW.reported_user_id=me THEN
  RAISE EXCEPTION 'Action unavailable';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('music-report:'||me::text,0));
 ts:=clock_timestamp();
 -- A duplicate retains the existing unique-constraint behavior.
 IF EXISTS(SELECT 1 FROM public.user_reports r WHERE r.reporter_id=me AND r.reported_user_id=NEW.reported_user_id AND r.reason=NEW.reason) THEN
  RAISE EXCEPTION 'Duplicate report' USING ERRCODE='23505';
 END IF;
 IF (SELECT count(*) FROM public.user_reports r WHERE r.reporter_id=me AND r.created_at>ts-interval '24 hours')>=10 THEN
  RAISE EXCEPTION 'Report rate limit';
 END IF;
 NEW.created_at:=ts;
 RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION public.guard_music_report() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER music_report_rate_guard BEFORE INSERT ON public.user_reports
 FOR EACH ROW EXECUTE FUNCTION public.guard_music_report();
-- Cleanup rate events only; never erase reports, messages, or greetings here.
CREATE INDEX IF NOT EXISTS music_rate_events_expiry_idx ON public.music_rate_events(created_at);
CREATE FUNCTION public.cleanup_music_rate_events()
RETURNS bigint LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE removed bigint;
BEGIN
 DELETE FROM public.music_rate_events WHERE created_at<=clock_timestamp()-interval '48 hours';
 GET DIAGNOSTICS removed=ROW_COUNT;
 RETURN removed;
END; $$;
REVOKE ALL ON FUNCTION public.cleanup_music_rate_events() FROM PUBLIC,anon,authenticated;
-- One initial cleanup; schedule separately only if pg_cron is available.
SELECT public.cleanup_music_rate_events();
NOTIFY pgrst,'reload schema';
COMMIT;
