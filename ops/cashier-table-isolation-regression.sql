-- Read-only regression; run as database administrator in a transaction.
BEGIN;
DO $$ DECLARE u record; n int; tested int:=0; BEGIN
FOR u IN SELECT id,branch_id FROM public.profiles WHERE role='kasir' AND active LOOP
 PERFORM set_config('request.jwt.claim.sub',u.id::text,true);
 EXECUTE 'SET LOCAL ROLE authenticated';
 IF auth.uid() IS DISTINCT FROM u.id OR current_user <> 'authenticated' THEN RAISE EXCEPTION 'Invalid test identity'; END IF;
 SELECT count(*) INTO n FROM public.sales WHERE branch_id IS DISTINCT FROM u.branch_id OR cashier_id IS DISTINCT FROM u.id;
 IF n<>0 THEN RAISE EXCEPTION 'Sales isolation failed'; END IF;
 SELECT count(*) INTO n FROM public.profiles WHERE id<>u.id;
 IF n<>0 THEN RAISE EXCEPTION 'Profile isolation failed'; END IF;
 SELECT count(*) INTO n FROM public.expenses;
 IF n<>0 THEN RAISE EXCEPTION 'Expense isolation failed'; END IF;
 EXECUTE 'RESET ROLE';
 tested:=tested+1;
END LOOP;
IF tested<2 THEN RAISE EXCEPTION 'Insufficient cashier fixtures'; END IF;
PERFORM set_config('inu.test_count',tested::text,true);
END $$;
SELECT current_setting('inu.test_count') AS cashiers_passed;
ROLLBACK;
