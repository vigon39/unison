-- UNISON v0.8.3 Music DNA Plus: voluntary Live DNA sharing
-- Apply to LAB first, after Music Shield.
BEGIN;
ALTER TABLE public.music_dna
 ADD COLUMN IF NOT EXISTS share_live_dna boolean NOT NULL DEFAULT false;
CREATE OR REPLACE FUNCTION public.get_shared_live_dna(target_id uuid)
RETURNS text[]
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$
 SELECT CASE WHEN m.share_live_dna THEN
   ARRAY(SELECT left(btrim(a.name),120)
         FROM unnest(coalesce(m.live_artists,ARRAY[]::text[])) WITH ORDINALITY AS a(name,position)
         WHERE a.name IS NOT NULL AND btrim(a.name)<>''
         ORDER BY a.position LIMIT 50)
   ELSE NULL::text[] END
 FROM public.music_dna m
 WHERE m.user_id=target_id
   AND auth.uid() IS NOT NULL AND target_id<>auth.uid()
   AND EXISTS(SELECT 1 FROM public.discover_people() p WHERE p.user_id=target_id);
$$;
REVOKE ALL ON FUNCTION public.get_shared_live_dna(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_shared_live_dna(uuid) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
