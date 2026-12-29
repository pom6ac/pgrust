# M11. LIKE с ESCAPE для mvarchar

29 декабря 2026 года. Время в UTC.

**Ошибка 42883 из [M10](1c-m10-report.md) устранена на pgrust-m5. YaxUnit не завершился.** В ib_m5 минимальный SELECT возвращает true. В клиентском прогоне вместо прежнего отказа получен 0A000, D1108 при INSERT в tt70. Статуса и JUnit нет, число выполненных тестов неизвестно.

## Сверка с 5455

Из pgrust-1c-ref через host.docker.internal:5455, роль probe, БД oracle1c. При `search_path = "$user", public` команда `\df like_escape` показала три функции. Сопоставление pg_proc с pg_namespace и зависимостями расширений в pg_depend дало следующие результаты.

| Схема | Аргументы → результат | prosrc | Владелец объекта по pg_depend |
|---|---|---|---|
| pg_catalog | text, text → text | like_escape | встроенная |
| pg_catalog | bytea, bytea → bytea | like_escape_bytea | встроенная |
| public | mvarchar, mvarchar → mvarchar | mvarchar_like_escape | mchar |

Все три IMMUTABLE STRICT. Для первых двух proparallel = s, для третьей u. В M10 были только две системные функции. На эталоне у mvarchar есть операторы ~~ и !~~, у M10 только ~~. На обеих системах нет ~~* для пары mvarchar.

## Что изменено

В [действиях грамматики](../crates/backend/parser/gram_core/src/actions.rs#L3971) имя функции состоит из одного элемента, как в строках 25966–26037 патча 1С. LIKE и ILIKE с ESCAPE и их отрицания вызывают `like_escape`. SIMILAR TO и NOT SIMILAR TO вызывают `similar_to_escape` с одним или двумя аргументами. Для остальных системных вызовов ничего не изменилось. Функция в pg_catalog с типами расширения дала бы другой результат при скрытой public. Обычный поиск учитывает видимость и типы без привязки парсера к mchar. Как в эталоне, схемы перед pg_catalog в явно заданном пути могут переопределять эти функции.

[DDL mchar](../crates/contrib/mchar/extension/mchar--2.2.2.sql) и [регистрация символов](../crates/contrib/mchar/src/lib.rs) добавляют перегрузку и отрицание. В [funcs.rs](../crates/contrib/mchar/src/funcs.rs) маркер заменяется на обратную косую черту, буквальные обратные косые удваиваются. Учтены пустой маркер, уже экранированный символ и передача исходных единиц UTF-16. Два символа дают 22025. Отрицание использует существующий mvarchar_like.

Ограничения прежней реализации сохраняются. Сравнение маркера использует Unicode lowercase, полная эквивалентность ICU для всех символов не проверена. Перегрузки similar_to_escape самого mchar и регулярные выражения для этих типов в M11 не переносились. На 5455 они есть для mchar и mvarchar.

## Проверки

- На изолированном M10 исходный запрос дал `42883: function pg_catalog.like_escape(mvarchar, mvarchar) does not exist`. На 5455, M11 после CREATE EXTENSION, M11 после обновления с M10 и в ib_m5 результат одинаков.

```sql
SELECT 'sample'::mvarchar LIKE 'sample'::mvarchar ESCAPE '~'::mvarchar;
-- t
```

- [Новая регрессия](../crates/contrib/mchar/sql/mvarchar_like_escape.sql) проверяет LIKE, NOT LIKE, NULL, кириллицу, символ вне BMP, обратную косую, пустой ESCAPE, text с ESCAPE и без, ILIKE, NOT ILIKE, bytea и обе формы SIMILAR TO. Блоки DO проверяют SQLSTATE. Для `'sample'::mvarchar LIKE 'sample' ESCAPE '~'` сохранён 42883 (mvarchar ~~ text), для типизированного ILIKE тоже 42883 (mvarchar ~~* mvarchar). При скрытой public для типизированного LIKE получен 42883. На ib_m5 все шесть строк совпали с 5455.
- В двух изолированных БД M11 с новой и обновлённой установкой `psql -XqAt -v ON_ERROR_STOP=1` и cmp подтвердили совпадение 92 строк из восьми файлов mchar/sql и fulleq/sql с 5455. Из них 86 прежних. Дополнительно на обновлённой установке совпали 88 результатов mvarchar_send для 11 шаблонов и 8 маркеров. На изолированном M11 проверены все восемь правил с одноимёнными функциями text в схеме до pg_catalog.
- [Запрос M10](1c-m10-report.md#следующий-отказ) с временным аналогом _Reference73 на синтетических данных вернул `\x61`. Совпали также четыре строки трёх EXECUTE с параметрами mvarchar и force_generic_plan.
- В Docker прошли `cargo test --release --locked -p mchar` (5 из 5, включая [проверку NUL и непарного суррогата](../crates/contrib/mchar/src/tests.rs)) и rustfmt --check для funcs.rs и tests.rs. Прошёл git diff --check. Весь workspace не запускался.

## Установка

Сборка arm64 в foreground по [Dockerfile M4](../scripts/1c-m4/Dockerfile). Первый запуск остановился на E0382, исправлено заимствование результата decode_utf16. Повторный запуск 08:49:34–08:50:10 завершился успешно. Поверх pgrust-dev:m11-base добавлена ru_RU.utf8 с возвратом к USER nobody. После сборки добавлен Rust-тест и применено форматирование без изменения логики.

| Образ | ID Docker | SHA-256 postgres |
|---|---|---|
| pgrust-dev:m10 | `cd0e2234f7a0630e768634424380cf70cab87ab46f460b500685a37cde469031` | `c383863e60590a4ec01a878a676ff7592014b651ceabd313a7ec4b70c8bc811f` |
| pgrust-dev:m11 | `d157028570af1ba406ba1b873eef23b3d55338a1b120890c8f42ca3351b498ea` | `92799406dfa6340562ff30a8d7fbbb3cef50a2a6b1420ad23b2760d07074b8c7` |

В 08:51:00 других клиентских подключений 0. Выполнен `docker stop --signal SIGINT --timeout -1 pgrust-m5`, в журнале fast shutdown, checkpoint complete и database system is shut down, код 0. Контейнер f69c9b67ef86 сохранён как pgrust-m5-before-m11. Новый d71ca2e488ba готов в 08:51:02.430. Хеш бинарника совпал с изолированной проверкой. SELECT 1 прошёл в ib_m5 и ib_m5_en через сокет /tmp.

```sh
docker run -d --name pgrust-m5 --network 1c-pgrust_default --ulimit stack=67108864:67108864 -v pgrust-m5-data:/data --restart unless-stopped pgrust-dev:m11
```

У уже установленного расширения замена образа не обновляет каталог. Только в ib_m5 в 08:51:03 применена транзакция ниже. Версия mchar осталась 2.2.2. В отдельном соединении подтверждена принадлежность всех трёх объектов mchar. В ib_m5_en DDL не менялся.

```sql
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = public, pg_catalog;
CREATE FUNCTION like_escape(mvarchar, mvarchar) RETURNS mvarchar
  AS '$libdir/mchar', 'mvarchar_like_escape' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mvarchar_notlike(mvarchar, mvarchar) RETURNS boolean
  AS '$libdir/mchar' LANGUAGE C IMMUTABLE STRICT;
CREATE OPERATOR !~~ (LEFTARG=mvarchar, RIGHTARG=mvarchar, PROCEDURE=mvarchar_notlike,
                     NEGATOR='~~', RESTRICT=nlikesel, JOIN=nlikejoinsel);
ALTER EXTENSION mchar ADD FUNCTION like_escape(mvarchar, mvarchar);
ALTER EXTENSION mchar ADD FUNCTION mvarchar_notlike(mvarchar, mvarchar);
ALTER EXTENSION mchar ADD OPERATOR !~~ (mvarchar, mvarchar);
SELECT 'sample'::mvarchar LIKE 'sample'::mvarchar ESCAPE '~'::mvarchar,
       'sample'::mvarchar NOT LIKE 'sample'::mvarchar ESCAPE '~'::mvarchar;
COMMIT;
```

## Клиентский прогон YaxUnit

В _ExtensionsInfo найдено одно совпадение с YAXUNIT, в _ExtensionsInfoNGS ноль. Запуск [по инструкции CI](cicd-unit-tests.md) из `/tmp/m11.gcTkP3/ci`. В копии bozon-mkk/tools/unitSettings.json пути отчётов и статуса заменены на абсолютные. Фильтр YAXUNIT, тег unit, closeAfterTests включён.

```sh
/opt/1cv8/8.3.27.2490/1cv8c ENTERPRISE \
  /IBConnectionString 'Srvr="192.168.2.139:1541";Ref="pgrust_m5";' \
  /NАдминистратор /DisableStartupDialogs /DisableStartupMessages \
  /AllowExecuteScheduledJobs -Off /UseHwLicenses- \
  /C "RunUnitTests=$PWD/unitSettings.json" /Out "$PWD/out/unit.log" /DumpResult "$PWD/out/result.rc"
```

В 08:51:12 выполнен `ALTER DATABASE ib_m5 SET log_statement = 'mod'`, в 08:52:39.702 — `ALTER DATABASE ib_m5 RESET log_statement`. Для новых соединений подтверждены значения ниже. После RESET других клиентов 0.

| Параметр | До | Прогон | После |
|---|---|---|---|
| log_statement | none | mod | none |
| Записей с log_statement в pg_db_role_setting | 0 | 1 | 0 |
| log_parameter_max_length | 0 | 0 | 0 |
| log_parameter_max_length_on_error | 0 | 0 | 0 |
| log_min_error_statement | error | error | error |

Клиент работал 08:51:12–08:52:39. Код процесса 0, в out/unit.log 0 строк с `[err]`, есть «Невосстановимая ошибка. Работа будет прекращена». Нет out/unitStatus.log, out/unit.xml и out/result.rc, файлов Allure 0. По CI прогон неуспешен. Подтверждённых результатов тестов 0. Сколько тестов началось и завершилось, определить нельзя. Записей 42883 за прогон нет. Режим mod не показывает успешные SELECT, точный запрос M10 в клиенте не прослеживается.

## Следующий отказ

В 08:52:34.674 PID 1058 зарегистрировал единственный ERROR прогона. В 08:52:34.689 последовало предупреждение 25P01.

```text
0A000: gravity: refused (graph: lower: lowerv4: Shape: a Material over a child other than one scan of filters and projections that can raise or differ per rescan (D1108) (node 5))
```

Ниже INSERT из STATEMENT с заменой единственного timestamp и изменёнными переносами. Для воспроизведения добавлены схемы временных таблиц из журнала, синтетические данные и временный аналог _Reference4936. Запускать в изоляции.

```sql
BEGIN;
CREATE TEMP TABLE tt66 (_Q_000_F_000 mvarchar(100), _Q_000_F_001 mvarchar(100),
 _Q_000_F_002 mvarchar(100), _Q_000_F_003 mvarchar(100));
CREATE TEMP TABLE tt69 (_Q_001_F_000_TYPE bytea, _Q_001_F_000_RTRef bytea,
 _Q_001_F_000_RRRef bytea, _Q_001_F_001 timestamp, _Q_001_F_002 mvarchar(150));
CREATE TEMP TABLE tt70 (_Q_001_F_000_TYPE bytea, _Q_001_F_000_RTRef bytea,
 _Q_001_F_000_RRRef bytea, _Q_001_F_001 mvarchar(150), _Q_001_F_002 mvarchar(100),
 _Q_001_F_003RRef bytea, _Q_001_F_004 mvarchar(100));
CREATE TEMP TABLE _Reference4936 (_Fld243 numeric(7,0), _Fld4996 mvarchar(100), _IDRRef bytea, filler char(500));
CREATE UNIQUE INDEX ON _Reference4936 (_Fld243, _IDRRef);
INSERT INTO tt66 VALUES ('a',NULL,'b','c');
INSERT INTO tt69 VALUES ('x','y','z','2020-01-01','A');
INSERT INTO _Reference4936 VALUES (0,'B','k');
INSERT INTO pg_temp.tt70 (_Q_001_F_000_TYPE, _Q_001_F_000_RTRef, _Q_001_F_000_RRRef,
 _Q_001_F_001, _Q_001_F_002, _Q_001_F_003RRef, _Q_001_F_004)
SELECT T1._Q_001_F_000_TYPE, T1._Q_001_F_000_RTRef, T1._Q_001_F_000_RRRef,
       T1._Q_001_F_002, T3._Fld4996, T3._IDRRef, T2._Q_000_F_003
FROM pg_temp.tt69 T1
INNER JOIN pg_temp.tt66 T2 ON (T1._Q_001_F_002 = T2._Q_000_F_000)
INNER JOIN _Reference4936 T3 ON (T2._Q_000_F_002 = T3._Fld4996)
WHERE ((T3._Fld243 = CAST(0 AS NUMERIC))) AND ((T1._Q_001_F_001 < '2021-01-01'::timestamp));
TABLE tt70;
ROLLBACK;
```

На 5455 результат `\x78|\x79|\x7a|A|B|\x6b|c`. На изолированном M11 воспроизведён D1108, node 5, при штатных настройках. В EXPLAIN под Nested Loop справа Materialize над Nested Loop с Index Scan по _Reference4936 и Seq Scan по tt66. Поле filler задаёт ширину строки только для воспроизведения. При удалении filler в изоляции получены два Merge Join и строка эталона. Реальный план клиента не снимался. Следующая работа — разобрать D1108 и повторить YaxUnit.

## Откат

Сначала проверить окно и отсутствие других клиентов. При остановленном резерве, пока работает M11, в ib_m5 выполнить с ON_ERROR_STOP=1. При ошибке остановить откат. На отдельном кластере удаление и повторное добавление проверены, у ~~ после удаления oprnegate вновь 0.

```sql
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = public, pg_catalog;
ALTER EXTENSION mchar DROP OPERATOR !~~ (mvarchar, mvarchar);
DROP OPERATOR !~~ (mvarchar, mvarchar);
ALTER EXTENSION mchar DROP FUNCTION mvarchar_notlike(mvarchar, mvarchar);
DROP FUNCTION mvarchar_notlike(mvarchar, mvarchar);
ALTER EXTENSION mchar DROP FUNCTION like_escape(mvarchar, mvarchar);
DROP FUNCTION like_escape(mvarchar, mvarchar);
COMMIT;
```

Повторно проверить отсутствие клиентов. Не запускать одновременно два сервера с одним томом.

```sh
docker stop --signal SIGINT --timeout -1 pgrust-m5 &&
test "$(docker inspect -f '{{.State.Status}} {{.State.ExitCode}}' pgrust-m5)" = 'exited 0' &&
docker rename pgrust-m5 pgrust-m5-m11-stopped &&
docker rename pgrust-m5-before-m11 pgrust-m5 &&
docker start pgrust-m5
```

Проверить хеш M10 и SELECT 1 в обеих БД. Резерв контейнера не восстанавливает прежнее содержимое тома. Откат на рабочем стенде не выполнялся. Изолированный контейнер и его отдельный том удалены.

## Изменённые файлы и план коммитов

1. Поиск функций по search_path в `crates/backend/parser/gram_core/src/actions.rs`.
2. В составе mchar перегрузка и NOT LIKE в `crates/contrib/mchar/extension/mchar--2.2.2.sql`, `crates/contrib/mchar/src/funcs.rs`, `crates/contrib/mchar/src/lib.rs`, проверки в `crates/contrib/mchar/src/tests.rs` и `crates/contrib/mchar/sql/mvarchar_like_escape.sql`.
3. Отчёт `docs/1c-m11-report.md`.

Коммитов и push нет.
