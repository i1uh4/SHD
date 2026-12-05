-- Хабы содержат исходный бизнес-ключ и внутренний ключ IDENTITY.
-- Отдельная позиция идентифицируется парой (orderkey, linenumber).
-- Линки: страна—регион, покупатель—страна, поставщик—страна, заказ—покупатель,
-- товар—поставщик и позиция—заказ—товар—поставщик
-- Последняя связь сохраняет состав позиции
-- Две позиции одного заказа могут иметь одинаковый товар
-- Сателлиты хабов хранят атрибуты сущностей. Стоимость и остаток предложения
-- поставщика относятся к линку товар—поставщик. Время load_ts фиксирует
-- поступление версии в DDS. Бизнес-даты заказа и отгрузки хранятся отдельно.

-- 1. Однократная копия детерминированного набора tiny в PostgreSQL
CREATE SCHEMA IF NOT EXISTS postgresql.stg_tpch;
CREATE SCHEMA IF NOT EXISTS postgresql.dds;

CREATE TABLE IF NOT EXISTS postgresql.stg_tpch.region AS
SELECT regionkey,
       name,
       comment
FROM tpch.tiny.region;

CREATE TABLE IF NOT EXISTS postgresql.stg_tpch.nation AS
SELECT nationkey,
       regionkey,
       name,
       comment
FROM tpch.tiny.nation;

CREATE TABLE IF NOT EXISTS postgresql.stg_tpch.customer AS
SELECT custkey,
       nationkey,
       name,
       address,
       phone,
       CAST(acctbal AS decimal(15,2)) AS acctbal,
       mktsegment,
       comment
FROM tpch.tiny.customer;

CREATE TABLE IF NOT EXISTS postgresql.stg_tpch.supplier AS
SELECT suppkey,
       nationkey,
       name,
       address,
       phone,
       CAST(acctbal AS decimal(15,2)) AS acctbal,
       comment
FROM tpch.tiny.supplier;

CREATE TABLE IF NOT EXISTS postgresql.stg_tpch.part AS
SELECT partkey,
       name,
       mfgr,
       brand,
       type,
       size,
       container,
       CAST(retailprice AS decimal(15,2)) AS retailprice,
       comment
FROM tpch.tiny.part;

CREATE TABLE IF NOT EXISTS postgresql.stg_tpch.orders AS
SELECT orderkey,
       custkey,
       orderstatus,
       CAST(totalprice AS decimal(15,2)) AS totalprice,
       orderdate,
       orderpriority,
       clerk,
       shippriority,
       comment
FROM tpch.tiny.orders;

CREATE TABLE IF NOT EXISTS postgresql.stg_tpch.partsupp AS
SELECT partkey,
       suppkey,
       availqty,
       CAST(supplycost AS decimal(15,2)) AS supplycost,
       comment
FROM tpch.tiny.partsupp;

CREATE TABLE IF NOT EXISTS postgresql.stg_tpch.lineitem AS
SELECT orderkey,
       linenumber,
       partkey,
       suppkey,
       CAST(quantity AS decimal(15,2)) AS quantity,
       CAST(extendedprice AS decimal(15,2)) AS extendedprice,
       CAST(discount AS decimal(15,2)) AS discount,
       CAST(tax AS decimal(15,2)) AS tax,
       returnflag,
       linestatus,
       shipdate,
       commitdate,
       receiptdate,
       shipinstruct,
       shipmode,
       comment
FROM tpch.tiny.lineitem;

-- 2. Таблицы DDS
CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.hub_region (
    region_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    regionkey bigint NOT NULL,
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (regionkey)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.hub_nation (
    nation_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nationkey bigint NOT NULL,
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (nationkey)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.hub_customer (
    customer_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    custkey bigint NOT NULL,
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (custkey)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.hub_supplier (
    supplier_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    suppkey bigint NOT NULL,
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (suppkey)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.hub_part (
    part_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    partkey bigint NOT NULL,
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (partkey)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.hub_order (
    order_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    orderkey bigint NOT NULL,
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (orderkey)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.hub_order_line (
    order_line_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    orderkey bigint NOT NULL,
    linenumber integer NOT NULL,
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (orderkey, linenumber)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.link_nation_region (
    nation_region_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nation_id bigint NOT NULL REFERENCES dds.hub_nation (nation_id),
    region_id bigint NOT NULL REFERENCES dds.hub_region (region_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (nation_id, region_id)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.link_customer_nation (
    customer_nation_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id bigint NOT NULL REFERENCES dds.hub_customer (customer_id),
    nation_id bigint NOT NULL REFERENCES dds.hub_nation (nation_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (customer_id, nation_id)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.link_supplier_nation (
    supplier_nation_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    supplier_id bigint NOT NULL REFERENCES dds.hub_supplier (supplier_id),
    nation_id bigint NOT NULL REFERENCES dds.hub_nation (nation_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (supplier_id, nation_id)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.link_order_customer (
    order_customer_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id bigint NOT NULL REFERENCES dds.hub_order (order_id),
    customer_id bigint NOT NULL REFERENCES dds.hub_customer (customer_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (order_id, customer_id)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.link_part_supplier (
    part_supplier_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    part_id bigint NOT NULL REFERENCES dds.hub_part (part_id),
    supplier_id bigint NOT NULL REFERENCES dds.hub_supplier (supplier_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (part_id, supplier_id)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.link_line_supply (
    line_supply_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_line_id bigint NOT NULL REFERENCES dds.hub_order_line (order_line_id),
    order_id bigint NOT NULL REFERENCES dds.hub_order (order_id),
    part_id bigint NOT NULL REFERENCES dds.hub_part (part_id),
    supplier_id bigint NOT NULL REFERENCES dds.hub_supplier (supplier_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (order_line_id, order_id, part_id, supplier_id)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.sat_region (
    region_id bigint NOT NULL REFERENCES dds.hub_region (region_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    name text NOT NULL,
    comment text NOT NULL,
    PRIMARY KEY (region_id, load_ts)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.sat_nation (
    nation_id bigint NOT NULL REFERENCES dds.hub_nation (nation_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    name text NOT NULL,
    comment text NOT NULL,
    PRIMARY KEY (nation_id, load_ts)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.sat_customer (
    customer_id bigint NOT NULL REFERENCES dds.hub_customer (customer_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    name text NOT NULL,
    address text NOT NULL,
    phone text NOT NULL,
    acctbal numeric(15,2) NOT NULL,
    mktsegment text NOT NULL,
    comment text NOT NULL,
    PRIMARY KEY (customer_id, load_ts)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.sat_supplier (
    supplier_id bigint NOT NULL REFERENCES dds.hub_supplier (supplier_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    name text NOT NULL,
    address text NOT NULL,
    phone text NOT NULL,
    acctbal numeric(15,2) NOT NULL,
    comment text NOT NULL,
    PRIMARY KEY (supplier_id, load_ts)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.sat_part (
    part_id bigint NOT NULL REFERENCES dds.hub_part (part_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    name text NOT NULL,
    mfgr text NOT NULL,
    brand text NOT NULL,
    type text NOT NULL,
    size integer NOT NULL,
    container text NOT NULL,
    retailprice numeric(15,2) NOT NULL,
    comment text NOT NULL,
    PRIMARY KEY (part_id, load_ts)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.sat_orders (
    order_id bigint NOT NULL REFERENCES dds.hub_order (order_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    orderstatus text NOT NULL,
    totalprice numeric(15,2) NOT NULL,
    orderdate date NOT NULL,
    orderpriority text NOT NULL,
    clerk text NOT NULL,
    shippriority integer NOT NULL,
    comment text NOT NULL,
    PRIMARY KEY (order_id, load_ts)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.sat_partsupp (
    part_supplier_id bigint NOT NULL REFERENCES dds.link_part_supplier (part_supplier_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    availqty integer NOT NULL,
    supplycost numeric(15,2) NOT NULL,
    comment text NOT NULL,
    PRIMARY KEY (part_supplier_id, load_ts)
)');

CALL postgresql.system.execute('CREATE TABLE IF NOT EXISTS dds.sat_lineitem (
    order_line_id bigint NOT NULL REFERENCES dds.hub_order_line (order_line_id),
    load_ts timestamptz NOT NULL,
    record_source text NOT NULL,
    quantity numeric(15,2) NOT NULL,
    extendedprice numeric(15,2) NOT NULL,
    discount numeric(15,2) NOT NULL,
    tax numeric(15,2) NOT NULL,
    returnflag text NOT NULL,
    linestatus text NOT NULL,
    shipdate date NOT NULL,
    commitdate date NOT NULL,
    receiptdate date NOT NULL,
    shipinstruct text NOT NULL,
    shipmode text NOT NULL,
    comment text NOT NULL,
    PRIMARY KEY (order_line_id, load_ts)
)');

-- 3. Одна транзакция PostgreSQL на весь пакет
CALL postgresql.system.execute('CREATE OR REPLACE PROCEDURE dds.load_tpch(p_order_day date)
LANGUAGE plpgsql AS $load$
DECLARE
    v_load_ts timestamptz;
BEGIN
    -- Сериализация загрузок сохраняет порядок версий при параллельных вызовах.
    PERFORM pg_advisory_xact_lock(81002, 1);
    v_load_ts := clock_timestamp();

    CREATE TEMP TABLE batch_orders ON COMMIT DROP AS
    SELECT s.* FROM stg_tpch.orders s
    WHERE p_order_day IS NULL OR s.orderdate = p_order_day;

    CREATE TEMP TABLE batch_lineitem ON COMMIT DROP AS
    SELECT s.* FROM stg_tpch.lineitem s
    WHERE p_order_day IS NULL OR EXISTS (SELECT 1 FROM batch_orders b WHERE b.orderkey = s.orderkey);

    CREATE TEMP TABLE batch_partsupp ON COMMIT DROP AS
    SELECT s.* FROM stg_tpch.partsupp s
    WHERE p_order_day IS NULL OR EXISTS (SELECT 1 FROM batch_lineitem b WHERE (b.partkey, b.suppkey) = (s.partkey, s.suppkey));

    CREATE TEMP TABLE batch_part ON COMMIT DROP AS
    SELECT s.* FROM stg_tpch.part s
    WHERE p_order_day IS NULL OR EXISTS (SELECT 1 FROM batch_partsupp b WHERE b.partkey = s.partkey);

    CREATE TEMP TABLE batch_supplier ON COMMIT DROP AS
    SELECT s.* FROM stg_tpch.supplier s
    WHERE p_order_day IS NULL OR EXISTS (SELECT 1 FROM batch_partsupp b WHERE b.suppkey = s.suppkey);

    CREATE TEMP TABLE batch_customer ON COMMIT DROP AS
    SELECT s.* FROM stg_tpch.customer s
    WHERE p_order_day IS NULL OR EXISTS (SELECT 1 FROM batch_orders b WHERE b.custkey = s.custkey);

    CREATE TEMP TABLE batch_nation ON COMMIT DROP AS
    SELECT s.* FROM stg_tpch.nation s
    WHERE p_order_day IS NULL OR EXISTS (SELECT 1 FROM batch_customer b WHERE b.nationkey = s.nationkey)
       OR EXISTS (SELECT 1 FROM batch_supplier b WHERE b.nationkey = s.nationkey);

    CREATE TEMP TABLE batch_region ON COMMIT DROP AS
    SELECT s.* FROM stg_tpch.region s
    WHERE p_order_day IS NULL OR EXISTS (SELECT 1 FROM batch_nation b WHERE b.regionkey = s.regionkey);

    INSERT INTO dds.hub_region (regionkey, load_ts, record_source)
    SELECT regionkey, v_load_ts, ''tpch.tiny.region'' FROM batch_region
    ON CONFLICT (regionkey) DO NOTHING;

    INSERT INTO dds.hub_nation (nationkey, load_ts, record_source)
    SELECT nationkey, v_load_ts, ''tpch.tiny.nation'' FROM batch_nation
    ON CONFLICT (nationkey) DO NOTHING;

    INSERT INTO dds.hub_customer (custkey, load_ts, record_source)
    SELECT custkey, v_load_ts, ''tpch.tiny.customer'' FROM batch_customer
    ON CONFLICT (custkey) DO NOTHING;

    INSERT INTO dds.hub_supplier (suppkey, load_ts, record_source)
    SELECT suppkey, v_load_ts, ''tpch.tiny.supplier'' FROM batch_supplier
    ON CONFLICT (suppkey) DO NOTHING;

    INSERT INTO dds.hub_part (partkey, load_ts, record_source)
    SELECT partkey, v_load_ts, ''tpch.tiny.part'' FROM batch_part
    ON CONFLICT (partkey) DO NOTHING;

    INSERT INTO dds.hub_order (orderkey, load_ts, record_source)
    SELECT orderkey, v_load_ts, ''tpch.tiny.orders'' FROM batch_orders
    ON CONFLICT (orderkey) DO NOTHING;

    INSERT INTO dds.hub_order_line (orderkey, linenumber, load_ts, record_source)
    SELECT orderkey, linenumber, v_load_ts, ''tpch.tiny.lineitem'' FROM batch_lineitem
    ON CONFLICT (orderkey, linenumber) DO NOTHING;

    INSERT INTO dds.link_nation_region (nation_id, region_id, load_ts, record_source)
    SELECT nation.nation_id, region.region_id, v_load_ts, ''tpch.tiny.nation''
    FROM batch_nation s
    JOIN dds.hub_nation nation ON nation.nationkey = s.nationkey
    JOIN dds.hub_region region ON region.regionkey = s.regionkey
    ON CONFLICT (nation_id, region_id) DO NOTHING;

    INSERT INTO dds.link_customer_nation (customer_id, nation_id, load_ts, record_source)
    SELECT customer.customer_id, nation.nation_id, v_load_ts, ''tpch.tiny.customer''
    FROM batch_customer s
    JOIN dds.hub_customer customer ON customer.custkey = s.custkey
    JOIN dds.hub_nation nation ON nation.nationkey = s.nationkey
    ON CONFLICT (customer_id, nation_id) DO NOTHING;

    INSERT INTO dds.link_supplier_nation (supplier_id, nation_id, load_ts, record_source)
    SELECT supplier.supplier_id, nation.nation_id, v_load_ts, ''tpch.tiny.supplier''
    FROM batch_supplier s
    JOIN dds.hub_supplier supplier ON supplier.suppkey = s.suppkey
    JOIN dds.hub_nation nation ON nation.nationkey = s.nationkey
    ON CONFLICT (supplier_id, nation_id) DO NOTHING;

    INSERT INTO dds.link_order_customer (order_id, customer_id, load_ts, record_source)
    SELECT orders.order_id, customer.customer_id, v_load_ts, ''tpch.tiny.orders''
    FROM batch_orders s
    JOIN dds.hub_order orders ON orders.orderkey = s.orderkey
    JOIN dds.hub_customer customer ON customer.custkey = s.custkey
    ON CONFLICT (order_id, customer_id) DO NOTHING;

    INSERT INTO dds.link_part_supplier (part_id, supplier_id, load_ts, record_source)
    SELECT part.part_id, supplier.supplier_id, v_load_ts, ''tpch.tiny.partsupp''
    FROM batch_partsupp s
    JOIN dds.hub_part part ON part.partkey = s.partkey
    JOIN dds.hub_supplier supplier ON supplier.suppkey = s.suppkey
    ON CONFLICT (part_id, supplier_id) DO NOTHING;

    INSERT INTO dds.link_line_supply (order_line_id, order_id, part_id, supplier_id, load_ts, record_source)
    SELECT lineitem.order_line_id, orders.order_id, part.part_id, supplier.supplier_id, v_load_ts, ''tpch.tiny.lineitem''
    FROM batch_lineitem s
    JOIN dds.hub_order_line lineitem ON lineitem.orderkey = s.orderkey AND lineitem.linenumber = s.linenumber
    JOIN dds.hub_order orders ON orders.orderkey = s.orderkey
    JOIN dds.hub_part part ON part.partkey = s.partkey
    JOIN dds.hub_supplier supplier ON supplier.suppkey = s.suppkey
    ON CONFLICT (order_line_id, order_id, part_id, supplier_id) DO NOTHING;

    INSERT INTO dds.sat_region (region_id, load_ts, record_source,
        name, comment)
    SELECT h.region_id, v_load_ts, ''tpch.tiny.region'',
           s.name, s.comment
    FROM batch_region s
    JOIN dds.hub_region h ON h.regionkey = s.regionkey
    LEFT JOIN LATERAL (
        SELECT t.* FROM dds.sat_region t
        WHERE t.region_id = h.region_id
        ORDER BY t.load_ts DESC LIMIT 1
    ) prev ON true
    WHERE prev.region_id IS NULL
       OR ROW(prev.name, prev.comment)
          IS DISTINCT FROM ROW(s.name, s.comment);

    INSERT INTO dds.sat_nation (nation_id, load_ts, record_source,
        name, comment)
    SELECT h.nation_id, v_load_ts, ''tpch.tiny.nation'',
           s.name, s.comment
    FROM batch_nation s
    JOIN dds.hub_nation h ON h.nationkey = s.nationkey
    LEFT JOIN LATERAL (
        SELECT t.* FROM dds.sat_nation t
        WHERE t.nation_id = h.nation_id
        ORDER BY t.load_ts DESC LIMIT 1
    ) prev ON true
    WHERE prev.nation_id IS NULL
       OR ROW(prev.name, prev.comment)
          IS DISTINCT FROM ROW(s.name, s.comment);

    INSERT INTO dds.sat_customer (customer_id, load_ts, record_source,
        name, address, phone, acctbal, mktsegment, comment)
    SELECT h.customer_id, v_load_ts, ''tpch.tiny.customer'',
           s.name, s.address, s.phone, s.acctbal, s.mktsegment, s.comment
    FROM batch_customer s
    JOIN dds.hub_customer h ON h.custkey = s.custkey
    LEFT JOIN LATERAL (
        SELECT t.* FROM dds.sat_customer t
        WHERE t.customer_id = h.customer_id
        ORDER BY t.load_ts DESC LIMIT 1
    ) prev ON true
    WHERE prev.customer_id IS NULL
       OR ROW(prev.name, prev.address, prev.phone, prev.acctbal, prev.mktsegment, prev.comment)
          IS DISTINCT FROM ROW(s.name, s.address, s.phone, s.acctbal, s.mktsegment, s.comment);

    INSERT INTO dds.sat_supplier (supplier_id, load_ts, record_source,
        name, address, phone, acctbal, comment)
    SELECT h.supplier_id, v_load_ts, ''tpch.tiny.supplier'',
           s.name, s.address, s.phone, s.acctbal, s.comment
    FROM batch_supplier s
    JOIN dds.hub_supplier h ON h.suppkey = s.suppkey
    LEFT JOIN LATERAL (
        SELECT t.* FROM dds.sat_supplier t
        WHERE t.supplier_id = h.supplier_id
        ORDER BY t.load_ts DESC LIMIT 1
    ) prev ON true
    WHERE prev.supplier_id IS NULL
       OR ROW(prev.name, prev.address, prev.phone, prev.acctbal, prev.comment)
          IS DISTINCT FROM ROW(s.name, s.address, s.phone, s.acctbal, s.comment);

    INSERT INTO dds.sat_part (part_id, load_ts, record_source,
        name, mfgr, brand, type, size, container, retailprice, comment)
    SELECT h.part_id, v_load_ts, ''tpch.tiny.part'',
           s.name, s.mfgr, s.brand, s.type, s.size, s.container, s.retailprice, s.comment
    FROM batch_part s
    JOIN dds.hub_part h ON h.partkey = s.partkey
    LEFT JOIN LATERAL (
        SELECT t.* FROM dds.sat_part t
        WHERE t.part_id = h.part_id
        ORDER BY t.load_ts DESC LIMIT 1
    ) prev ON true
    WHERE prev.part_id IS NULL
       OR ROW(prev.name, prev.mfgr, prev.brand, prev.type, prev.size, prev.container, prev.retailprice, prev.comment)
          IS DISTINCT FROM ROW(s.name, s.mfgr, s.brand, s.type, s.size, s.container, s.retailprice, s.comment);

    INSERT INTO dds.sat_orders (order_id, load_ts, record_source,
        orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment)
    SELECT h.order_id, v_load_ts, ''tpch.tiny.orders'',
           s.orderstatus, s.totalprice, s.orderdate, s.orderpriority, s.clerk, s.shippriority, s.comment
    FROM batch_orders s
    JOIN dds.hub_order h ON h.orderkey = s.orderkey
    LEFT JOIN LATERAL (
        SELECT t.* FROM dds.sat_orders t
        WHERE t.order_id = h.order_id
        ORDER BY t.load_ts DESC LIMIT 1
    ) prev ON true
    WHERE prev.order_id IS NULL
       OR ROW(prev.orderstatus, prev.totalprice, prev.orderdate, prev.orderpriority, prev.clerk, prev.shippriority, prev.comment)
          IS DISTINCT FROM ROW(s.orderstatus, s.totalprice, s.orderdate, s.orderpriority, s.clerk, s.shippriority, s.comment);

    INSERT INTO dds.sat_partsupp (part_supplier_id, load_ts, record_source,
        availqty, supplycost, comment)
    SELECT h.part_supplier_id, v_load_ts, ''tpch.tiny.partsupp'',
           s.availqty, s.supplycost, s.comment
    FROM batch_partsupp s
    JOIN dds.hub_part p ON p.partkey = s.partkey
    JOIN dds.hub_supplier v ON v.suppkey = s.suppkey
    JOIN dds.link_part_supplier h ON h.part_id = p.part_id AND h.supplier_id = v.supplier_id
    LEFT JOIN LATERAL (
        SELECT t.* FROM dds.sat_partsupp t
        WHERE t.part_supplier_id = h.part_supplier_id
        ORDER BY t.load_ts DESC LIMIT 1
    ) prev ON true
    WHERE prev.part_supplier_id IS NULL
       OR ROW(prev.availqty, prev.supplycost, prev.comment)
          IS DISTINCT FROM ROW(s.availqty, s.supplycost, s.comment);

    INSERT INTO dds.sat_lineitem (order_line_id, load_ts, record_source,
        quantity, extendedprice, discount, tax, returnflag, linestatus, shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment)
    SELECT h.order_line_id, v_load_ts, ''tpch.tiny.lineitem'',
           s.quantity, s.extendedprice, s.discount, s.tax, s.returnflag, s.linestatus, s.shipdate, s.commitdate, s.receiptdate, s.shipinstruct, s.shipmode, s.comment
    FROM batch_lineitem s
    JOIN dds.hub_order_line h ON h.orderkey = s.orderkey AND h.linenumber = s.linenumber
    LEFT JOIN LATERAL (
        SELECT t.* FROM dds.sat_lineitem t
        WHERE t.order_line_id = h.order_line_id
        ORDER BY t.load_ts DESC LIMIT 1
    ) prev ON true
    WHERE prev.order_line_id IS NULL
       OR ROW(prev.quantity, prev.extendedprice, prev.discount, prev.tax, prev.returnflag, prev.linestatus, prev.shipdate, prev.commitdate, prev.receiptdate, prev.shipinstruct, prev.shipmode, prev.comment)
          IS DISTINCT FROM ROW(s.quantity, s.extendedprice, s.discount, s.tax, s.returnflag, s.linestatus, s.shipdate, s.commitdate, s.receiptdate, s.shipinstruct, s.shipmode, s.comment);
END;
$load$');

-- 4. По умолчанию выполняется полная загрузка.
-- Чтобы загрузить только один день, необходимо проставить конкретную дату в параметры вызова процедуры
-- После установки объектов достаточно выполнять один CALL.
-- Дата относится к orders.orderdate. Справочники без дат выбираются по
-- ссылкам заказов и позиций. День без заказов даёт пустой пакет.
CALL postgresql.system.execute('CALL dds.load_tpch(NULL)');

-- 5. После полной загрузки ожидаем, что получим нулевую разницу в строках.
-- Если запускать частичную загрузку, то вернется кол-во строк, необходимые для дозагрузки
SELECT source_table, source_rows, dds_rows, source_rows - dds_rows AS difference
FROM (
    SELECT 'region' AS source_table,
           (SELECT count(*) FROM tpch.tiny.region) AS source_rows,
           (SELECT count(*) FROM postgresql.dds.hub_region) AS dds_rows
    UNION ALL
    SELECT 'nation' AS source_table,
           (SELECT count(*) FROM tpch.tiny.nation) AS source_rows,
           (SELECT count(*) FROM postgresql.dds.hub_nation) AS dds_rows
    UNION ALL
    SELECT 'customer' AS source_table,
           (SELECT count(*) FROM tpch.tiny.customer) AS source_rows,
           (SELECT count(*) FROM postgresql.dds.hub_customer) AS dds_rows
    UNION ALL
    SELECT 'supplier' AS source_table,
           (SELECT count(*) FROM tpch.tiny.supplier) AS source_rows,
           (SELECT count(*) FROM postgresql.dds.hub_supplier) AS dds_rows
    UNION ALL
    SELECT 'part' AS source_table,
           (SELECT count(*) FROM tpch.tiny.part) AS source_rows,
           (SELECT count(*) FROM postgresql.dds.hub_part) AS dds_rows
    UNION ALL
    SELECT 'orders' AS source_table,
           (SELECT count(*) FROM tpch.tiny.orders) AS source_rows,
           (SELECT count(*) FROM postgresql.dds.hub_order) AS dds_rows
    UNION ALL
    SELECT 'partsupp' AS source_table,
           (SELECT count(*) FROM tpch.tiny.partsupp) AS source_rows,
           (SELECT count(*) FROM postgresql.dds.link_part_supplier) AS dds_rows
    UNION ALL
    SELECT 'lineitem' AS source_table,
           (SELECT count(*) FROM tpch.tiny.lineitem) AS source_rows,
           (SELECT count(*) FROM postgresql.dds.hub_order_line) AS dds_rows
) counts
ORDER BY source_table;

-- После первого или повторного запуска на неизменном снимке у каждого
-- загруженного объекта ожидается одна версия. Все разницы должны равняться 0.
SELECT 'region' AS source_table,
       (SELECT count(*) FROM postgresql.dds.sat_region) -
       (SELECT count(*) FROM postgresql.dds.hub_region) AS extra_versions
UNION ALL
SELECT 'nation' AS source_table,
       (SELECT count(*) FROM postgresql.dds.sat_nation) -
       (SELECT count(*) FROM postgresql.dds.hub_nation) AS extra_versions
UNION ALL
SELECT 'customer' AS source_table,
       (SELECT count(*) FROM postgresql.dds.sat_customer) -
       (SELECT count(*) FROM postgresql.dds.hub_customer) AS extra_versions
UNION ALL
SELECT 'supplier' AS source_table,
       (SELECT count(*) FROM postgresql.dds.sat_supplier) -
       (SELECT count(*) FROM postgresql.dds.hub_supplier) AS extra_versions
UNION ALL
SELECT 'part' AS source_table,
       (SELECT count(*) FROM postgresql.dds.sat_part) -
       (SELECT count(*) FROM postgresql.dds.hub_part) AS extra_versions
UNION ALL
SELECT 'orders' AS source_table,
       (SELECT count(*) FROM postgresql.dds.sat_orders) -
       (SELECT count(*) FROM postgresql.dds.hub_order) AS extra_versions
UNION ALL
SELECT 'partsupp' AS source_table,
       (SELECT count(*) FROM postgresql.dds.sat_partsupp) -
       (SELECT count(*) FROM postgresql.dds.link_part_supplier) AS extra_versions
UNION ALL
SELECT 'lineitem' AS source_table,
       (SELECT count(*) FROM postgresql.dds.sat_lineitem) -
       (SELECT count(*) FROM postgresql.dds.hub_order_line) AS extra_versions
ORDER BY source_table;
