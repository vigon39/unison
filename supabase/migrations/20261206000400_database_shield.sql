-- LAB first. Operator reported successful execution. Behavioral tests pending.
BEGIN;

CREATE POLICY "Account guard profiles"
ON public.profiles
AS RESTRICTIVE
FOR ALL TO authenticated
USING ((SELECT public.current_account_active()))
WITH CHECK ((SELECT public.current_account_active()));

CREATE POLICY "Account guard music DNA"
ON public.music_dna
AS RESTRICTIVE
FOR ALL TO authenticated
USING ((SELECT public.current_account_active()))
WITH CHECK ((SELECT public.current_account_active()));

CREATE POLICY "Account guard favorite artists"
ON public.favorite_artists
AS RESTRICTIVE
FOR ALL TO authenticated
USING ((SELECT public.current_account_active()))
WITH CHECK ((SELECT public.current_account_active()));

CREATE POLICY "Account guard hidden profiles"
ON public.hidden_profiles
AS RESTRICTIVE
FOR ALL TO authenticated
USING ((SELECT public.current_account_active()))
WITH CHECK ((SELECT public.current_account_active()));

CREATE POLICY "Account guard user blocks"
ON public.user_blocks
AS RESTRICTIVE
FOR ALL TO authenticated
USING ((SELECT public.current_account_active()))
WITH CHECK ((SELECT public.current_account_active()));

CREATE POLICY "Account guard user reports"
ON public.user_reports
AS RESTRICTIVE
FOR ALL TO authenticated
USING ((SELECT public.current_account_active()))
WITH CHECK ((SELECT public.current_account_active()));

NOTIFY pgrst, 'reload schema';
COMMIT;
