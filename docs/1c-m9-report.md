# M9. Отложенное построение хеш-таблицы в Hash Right Semi Join

29 декабря 2026 года. Время в UTC.

**D4051 устранён на воспроизведённом SQL. Клиентский прогон YaxUnit завершился с другим отказом 0A000.** На M9 обе рабочие базы вернули эталонный результат минимального запроса. В журнале повторного прогона D4051 отсутствует. В 08:25:20 произошёл отказ `a column the row does not carry (node 2)` при вставке сгруппированного результата в tt14. Полный проход тестов не подтверждён.

## Запрос из клиента

В журнале `pgrust-m5` процесс 1899 в 07:54:30.825 создал `tt14` с тремя полями и в 07:54:30.829 заполнил её через UNION из `_Reference56_VT660` и `_Reference56_VT665` с соединениями с `_Reference56`. В 07:54:31.186 этот же PID зарегистрировал 0A000, D4051, node 0. Журнал уже содержал STATEMENT. Для получения исходного SQL настройки не менялись. В M8 после RESET для новых соединений зафиксировано `log_statement=none`.

SQL из STATEMENT с заменой трёх литералов на синтетические значения и изменёнными переносами строк

```sql
SELECT T1._Reference56_IDRRef, T1._Fld667RRef, T1._Fld668, T1._Fld669_TYPE,
       T1._Fld669_L, T1._Fld669_N, T1._Fld669_T, T1._Fld669_S, T1._Fld669_RTRef, T1._Fld669_RRRef
FROM _Reference56_VT665 T1
WHERE ((T1._Fld243 = CAST(0 AS NUMERIC))) AND (T1._Reference56_IDRRef IN
(SELECT T2._Q_000_F_001RRef AS Q_002_F_000RRef
 FROM pg_temp.tt14 T2) AND (T1._Fld667RRef IN ('p'::bytea)) AND (T1._Fld668 IN ('aa'::mvarchar, 'bb'::mvarchar)));
```

Временная таблица принадлежит сеансу клиента. Чтобы проверить полный SELECT без создания таблиц в `ib_m5`, на отдельных стендах использованы следующие тестовые данные. Временные таблицы исчезают при отключении psql.

```sql
CREATE TEMP TABLE _Reference56_VT665 (
 _Reference56_IDRRef bytea, _Fld243 numeric, _Fld667RRef bytea, _Fld668 mvarchar(300),
 _Fld669_TYPE bytea, _Fld669_L boolean, _Fld669_N numeric, _Fld669_T timestamp, _Fld669_S mvarchar, _Fld669_RTRef bytea, _Fld669_RRRef bytea
);
CREATE TEMP TABLE tt14 (_Q_000_F_000 mvarchar(100), _Q_000_F_001RRef bytea, _Q_000_F_002 mvarchar(300));
INSERT INTO tt14 (_Q_000_F_001RRef) VALUES ('k'), ('k'), ('q'), (NULL);
INSERT INTO _Reference56_VT665 (_Reference56_IDRRef,_Fld243,_Fld667RRef,_Fld668,_Fld669_S)
VALUES ('k',0,'p','aa','ok'), ('q',0,'p','cc','no'), ('m',0,'p','aa','no');
```

Минимальное воспроизведение без DDL в БД с установленным mchar

```sql
SELECT * FROM (VALUES (1,'a'::mvarchar),(2,'b'),(3,'c')) a(i,v)
WHERE i IN (SELECT j FROM generate_series(1,1000) b(j))
AND v IN ('a'::mvarchar,'x'::mvarchar);
```

## Откуда берётся D4051

1. В обоих воспроизведениях EXPLAIN показывает Hash Right Semi Join. В полной форме внешний вход сканирует tt14. Под Hash находится сканирование _Reference56_VT665 с фильтром `_Fld668 = ANY ('{aa,bb}'::mvarchar[])`. Ключ соединения имеет тип bytea. Оператор равенства в фильтре вызывает функцию расширения `mvarchar_icase_eq`.
2. В [decompose/join.rs](../crates/gravity/decompose/src/join.rs) функции `outer_first` и `map_hash_join` выбирают порядок PostgreSQL. У этого непараллельного соединения нет выдачи несовпавших внутренних строк, стартовая стоимость внешней стороны 0 меньше полной стоимости Hash 14,38. PostgreSQL сначала запрашивает внешнюю строку. [rerun.rs](../crates/gravity/decompose/src/rerun.rs) обходит поддерево Hash, включая ScalarArrayOpExpr. Признак `of_build(...).user_call` добавляет номер Hash в `user_hashes`.
3. В [probe.rs](../crates/gravity/lowerv4/src/ops/hashjoin/probe.rs#L250) `outer_first && nonbuiltin_build` даёт `Side::UserFn`. При отсутствии `kept_road`, `defer`, ленивой группы и исключения `shared_cte` ветка без блокировок отказывает с D4051. Отложить только ошибку недостаточно. Если внешний вход пуст, PostgreSQL пропускает и возможные побочные эффекты.
4. [build_class.rs](../crates/gravity/lowerv4/src/ops/hashjoin/build_class.rs) проверяет `only(b, readers)` в `lazy_group_with`. Раньше для отдельного probe список состоял из одного читателя. Right Semi имеет ещё одного читателя того же слота. После проверки совпадений узел Drain выдаёт отмеченные записи хеш-таблицы.

## Правка

В `lazy` для Right Semi с пользовательским кодом разрешены ровно два читателя, probe и его корневой Drain с выдачей клиенту. Связь проверяется по производителю слота совпадений и источнику Drain. Исключены объединённые ветки и отдельная материализация результата probe. Остальные проверки группы и диагностика D4051 сохранены.

[Entry::skip_lazy](../crates/gravity/driver/src/entry.rs) открывает слот с нулевым заголовком. [BUILD_WAIT](../crates/gravity/lowerv4/src/ops/hashjoin/probe_wait.rs) запускает построение при первой внешней строке. [Follows](../crates/gravity/exec/src/ops/hashjoin/drain/proto.rs) упорядочивает probe и Drain. При пустом внешнем входе [Drain::next_window](../crates/gravity/lowerv4/src/ops/hashjoin/drain/source.rs) видит нулевое число записей. При непустом он читает уже проставленные отметки. Специального разрешения для функций mchar нет.

## Сверка на отдельных кластерах

Собран `pgrust-dev:m9-base` по [Dockerfile M4](../scripts/1c-m4/Dockerfile) в foreground, Cargo 6 мин 06 с, код 0. Поверх добавлена локаль `ru_RU.utf8` по схеме M5, образ `pgrust-dev:m9`, ID `740968c74fc5`. Контроль до исправления на `pgrust-dev:m8`. SHA-256 postgres в образах m5 и m8 совпал (`9c3780578147…`), в m9 `6262a1f6a1e2…`. Оба временных кластера изолированы от сети и рабочих томов. Эталон 18.6 доступен из psql контейнера pgrust-1c-ref через `host.docker.internal:5455`, БД oracle1c.

| Проверка | M5 в изоляции | M9 и эталон 5455 |
|---|---|---|
| SELECT с десятью полями на синтетических данных | D4051 | Одинаковые EXPLAIN и строка `\x6b\|\x70\|aa\|\|\|\|\|ok\|\|` |
| Минимальный SELECT без DDL | D4051 | `1\|a` |
| Ключ bytea через int4send в generate_series | D4051 | `\x00000001\|a` |
| Внешняя таблица пуста, фильтр вызывает nextval или делит на ноль | D4051 | 0 строк, is_called = false, без ошибки |
| Повторный внешний ключ и NULL | D4051 | Одна строка `\x78\|a` |

Дополнительно временная PL/pgSQL-функция VOLATILE COST 1 с RAISE EXCEPTION 'called' в фильтре под Hash. Один подготовленный запрос, три EXECUTE с пустым, непустым и вновь пустым внешним входом. На M9 и 5455 получены SQLSTATE 00000, P0001, 00000. После ожидаемого исключения SELECT 1 в том же сеансе успешен.

Побайтная сверка вывода `psql -XqAt -v ON_ERROR_STOP=1` через cmp прошла для всех 82 строк из шести файлов. В mchar_cast 6, mvarchar_in 12, mvarchar_max 5, mvarchar_ne 2, [mvarchar_right_semi](../crates/contrib/mchar/sql/mvarchar_right_semi.sql) 3 и fulleq 54. На старом бинарнике новая регрессия падает с D4051 уже на первом SELECT. `git diff --check` прошёл. Весь workspace и принудительный сброс хеш-таблицы на диск не проверялись.

## Проверка на pgrust_m5

В 07:56:25 проверка подключения по TCP 127.0.0.1 из контейнера отклонена pg_hba.conf с 28000. Повторных подключений по TCP и изменений правил не было. После согласования использован штатный Unix-сокет `-h /tmp`. В 08:06:42–44 подтверждены обе БД на одном сервере. Минимальный SELECT без DDL в ib_m5 и ib_m5_en получил SQLSTATE 0A000, D4051, node 0. В 08:06:52 в ib_m5_en оставался клиентский сеанс 1653, idle с 07:12:38. Координатор подтвердил, что это остаток предыдущих проверок, и согласовал его закрытие при штатной остановке контейнера после выхода пользователя.

| Образ linux/arm64 | Манифест Docker (sha256) | SHA-256 /opt/pgrust/bin/postgres |
|---|---|---|
| pgrust-dev:m5 | `86243511d41233348bbf5c1f72aea3734b3ad4bfb1fd6b0acecefbc3b02986e0` | `9c378057814716940d495b619e62c41df3208812e362ca4f2956a6dfe356bde6` |
| pgrust-dev:m9 | `740968c74fc5291d829d74063b06a5750acca8663ff6b6926ba01e772e16133e` | `6262a1f6a1e2633c0dd7c39e105631f393d72ce2e20dccf948c7a6e15948713b` |

В 08:08:33 клиент 2490 с PID 82296 уже закрылся. Непосредственно перед заменой в pg_stat_activity кроме проверочного подключения был только клиентский PID 1653, idle в ib_m5_en. В 08:08:55 выполнен `docker stop --signal SIGINT --timeout -1 pgrust-m5` (fast shutdown PostgreSQL). В журнале 57P01 для PID 1653 и 1031 при остановке, checkpoint complete и database system is shut down, код контейнера 0. Отдельных команд завершения сеансов не было. Старый контейнер 9cd5aa68f811 сохранён как `pgrust-m5-before-m9`.

В 08:08:56 запущен новый контейнер 91bc3188a0c2 с прежним томом и параметрами. В 08:08:58.641 сервер готов к подключениям.

```sh
docker run -d --name pgrust-m5 --network 1c-pgrust_default --ulimit stack=67108864:67108864 -v pgrust-m5-data:/data --restart unless-stopped pgrust-dev:m9
```

В 08:09:04–05 минимальный SELECT на ib_m5 и ib_m5_en через сокет /tmp вернул `1|a` в каждой БД, cmp с 5455 совпал. Других клиентских сеансов 0. В рабочих таблицах вручную выполнено только чтение.

### Повторная проверка в клиенте

С 08:10:25 до 08:12:26 в ib_m5 действовал `ALTER DATABASE ib_m5 SET log_statement = 'mod'`, затем выполнен `ALTER DATABASE ib_m5 RESET log_statement`. Для новых соединений SHOW до, во время и после дал none → mod → none. В pg_db_role_setting число записей с этой настройкой 0 → 1 → 0. Оба лимита log_parameter_max_length и log_parameter_max_length_on_error равны 0, log_min_error_statement равен error. Открытое соединение может сохранить mod до переподключения. В это окно единственная записанная команда — сам RESET. Ошибочные SELECT попадают в журнал по log_min_error_statement даже после RESET. Перед повторным запуском проверено наличие YAXUNIT. По `_ExtName = 'YAXUNIT'::mvarchar` в _ExtensionsInfo одна запись, в _ExtensionsInfoNGS ноль. Использованы [серверная команда из CI](cicd-unit-tests.md) и локальный файл `bozon-mkk/tools/unitSettings.json`. Изменены только пути результатов на абсолютные macOS. Фильтр YAXUNIT, тег unit, closeAfterTests включён. Подготовка базы из CI, загрузка расширений и обновление конфигурации не выполнялись.

С 08:24:00 до 08:25:22.408 для ib_m5 повторены SET mod и RESET. Проверки в отдельных соединениях вновь дали none → mod → none и 0 → 1 → 0, оба лимита 0, порог error. Это настройка только для новых соединений. Сеансы пула, открытые в окне, могут сохранять mod до переподключения. Закрытие сеансов вручную не выполнялось.

Команда клиента 2490 с директорией запуска `/tmp/m9.6g8bID/ci1` и локальным пользователем ИБ

```sh
/opt/1cv8/8.3.27.2490/1cv8c ENTERPRISE \
  /IBConnectionString 'Srvr="192.168.2.139:1541";Ref="pgrust_m5";' \
  /NАдминистратор /DisableStartupDialogs /DisableStartupMessages \
  /AllowExecuteScheduledJobs -Off /UseHwLicenses- \
  /C "RunUnitTests=$PWD/unitSettings.json" /Out "$PWD/out/unit.log" /DumpResult "$PWD/out/result.rc"
```

- 08:24:10–08:25:22, PID клиента 17478, код процесса 0. В unit.log «Невосстановимая ошибка. Работа будет прекращена». Нет unitStatus.log, unit.xml и result.rc, каталог Allure пуст. По критериям CI это неуспех, число выполненных тестов неизвестно. В каталоге локального ТЖ новых файлов за период нет. Серверный ТЖ не включался в силу ограничения на 1c-server.
- В 08:24:56–08:25:01 журнал показывает _Reference56_VT665, заполнение временных таблиц через UNION с _Reference56_VT660. В журнале запуска 0 упоминаний D4051 и 1 ERROR. Режим mod не регистрирует успешные SELECT. Выполнение именно исходного SELECT в сеансе клиента с теми же параметрами отдельно не доказано. Прямая проверка исправления выполнена через psql.
- В 08:25:20.719 PID 1174 получил `0A000: gravity: refused (graph: lower: lowerv4: Shape: a column the row does not carry (node 2))`. Текущая tt14 — приёмник INSERT, у неё другая схема, чем у источника исходного SELECT. Команды создания tt11, tt13 и tt14 видны в 08:25:20.381, .515 и .554.

### Воспроизведение следующего отказа

На отдельном контейнере с тем же образом m9 получен тот же текст и номер узла. Ниже полный INSERT из STATEMENT с синтетическими заменами bytea, сохраняющими равенство значений и 53 элемента IN. Временные таблицы 1С воспроизведены по журналу. Вместо прикладных таблиц заданы минимальные аналоги с одной строкой. Запускать только в отдельном тестовом сеансе на изолированном кластере.

```sql
CREATE TEMP TABLE tt11 (_Q_001_F_000_TYPE bytea, _Q_001_F_000_RTRef bytea, _Q_001_F_000_RRRef bytea, _Q_001_F_001_TYPE bytea, _Q_001_F_001_RTRef bytea, _Q_001_F_001_RRRef bytea, _Q_001_F_002 boolean, _Q_001_F_003 boolean, _Q_001_F_004 boolean, _Q_001_F_005 boolean, _Q_001_F_006 boolean);
CREATE TEMP TABLE tt13 (_Q_001_F_000RRef bytea);
CREATE TEMP TABLE tt14 (_Q_001_F_000RRef bytea, _Q_001_F_001_TYPE bytea, _Q_001_F_001_RTRef bytea, _Q_001_F_001_RRRef bytea, _Q_001_F_002_TYPE bytea, _Q_001_F_002_RTRef bytea, _Q_001_F_002_RRRef bytea, _Q_001_F_003 boolean, _Q_001_F_004 boolean, _Q_001_F_005 boolean, _Q_001_F_006 boolean, _Q_001_F_007 boolean);
CREATE TEMP TABLE _Reference104_VT1412 (_Reference104_IDRRef bytea, _Fld243 numeric, _Fld1414_TYPE bytea, _Fld1414_RTRef bytea, _Fld1414_RRRef bytea);
CREATE TEMP TABLE _Reference83 (_IDRRef bytea PRIMARY KEY, _Fld243 numeric, _Marked boolean, _Fld1059_TYPE bytea, _Fld1059_RTRef bytea, _Fld1059_RRRef bytea);
CREATE TEMP TABLE _Reference82 (_IDRRef bytea PRIMARY KEY, _Marked boolean, _Fld1048_TYPE bytea, _Fld1048_RTRef bytea, _Fld1048_RRRef bytea);
INSERT INTO _Reference104_VT1412 VALUES ('a',0,'v01','v02','b');
INSERT INTO _Reference83 VALUES ('b',0,false,'c','d','e');
INSERT INTO _Reference82 VALUES ('v04',false,'f','g','h');
INSERT INTO tt13 VALUES ('a');
INSERT INTO tt11 VALUES ('v01','v03','v04','v01','v02','b',true,false,true,false,false);

INSERT INTO pg_temp.tt14 (_Q_001_F_000RRef, _Q_001_F_001_TYPE, _Q_001_F_001_RTRef, _Q_001_F_001_RRRef, _Q_001_F_002_TYPE, _Q_001_F_002_RTRef, _Q_001_F_002_RRRef, _Q_001_F_003, _Q_001_F_004, _Q_001_F_005, _Q_001_F_006, _Q_001_F_007) SELECT
T1._Reference104_IDRRef,
T3._Q_001_F_000_TYPE,
T3._Q_001_F_000_RTRef,
T3._Q_001_F_000_RRRef,
CASE WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v02'::bytea THEN T6._Fld1059_TYPE WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v03'::bytea THEN T7._Fld1048_TYPE ELSE CAST(NULL AS BYTEA) END,
CASE WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v02'::bytea THEN T6._Fld1059_RTRef WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v03'::bytea THEN T7._Fld1048_RTRef ELSE CAST(NULL AS BYTEA) END,
CASE WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v02'::bytea THEN T6._Fld1059_RRRef WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v03'::bytea THEN T7._Fld1048_RRRef ELSE CAST(NULL AS BYTEA) END,
BOOL_OR(T3._Q_001_F_002),
CASE WHEN BOOL_OR(T3._Q_001_F_002) = TRUE AND BOOL_OR(T3._Q_001_F_003) = TRUE THEN TRUE WHEN NOT (BOOL_OR(T3._Q_001_F_002) = TRUE AND BOOL_OR(T3._Q_001_F_003) = TRUE) THEN FALSE END,
BOOL_OR(T3._Q_001_F_004),
BOOL_OR(T3._Q_001_F_005),
CASE WHEN BOOL_OR(T3._Q_001_F_005) = TRUE AND BOOL_OR(T3._Q_001_F_006) = TRUE THEN TRUE WHEN NOT (BOOL_OR(T3._Q_001_F_005) = TRUE AND BOOL_OR(T3._Q_001_F_006) = TRUE) THEN FALSE END
FROM _Reference104_VT1412 T1
INNER JOIN pg_temp.tt13 T2
ON (T2._Q_001_F_000RRef = T1._Reference104_IDRRef)
INNER JOIN pg_temp.tt11 T3
LEFT OUTER JOIN _Reference83 T4
ON (T3._Q_001_F_001_TYPE = 'v01'::bytea AND T3._Q_001_F_001_RTRef = 'v02'::bytea AND T3._Q_001_F_001_RRRef = T4._IDRRef) AND (T4._Fld243 = CAST(0 AS NUMERIC))
LEFT OUTER JOIN _Reference82 T5
ON T3._Q_001_F_001_TYPE = 'v01'::bytea AND T3._Q_001_F_001_RTRef = 'v03'::bytea AND T3._Q_001_F_001_RRRef = T5._IDRRef
LEFT OUTER JOIN _Reference83 T6
ON (T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v02'::bytea AND T3._Q_001_F_000_RRRef = T6._IDRRef) AND (T6._Fld243 = CAST(0 AS NUMERIC))
LEFT OUTER JOIN _Reference82 T7
ON T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v03'::bytea AND T3._Q_001_F_000_RRRef = T7._IDRRef
ON (T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v03'::bytea AND T3._Q_001_F_000_RRRef IN ('v04'::bytea, 'v05'::bytea, 'v06'::bytea, 'v07'::bytea, 'v08'::bytea, 'v09'::bytea, 'v10'::bytea, 'v11'::bytea, 'v12'::bytea, 'v13'::bytea, 'v14'::bytea, 'v15'::bytea, 'v16'::bytea, 'v17'::bytea, 'v18'::bytea, 'v19'::bytea, 'v20'::bytea, 'v21'::bytea, 'v22'::bytea, 'v23'::bytea, 'v24'::bytea, 'v25'::bytea, 'v26'::bytea, 'v27'::bytea, 'v28'::bytea, 'v29'::bytea, 'v30'::bytea, 'v31'::bytea, 'v32'::bytea, 'v33'::bytea, 'v34'::bytea, 'v35'::bytea, 'v36'::bytea, 'v37'::bytea, 'v38'::bytea, 'v39'::bytea, 'v40'::bytea, 'v41'::bytea, 'v42'::bytea, 'v43'::bytea, 'v44'::bytea, 'v45'::bytea, 'v46'::bytea, 'v47'::bytea, 'v48'::bytea, 'v49'::bytea, 'v50'::bytea, 'v51'::bytea, 'v52'::bytea, 'v53'::bytea, 'v54'::bytea, 'v55'::bytea, 'v56'::bytea)) AND (T3._Q_001_F_001_TYPE = T1._Fld1414_TYPE AND T3._Q_001_F_001_RTRef = T1._Fld1414_RTRef AND T3._Q_001_F_001_RRRef = T1._Fld1414_RRRef) AND (NOT ((CASE WHEN T3._Q_001_F_001_TYPE = 'v01'::bytea AND T3._Q_001_F_001_RTRef = 'v02'::bytea THEN T4._Marked WHEN T3._Q_001_F_001_TYPE = 'v01'::bytea AND T3._Q_001_F_001_RTRef = 'v03'::bytea THEN T5._Marked ELSE CAST(NULL AS BOOLEAN) END) = TRUE)) AND (NOT ((CASE WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v02'::bytea THEN T6._Marked WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v03'::bytea THEN T7._Marked ELSE CAST(NULL AS BOOLEAN) END) = TRUE))
WHERE (T1._Fld243 = CAST(0 AS NUMERIC))
GROUP BY T1._Reference104_IDRRef,
T3._Q_001_F_000_TYPE,
T3._Q_001_F_000_RTRef,
T3._Q_001_F_000_RRRef,
CASE WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v02'::bytea THEN T6._Fld1059_TYPE WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v03'::bytea THEN T7._Fld1048_TYPE ELSE CAST(NULL AS BYTEA) END,
CASE WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v02'::bytea THEN T6._Fld1059_RTRef WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v03'::bytea THEN T7._Fld1048_RTRef ELSE CAST(NULL AS BYTEA) END,
CASE WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v02'::bytea THEN T6._Fld1059_RRRef WHEN T3._Q_001_F_000_TYPE = 'v01'::bytea AND T3._Q_001_F_000_RTRef = 'v03'::bytea THEN T7._Fld1048_RRRef ELSE CAST(NULL AS BYTEA) END;
TABLE tt14;
```

На 5455 оригинальная форма вставляет строку `\x61|\x763031|\x763033|\x763034|\x66|\x67|\x68|t|f|t|f|f`. На M9 в EXPLAIN получен Insert → GroupAggregate → Sort. Отключение сортировки для выбора HashAggregate сохранило отказ. Проверены две контрольные формы на обоих серверах.

1. Если выполнить только SELECT от первого поля до конца GROUP BY, результат обоих серверов совпадает с указанной строкой.
2. Если заключить тот же SELECT в `WITH src AS MATERIALIZED (…)` и выполнить `INSERT INTO pg_temp.tt14 SELECT * FROM src`, затем `TABLE tt14`, результаты также совпадают побайтно. Порядок столбцов в тестовой tt14 совпадает с явным списком INSERT.

Материализация — проверенный способ разделить запрос для диагностики и вариант решения для управляемого SQL. Запрос платформы 1С не менялся. Следующая правка Gravity должна сохранить проекцию между агрегатом и записью. Для этого сначала определить отсутствующий Var (источник и attno) в [step/expr.rs](../crates/gravity/lowerv4/src/step/expr.rs) в местах EmitError::NoColumn, cols_of или lazy_col и сравнить передачу столбцов в SELECT и INSERT. Точное место потери ещё не установлено. Убирать проверку наличия столбца или подставлять NULL нельзя.

### Откат при необходимости

Согласовать окно, закрыть клиенты обеих ИБ и проверить отсутствие других клиентских подключений по pg_stat_activity. Убедиться, что старый контейнер остановлен. Никогда не запускать оба с одним томом одновременно. При ненулевом коде остановки прервать процедуру. Откат меняет бинарник, данные остаются на томе.

```sh
docker stop --timeout -1 pgrust-m5 &&
test "$(docker inspect -f '{{.State.Status}} {{.State.ExitCode}}' pgrust-m5)" = 'exited 0' &&
docker rename pgrust-m5 pgrust-m5-m9-stopped &&
docker rename pgrust-m5-before-m9 pgrust-m5 &&
docker start pgrust-m5
```

Проверить готовность по журналу, SHA-256 postgres и SELECT 1 в обеих БД. На старом бинарнике ожидается возврат D4051. Откат не выполнялся.

## Изменённые файлы и план коммитов

1. Правка `crates/gravity/lowerv4/src/ops/hashjoin/build_class.rs` и регрессия `crates/contrib/mchar/sql/mvarchar_right_semi.sql` после базовой поставки mchar.
2. Отчёт `docs/1c-m9-report.md` вместе с результатами клиентской приёмки.

Коммитов и push нет.
