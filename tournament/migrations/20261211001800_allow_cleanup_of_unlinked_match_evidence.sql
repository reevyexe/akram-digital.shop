-- Let a fixture participant remove only their own evidence upload when
-- the report insert failed. Once a report references the object, it is immutable.
DROP POLICY IF EXISTS uploader_remove_unlinked_evidence ON storage.objects;

CREATE POLICY uploader_remove_unlinked_evidence
ON storage.objects
FOR DELETE
TO authenticated
USING (
  bucket_id = 'arena-match-evidence'
  AND (SELECT private.has_active_session())
  AND split_part(name, '/', 2) = (SELECT auth.uid())::text
  AND split_part(name, '/', 3) <> ''
  AND split_part(name, '/', 4) = ''
  AND EXISTS (
    SELECT 1
    FROM public.matches m
    WHERE m.id::text = split_part(objects.name, '/', 1)
      AND (
        m.player_1 = (SELECT auth.uid())
        OR m.player_2 = (SELECT auth.uid())
      )
  )
  AND NOT EXISTS (
    SELECT 1
    FROM public.match_reports r
    WHERE r.screenshot_path = objects.name
  )
);
