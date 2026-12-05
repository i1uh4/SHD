-- Тест рассчитан на полный неизменённый снимок tpch.tiny
-- Выбираем заказ из реальных данных, чтобы тест работал для любой даты снимка

\echo Checking link counts and repeat load
CALL dds.load_tpch(NULL);
DO $check$
DECLARE
    pair record;
    expected bigint;
    actual bigint;
BEGIN
    FOR pair IN
        SELECT * FROM (VALUES
            ('nation','link_nation_region'), ('customer','link_customer_nation'),
            ('supplier','link_supplier_nation'), ('orders','link_order_customer'),
            ('partsupp','link_part_supplier'), ('lineitem','link_line_supply'),
            ('region','sat_region'), ('nation','sat_nation'), ('customer','sat_customer'),
            ('supplier','sat_supplier'), ('part','sat_part'), ('orders','sat_orders'),
            ('partsupp','sat_partsupp'), ('lineitem','sat_lineitem')
        ) AS mapping(src, dst)
    LOOP
        EXECUTE format('SELECT count(*) FROM stg_tpch.%I', pair.src) INTO expected;
        EXECUTE format('SELECT count(*) FROM dds.%I', pair.dst) INTO actual;
        IF actual <> expected OR expected = 0 THEN
            RAISE EXCEPTION '%: expected %, got %', pair.dst, expected, actual;
        END IF;
    END LOOP;
END;
$check$;

\echo Checking daily selection and satellite history in a rolled-back transaction
BEGIN;
CREATE TEMP TABLE probe ON COMMIT DROP AS
SELECT o.orderkey, o.orderdate, h.order_id, o.comment || ' [test]' AS changed_comment
FROM stg_tpch.orders o
JOIN dds.hub_order h USING (orderkey)
ORDER BY o.orderkey LIMIT 1;

UPDATE stg_tpch.orders o SET comment = p.changed_comment
FROM probe p WHERE o.orderkey = p.orderkey;

SAVEPOINT before_day;
DO $check$
DECLARE
    p probe%ROWTYPE;
BEGIN
    SELECT * INTO STRICT p FROM probe;
    CALL dds.load_tpch(p.orderdate + 1);
    IF (SELECT count(*) FROM dds.sat_orders WHERE order_id = p.order_id) <> 1 THEN
        RAISE EXCEPTION 'A different order day loaded the changed order %', p.orderkey;
    END IF;
END;
$check$;
ROLLBACK TO before_day;

DO $check$
DECLARE
    p probe%ROWTYPE;
BEGIN
    SELECT * INTO STRICT p FROM probe;
    CALL dds.load_tpch(p.orderdate);
    IF (SELECT count(*) FROM dds.sat_orders WHERE order_id = p.order_id) <> 2
       OR (SELECT comment FROM dds.sat_orders WHERE order_id = p.order_id
           ORDER BY load_ts DESC LIMIT 1) IS DISTINCT FROM p.changed_comment THEN
        RAISE EXCEPTION 'Missing new satellite version for order %', p.orderkey;
    END IF;
END;
$check$;
ROLLBACK;
