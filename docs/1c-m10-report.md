# M10. Передача ключей bytea из агрегата в INSERT

29 декабря 2026 года. Время в UTC.

**M10 установлен. INSERT прошёл в сеансе 1С. Прогон YaxUnit не завершён.** Следующий отказ — 42883 при разрешении `pg_catalog.like_escape(mvarchar, mvarchar)`. Число выполненных тестов неизвестно.

## Отказ на M9

Полный [обезличенный запрос 1С из M9](1c-m9-report.md#воспроизведение-следующего-отказа) использует 53 литерала IN и вставляет в tt14 двенадцать полей. На отдельном кластере с образом pgrust-dev:m9 он повторяет `0A000: gravity: refused (graph: lower: lowerv4: Shape: a column the row does not carry (node 2))` с GroupAggregate и HashAggregate. Сам SELECT и INSERT через MATERIALIZED CTE дают строку эталона 5455.

Минимальный вариант для отдельного тестового сеанса

```sql
CREATE TEMP TABLE src(k int, tag bytea, ok bool);
INSERT INTO src VALUES (1,'a',false),(1,'a',true),(1,'b',false),(2,'a',NULL);
CREATE TEMP TABLE dst(k int, tag bytea, ok bool);
INSERT INTO dst SELECT k, tag, bool_or(ok) FROM src WHERE tag='a' GROUP BY k,tag;
TABLE dst ORDER BY k;
```

Эталон возвращает `1|\x61|t` и `2|\x61|` (последнее поле NULL). На M9 отказ повторяется для bytea. Замена bytea на text или выполнение одного SELECT даёт правильные строки.

## Где теряются столбцы

В изолированном сеансе с `debug_print_plan=on` у полного INSERT узел 2 имеет `grpColIdx (1 2 3 4 5)`. Фильтр сканирования tt11 задаёт значения двух остальных ключей, поэтому планировщик исключает их из группировки. Проекция узла по-прежнему читает оба поля.

| Столбец tt11 | Фильтр | Вход агрегата | Выход в tt14 |
|---|---|---|---|
| T3._Q_001_F_000_TYPE | `'v01'::bytea` | OUTER_VAR 6 | 2, _Q_001_F_001_TYPE |
| T3._Q_001_F_000_RTRef | `'v03'::bytea` | OUTER_VAR 7 | 3, _Q_001_F_001_RTRef |

В отдельном SELECT первые семь `ressortgroupref` равны 1…7. У INSERT они равны нулю. Поэтому [query_grouping](../crates/gravity/decompose/src/ops/agg/mod.rs#L1170) не подтверждает зависимость полей от группы. Для такой формы [Shape::duplicate_keys](../crates/gravity/decompose/src/ops/agg/mod.rs#L218) проверяет, одинаково ли значение во всех строках. В M9 `pinned_word` не распознаёт равенство bytea, а `pinned_bytes` требует ненулевую коллацию. У bytea `varcollid = 0`. Оба поля остаются за пределами записи группы. Первым отсутствует OUTER_VAR 6.

[Проекция](../crates/gravity/lowerv4/src/step/project.rs#L260) пытается передать поле через `row.col`, затем вычислить выражение. Для обычного Var [cols_of](../crates/gravity/lowerv4/src/step/expr.rs#L423) вызывает `shape`, если в непустой строке нет нужной ячейки. Тот же текст есть в обработчике EmitError::NoColumn и в lazy_col этого файла.

## Исправление

В [facts/pinned.rs](../crates/gravity/decompose/src/facts/pinned.rs) разрешён обход для нулевой коллации с проверкой типа bytea у самого сканирования. Действуют прежние проверки [собственного равенства типа и сравнения байтов без обрезки](../crates/gravity/decompose/src/catalog/keysem/mod.rs#L42), постоянства второго операнда и сохранности значения при соединениях. Для строк с коллацией остаётся требование детерминированного сравнения. Группа хранит дополнительные ключи под исходными номерами. Их значения постоянны, поэтому состав групп не меняется. Защиты lowerv4 и D4051 в probe.rs сохранены.

[SQL-регрессия](../crates/contrib/mchar/sql/bytea_group_insert.sql) проверяет две константы bytea, дубли, исключённые строки, NULL и обе стратегии группировки во временных таблицах с ROLLBACK. EXPLAIN на M9 показывает один оставшийся ключ k в обоих планах. Первая вставка на M9 воспроизводит отказ.

## Сборка и сравнение

Собран локальный arm64-образ `pgrust-dev:m10-base` по [Dockerfile M4](../scripts/1c-m4/Dockerfile) с `--progress plain` в foreground 08:33:03–08:39:47, Cargo 6 мин 29 с. Поверх добавлена локаль ru_RU.utf8 через localedef с возвратом к USER nobody. Два тестовых кластера M9 и M10 работали с `--network none` без рабочих томов. Эталон PostgreSQL 18.6 — oracle1c, host.docker.internal:5455 из pgrust-1c-ref. Сравнение вывода `psql -XqAt -v ON_ERROR_STOP=1` через cmp.

| Проверка | M10 и 5455 |
|---|---|
| Полная форма M9, штатный GroupAggregate, затем HashAggregate с enable_sort=off, отдельный SELECT и CTE | Во всех четырёх случаях одна строка `\x61\|\x763031\|\x763033\|\x763034\|\x66\|\x67\|\x68\|t\|f\|t\|f\|f` |
| Тот же INSERT с повторами, разными группами и NULL | Совпали четыре строки с сортировкой по полям 1 и 4 |
| Минимальный SQL и регрессия для двух ключей | Две строки в каждом варианте |
| Generic plan с параметром слева от равенства, переставленными полями INSERT, NULL и `\x0000ff` | Совпали четыре строки после пяти EXECUTE |
| Фильтр по двум значениям через OR и LEFT JOIN с NULL на внутренней стороне | Совпали по три строки |
| Семь файлов mchar/sql и fulleq/sql | Все 86 строк совпали, включая четыре новые и три проверки M9 |

Отдельный отрицательный контроль с заменой tag на numeric и фильтром `tag=1` при входных значениях 1.0 и 1.00 сохранил 0A000 на M9 и M10. Равенство numeric не гарантирует одинаковый масштаб. Эталон возвращает две строки. Это ограничение остаётся за пределами правки bytea.

`git diff --check` прошёл. `python3 -B crates/gravity/lint/rules/run.py --root "$PWD" --base HEAD` завершился с кодом 1, 22 замечания в восьми файлах без отличий от HEAD (C8, R1, RA, RV, RS, RT). В pinned.rs замечаний нет. Полный набор тестов workspace не запускался.

## Установка на pgrust-m5

В 08:40:14 других клиентских подключений в pg_stat_activity было 0. В 08:40:15 выполнен fast shutdown через `docker stop --signal SIGINT --timeout -1 pgrust-m5`, получены checkpoint complete, database system is shut down, exited 0. Контейнер 91bc3188a0c2 сохранён как `pgrust-m5-before-m10`. Предыдущий `pgrust-m5-before-m9` остался остановлен.

```sh
docker run -d --name pgrust-m5 --network 1c-pgrust_default --ulimit stack=67108864:67108864 -v pgrust-m5-data:/data --restart unless-stopped pgrust-dev:m10
```

Контейнер f69c9b67ef86, готовность в 08:40:16.830. На прежнем томе pgrust-m5-data проверен SELECT 1 в ib_m5 и ib_m5_en через сокет /tmp. SHA-256 postgres совпал с проверенным в изоляции.

| Образ | ID Docker | SHA-256 /opt/pgrust/bin/postgres |
|---|---|---|
| pgrust-dev:m9 | `740968c74fc5291d829d74063b06a5750acca8663ff6b6926ba01e772e16133e` | `6262a1f6a1e2633c0dd7c39e105631f393d72ce2e20dccf948c7a6e15948713b` |
| pgrust-dev:m10 | `cd0e2234f7a0630e768634424380cf70cab87ab46f460b500685a37cde469031` | `c383863e60590a4ec01a878a676ff7592014b651ceabd313a7ec4b70c8bc811f` |

## Клиентский прогон YaxUnit

В ib_m5 до запуска найдено по имени YAXUNIT в _ExtensionsInfo 1 совпадение, в _ExtensionsInfoNGS 0. Применение расширений и обновление ИБ не выполнялись. Запуск [по инструкции CI](cicd-unit-tests.md) из `/tmp/m10.a57VvN/ci`. В копии `bozon-mkk/tools/unitSettings.json` изменены только пути результатов на абсолютные. Фильтр YAXUNIT, тег unit, closeAfterTests включён.

```sh
/opt/1cv8/8.3.27.2490/1cv8c ENTERPRISE \
  /IBConnectionString 'Srvr="192.168.2.139:1541";Ref="pgrust_m5";' \
  /NАдминистратор /DisableStartupDialogs /DisableStartupMessages \
  /AllowExecuteScheduledJobs -Off /UseHwLicenses- \
  /C "RunUnitTests=$PWD/unitSettings.json" /Out "$PWD/out/unit.log" /DumpResult "$PWD/out/result.rc"
```

С 08:40:30 до 08:41:29.820 для ib_m5 действовал `ALTER DATABASE ib_m5 SET log_statement = 'mod'`. По выходу клиента выполнен `ALTER DATABASE ib_m5 RESET log_statement`. Для новых соединений проверены SHOW и число записей с этой настройкой в pg_db_role_setting.

| Параметр | До | Прогон | После RESET |
|---|---|---|---|
| log_statement | none | mod | none |
| Записей с log_statement | 0 | 1 | 0 |
| log_parameter_max_length | 0 | 0 | 0 |
| log_parameter_max_length_on_error | 0 | 0 | 0 |
| log_min_error_statement | error | error | error |

В повторной проверке после RESET других клиентских подключений 0. Рабочие таблицы вручную не менялись.

- Клиент 2490 работал 08:40:30–08:41:29, код процесса 0. В out/unit.log 0 строк с `[err]`, есть «Невосстановимая ошибка. Работа будет прекращена». Нет out/unitStatus.log, out/unit.xml и out/result.rc, файлов Allure 0. По критериям CI это неуспех. Нельзя определить число запущенных, успешных и упавших тестов или имя теста.
- В 08:41:26.472 PID 1054 выполнил INSERT в pg_temp.tt18. При замене номеров временных таблиц, перенумерации строковых литералов по первому появлению с сохранением повторов и удалении пробелов и конечной точки с запятой получено точное совпадение с полным INSERT M9 (3986 символов). В 08:41:27.524 этот же PID перешёл к INSERT в tt19 с чтением tt18. В журнале прогона нет D4051 и отказа о недостающем столбце.
- Единственный ERROR в 08:41:29.123 у PID 1054 — `42883: function pg_catalog.like_escape(mvarchar, mvarchar) does not exist at character 116`. В 08:41:29.140 предупреждение 25P01 об отсутствии транзакции.

### Следующий отказ

SQL из STATEMENT с заменой прикладного шаблона на синтетический и сохранением символа ESCAPE

```sql
SELECT T1._IDRRef
FROM _Reference73 T1
WHERE ((T1._Fld243 = CAST(0 AS NUMERIC)))
  AND (((T1._Description)::mvarchar LIKE 'sample'::mvarchar ESCAPE '~'::mvarchar)
       AND (T1._Folder = FALSE));
```

В изоляции на M10 проверены этот запрос с временным аналогом _Reference73 и минимальная форма

```sql
SELECT 'sample'::mvarchar LIKE 'sample'::mvarchar ESCAPE '~'::mvarchar;
```

Оба дают 42883 в ParseFuncOrColumn. На 5455 первый вернул единственный ожидаемый идентификатор `\x61`, второй — `t`. Без ESCAPE минимальный SELECT на обоих серверах вернул `t`. Это отказ при разборе до Gravity. В pg_catalog обеих систем есть like_escape для пар text и bytea. Только у эталона найдена `public.like_escape(mvarchar, mvarchar)`. [Грамматика pgrust](../crates/backend/parser/gram_core/src/actions.rs#L4013) выбирает системное имя, а [расширение](../crates/contrib/mchar/extension/mchar--2.2.2.sql) определяет mvarchar_like и оператор ~~. Следующая работа по [К5 плана](1c-support-plan.md#к5-операторы-like-и-старый-синтаксис) — обеспечить выбор и семантику перегрузки для mvarchar, проверить установку в уже созданной ИБ и повторить YaxUnit. В M10 эта часть не менялась.

## Откат

После согласования окна проверить отсутствие чужих клиентов на всём сервере и что pgrust-m5-before-m10 остановлен. Сначала штатно остановить M10. При ненулевом коде остановки прервать откат. Два сервера с одним томом одновременно не запускать.

```sh
docker stop --signal SIGINT --timeout -1 pgrust-m5 &&
test "$(docker inspect -f '{{.State.Status}} {{.State.ExitCode}}' pgrust-m5)" = 'exited 0' &&
docker rename pgrust-m5 pgrust-m5-m10-stopped &&
docker rename pgrust-m5-before-m10 pgrust-m5 &&
docker start pgrust-m5
```

Проверить готовность, SHA-256 бинарника M9 и SELECT 1 в обеих БД. Откат возвращает прежний бинарник и отказ на INSERT, сохраняет текущее содержимое тома. Откат не выполнялся. Оба изолированных тестовых контейнера остановлены с кодом 0 и удалены.

## Изменённые файлы и план коммитов

1. Правка `crates/gravity/decompose/src/facts/pinned.rs` и регрессия `crates/contrib/mchar/sql/bytea_group_insert.sql`.
2. Отчёт `docs/1c-m10-report.md` с результатами установки и прогона.

Коммитов и push нет.
