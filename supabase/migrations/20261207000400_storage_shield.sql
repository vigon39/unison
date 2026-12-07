-- LAB application confirmed by operator; tests pending.
BEGIN;
CREATE OR REPLACE FUNCTION public.owns_portrait(object_path text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
 SELECT public.is_account_active(auth.uid())
 AND coalesce(public.valid_portrait_path(object_path),false)
 AND split_part(object_path,'/',1)=auth.uid()::text
 AND EXISTS (SELECT 1 FROM public.profiles p WHERE p.id=auth.uid());
$$;
CREATE OR REPLACE FUNCTION public.can_view_portrait(object_path text)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE viewer uuid := auth.uid(); photo_owner uuid;
BEGIN
 IF NOT public.is_account_active(viewer)
 OR NOT coalesce(public.valid_portrait_path(object_path),false) THEN RETURN false; END IF;
 photo_owner := split_part(object_path,'/',1)::uuid;
 IF NOT public.is_account_active(photo_owner) THEN RETURN false; END IF;
 IF NOT EXISTS (SELECT 1 FROM public.profiles p WHERE p.id=viewer) THEN RETURN false; END IF;
 IF viewer=photo_owner THEN RETURN true; END IF;
 IF NOT EXISTS (SELECT 1 FROM public.profiles p WHERE p.id=photo_owner AND p.is_discoverable=true) THEN RETURN false; END IF;
 IF EXISTS (SELECT 1 FROM public.user_blocks b WHERE
 (b.user_id=viewer AND b.blocked_user_id=photo_owner) OR
 (b.user_id=photo_owner AND b.blocked_user_id=viewer)) THEN RETURN false; END IF;
 RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION public.owns_portrait(text),public.can_view_portrait(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.owns_portrait(text),public.can_view_portrait(text) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
